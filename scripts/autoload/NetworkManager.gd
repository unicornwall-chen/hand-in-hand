extends Node

# 雙手機遠端連線管理器（WebRTC DataChannel + 免費免註冊 PeerJS 0.peerjs.com）
# 支援：4 位數房碼、QR Code、URL ?room= 自動帶入、角色衝突檢查、雙機存檔比對、60 秒斷線自動重連窗口

signal room_ready(room_code: String)
signal peer_connected
signal peer_disconnected(reason: String)
signal peer_reconnected
signal reconnect_tick(seconds_left: int)
signal reconnect_timeout
signal net_error(message: String)
signal message_received(msg: Dictionary)
signal qr_scanned(result: String)
signal roles_changed

const HB_TIMEOUT: float = 8.0  # P5：超過這個秒數沒收到夥伴訊息就視為斷線
const RECONNECT_RETRY_SEC: float = 8.0  # P4：重連嘗試間隔

var is_host: bool = false
var is_connected_peer: bool = false
var room_code: String = ""
var local_role: String = "xinxin"  # "xinxin" | "xingxing"
var role_chosen: bool = false  # P2：玩家是否手動選過角色
var remote_role: String = ""
var local_ready: bool = false
var remote_ready: bool = false
var remote_save_slots: Array = []

# 60 秒斷線重連窗口
var in_game_session: bool = false
var is_waiting_reconnect: bool = false
var reconnect_seconds_left: float = 0.0
var _reconnect_retry_timer: float = 0.0
var _heartbeat_timer: float = 0.0
var _last_peer_rx_time: float = 0.0
var _qr_scanning: bool = false

func _ready() -> void:
	randomize()

func generate_room_code() -> String:
	return "%04d" % randi_range(1000, 9999)

func get_initial_room_from_url() -> String:
	if OS.has_feature("web"):
		var res = JavaScriptBridge.eval("window.HIHANet ? window.HIHANet.getInitialRoomFromUrl() : ''")
		if res is String:
			return res
	return ""

func get_share_url(code: String) -> String:
	if OS.has_feature("web"):
		var res = JavaScriptBridge.eval("window.HIHANet ? window.HIHANet.getShareUrl('%s') : ''" % code)
		if res is String and not res.is_empty():
			return res
	return "HIHA:" + code

func copy_share_url(code: String) -> bool:
	if OS.has_feature("web"):
		var url := get_share_url(code).replace("'", "")
		var ok = JavaScriptBridge.eval("window.HIHANet ? window.HIHANet.copyText('%s') : false" % url)
		return bool(ok)
	return false

func other_role(r: String) -> String:
	return "xingxing" if r == "xinxin" else "xinxin"

func role_display(r: String) -> String:
	if r == "xinxin":
		return "芯芯（姊姊）"
	if r == "xingxing":
		return "星星（弟弟）"
	return "尚未連線"

# P2：玩家手動選角
func set_local_role(r: String) -> void:
	local_role = r
	role_chosen = true
	if is_connected_peer:
		send_msg("role_change", {"role": r, "auto": false })
	roles_changed.emit()

# P2：雙方角色相同時自動讓開
func _resolve_role_conflict(incoming_auto: bool) -> void:
	if remote_role == "" or remote_role != local_role:
		roles_changed.emit()
		return
	# 對方是手動選的 → 我讓；自動讓位造成的衝突 → 固定由加入方讓，避免互相讓來讓去
	if not incoming_auto or not is_host:
		local_role = other_role(remote_role)
		send_msg("role_change", {"role": local_role, "auto": true })
	roles_changed.emit()

func host_room(code: String = "") -> String:
	room_code = code if code.length() == 4 else generate_room_code()
	is_host = true
	if not role_chosen:
		local_role = "xinxin"
	is_connected_peer = false
	remote_role = ""
	local_ready = false
	remote_ready = false
	is_waiting_reconnect = false

	if OS.has_feature("web"):
		JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.hostRoom('%s');" % room_code)
	else:
		# 桌機非 Web 環境時發出本地預覽訊號
		call_deferred("emit_signal", "room_ready", room_code)
	return room_code

func join_room(code: String) -> void:
	var clean := ""
	for i in range(code.length()):
		var ch := code[i]
		if ch >= "0" and ch <= "9":
			clean += ch
	if clean.length() != 4:
		net_error.emit("請輸入正確的 4 位數房號！")
		return
	room_code = clean
	is_host = false
	if not role_chosen:
		local_role = "xingxing"
	is_connected_peer = false
	remote_role = ""
	local_ready = false
	remote_ready = false
	is_waiting_reconnect = false

	if OS.has_feature("web"):
		JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.joinRoom('%s');" % room_code)
	else:
		net_error.emit("WebRTC 遠端連線需於瀏覽器（網頁版）中執行。")

func disconnect_room(notify_peer: bool = true) -> void:
	if notify_peer and is_connected_peer:
		send_msg("leave", {"reason": "voluntary"})
	is_connected_peer = false
	is_waiting_reconnect = false
	in_game_session = false
	remote_role = ""
	local_ready = false
	remote_ready = false
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.disconnect();")

