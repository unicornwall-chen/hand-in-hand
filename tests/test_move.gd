extends Node
# 自動測試（發佈前執行）：開關卡後模擬點地與虛擬搖桿，角色沒動就讓發佈失敗

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

# 測試畫面座標 → 視窗座標（headless 視窗跟遊戲畫面大小不同）
func _w(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos

func _touch(pos: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = _w(pos)
	t.pressed = pressed
	get_viewport().push_input(t)

func _ready() -> void:
	var ok := true
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await _frames(5)
	# 聲音：音效要全部載入、標題音樂要在播放、音量不能是靜音
	var sfx_count: int = AudioManager._sfx_cache.size()
	var bgm: AudioStreamPlayer = AudioManager._bgm_player
	print("TEST 聲音：音效載入 %d/%d，標題音樂播放中=%s，音樂音量=%.1f dB" % [sfx_count, AudioManager.SFX_PATHS.size(), bgm.playing, bgm.volume_db])
	if sfx_count < AudioManager.SFX_PATHS.size() or not bgm.playing or bgm.volume_db < -40.0:
		ok = false
	main.start_level(1, 101010)
	await _frames(30)
	main.active_level.intro_overview_timer = 0.0
	main.active_level.overview_mode = false
	await _frames(120)
	var lvl = main.active_level

	# 1. 點地移動
	var p0: Vector2 = lvl.char_pos[0]
	_touch(Vector2(360, 600), true)
	_touch(Vector2(360, 600), false)
	# 走路中腳要擺動（P20）
	var max_swing := 0.0
	for k in range(30):
		await get_tree().process_frame
		max_swing = maxf(max_swing, absf(lvl.xinxin_sprite.get_node("leg_front").rotation))
	print("TEST 走路擺腳：最大角度 %.2f" % max_swing)
	if max_swing < 0.1:
		ok = false
	await _frames(30)
	var moved_tap: float = lvl.char_pos[0].distance_to(p0)
	print("TEST 點地移動：移動 %.1f px" % moved_tap)
	if moved_tap < 30.0:
		ok = false

	# 2. 虛擬搖桿
	SaveManager.settings["control_mode"] = "joystick"
	lvl.refresh_control_mode_ui()
	lvl.has_tap_target = false
	await _frames(10)
	p0 = lvl.char_pos[0]
	var jc: Vector2 = lvl.joy_base.global_position + Vector2(80, 80)
	_touch(jc, true)
	var dr := InputEventScreenDrag.new()
	dr.index = 0
	dr.position = _w(jc + Vector2(0, -60))
	get_viewport().push_input(dr)
	await _frames(40)
	var moved_joy: float = lvl.char_pos[0].distance_to(p0)
	print("TEST 虛擬搖桿：移動 %.1f px" % moved_joy)
	if moved_joy < 30.0:
		ok = false
	_touch(jc, false)
	SaveManager.settings["control_mode"] = "tap"

	print("TEST PASS" if ok else "TEST FAIL")
	get_tree().quit(0 if ok else 1)