func start_qr_scanner() -> void:
	if OS.has_feature("web"):
		_qr_scanning = true
		JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.startQrScanner();")
	else:
		qr_scanned.emit("ERR:請於手機瀏覽器使用相機掃描 QR Code")

func send_msg(msg_type: String, data: Dictionary = {}) -> void:
	if not is_connected_peer:
		return
	var payload := {"t": msg_type, "d": data}
	var json_str := JSON.stringify(payload)
	if OS.has_feature("web"):
		var escaped := json_str.replace("\\", "\\\\").replace("'", "\\'")
		JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.send('%s');" % escaped)

func send_hello() -> void:
	send_msg("hello", {
		"role": local_role,
		"ready": local_ready,
		"slots": SaveManager.slots
	})

func _process(delta: float) -> void:
	if OS.has_feature("web"):
		_poll_web_inbox()
		if _qr_scanning:
			var qr_res = JavaScriptBridge.eval("window.HIHANet ? window.HIHANet.pollQrResult() : ''")
			if qr_res is String and not qr_res.is_empty():
				_qr_scanning = false
				qr_scanned.emit(qr_res)

	# P5：超過 HB_TIMEOUT 秒沒收到對方任何訊息，視為斷線
	if is_connected_peer and Time.get_ticks_msec() / 1000.0 - _last_peer_rx_time > HB_TIMEOUT:
		if OS.has_feature("web"):
			JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.markStale();")
		_handle_sys_event("disconnected", {"reason": "連線逾時"})

	if is_connected_peer:
		_heartbeat_timer += delta
		if _heartbeat_timer >= 2.0:
			_heartbeat_timer = 0.0
			send_msg("hb", {})

	if is_waiting_reconnect:
		var prev_sec := int(ceil(reconnect_seconds_left))
		reconnect_seconds_left = maxf(0.0, reconnect_seconds_left - delta)
		var curr_sec := int(ceil(reconnect_seconds_left))
		if curr_sec != prev_sec:
			reconnect_tick.emit(curr_sec)
		_reconnect_retry_timer += delta
		if _reconnect_retry_timer >= RECONNECT_RETRY_SEC and OS.has_feature("web"):
			_reconnect_retry_timer = 0.0
			JavaScriptBridge.eval("if(window.HIHANet) window.HIHANet.reconnect();")
		if reconnect_seconds_left <= 0.0:
			is_waiting_reconnect = false
			in_game_session = false
			SaveManager.save_all()
			disconnect_room(false)
			reconnect_timeout.emit()

func _poll_web_inbox() -> void:
	var raw = JavaScriptBridge.eval("window.HIHANet ? window.HIHANet.pollMessages() : ''")
	if not (raw is String) or raw.is_empty():
		return
	var batch = JSON.parse_string(raw)
	if not (batch is Array):
		return
	for item in batch:
		if not (item is String):
			continue
		var parsed = JSON.parse_string(item)
		if not (parsed is Dictionary):
			continue
		if parsed.get("_sys", false):
			_handle_sys_event(str(parsed.get("type", "")), parsed.get("payload", {}))
		else:
			_last_peer_rx_time = Time.get_ticks_msec() / 1000.0
			var t := str(parsed.get("t", ""))
			var d: Dictionary = parsed.get("d", {}) if parsed.get("d", {}) is Dictionary else {}
			if t == "hb":
				continue
			if t == "hello":
				remote_role = str(d.get("role", ""))
				remote_ready = bool(d.get("ready", false))
				if d.get("slots", []) is Array:
					remote_save_slots = d.get("slots", [])
				# 加入方遇到相同角色時讓開
				_resolve_role_conflict(true)
			elif t == "role_change":
				remote_role = str(d.get("role", ""))
				remote_ready = false
				_resolve_role_conflict(bool(d.get("auto", false)))
			elif t == "ready":
				remote_ready = bool(d.get("ready", false))
			elif t == "leave":
				is_connected_peer = false
				is_waiting_reconnect = false
				in_game_session = false
				peer_disconnected.emit("對方離開了房間")
				return
			message_received.emit({"t": t, "d": d})

func _handle_sys_event(ev: String, payload: Dictionary) -> void:
	match ev:
		"room_ready":
			room_ready.emit(str(payload.get("roomCode", room_code)))
		"room_taken":
			host_room(generate_room_code())
		"connected":
			var was_reconnecting := is_waiting_reconnect
			is_connected_peer = true
			is_waiting_reconnect = false
			_last_peer_rx_time = Time.get_ticks_msec() / 1000.0
			AudioManager.play_sfx("connect")
			send_hello()
			if was_reconnecting:
				peer_reconnected.emit()
			else:
				peer_connected.emit()
		"disconnected":
			is_connected_peer = false
			if in_game_session and not is_waiting_reconnect:
				is_waiting_reconnect = true
				reconnect_seconds_left = 60.0
				# 1 秒後第一次重試，之後每 RECONNECT_RETRY_SEC 秒一次（P4）
				_reconnect_retry_timer = RECONNECT_RETRY_SEC - 1.0
				reconnect_tick.emit(60)
				peer_disconnected.emit("waiting_reconnect")
			else:
				peer_disconnected.emit(str(payload.get("reason", "連線中斷")))
		"error":
			if not is_waiting_reconnect:
				net_error.emit(str(payload.get("message", "連線發生錯誤")))
