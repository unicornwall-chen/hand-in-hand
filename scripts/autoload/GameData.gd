extends Node

# 《牽牽手大冒險》2.5D 精美浮島圖層版 v2 完整資料：
# 5 大章節、20 關、2 倍大可捲動 2.5D 世界 (1440x2560)、倒數計時、動態多解法 (level_seed)

const WORLD_W: float = 1440.0
const WORLD_H: float = 2560.0
const ISLAND_CENTER := Vector2(720.0, 1410.0)
const ISLAND_RX: float = 525.0
const ISLAND_RY: float = 500.0
const STREAM_Y: float = 1540.0
const GATE_Y: float = 1145.0

const CHAPTERS: Array[Dictionary] = [
	{
		"id": 1, "num": "一", "name": "外婆的果園", "bgm": "ch1",
		"bg_path": "res://assets/sprites/bg_ch1_orchard.png",
		"animal_sprite": "res://assets/sprites/char_bunny.png",
		"time_range": "3:00–3:30",
		"theme_color": Color("#6AA84F"),
		"sky_color": Color(0.58, 0.84, 0.98),
		"ambient_tint": Color(1.0, 0.98, 0.92),
		"particle_color": Color(1.0, 0.96, 0.72, 0.75),
		"story": "暖陽照耀著外婆的微縮果園浮島！暴風雨吹散了 20 顆星燈碎片，芯芯與星星牽起手，從果園木拱橋出發救出受困的小動物！"
	},
	{
		"id": 2, "num": "二", "name": "彩虹小溪橋", "bgm": "ch2",
		"bg_path": "res://assets/sprites/bg_ch2_creek.png",
		"animal_sprite": "res://assets/sprites/char_frog.png",
		"time_range": "4:00–4:30",
		"theme_color": Color("#4FA8D5"),
		"sky_color": Color(0.50, 0.82, 0.98),
		"ambient_tint": Color(0.95, 1.0, 0.98),
		"particle_color": Color(0.75, 0.96, 1.0, 0.75),
		"story": "碧藍溪水環繞著彩虹群島，伸縮木橋與水車開關正等著姊弟倆分工接力，一起跨越閃亮溪谷！"
	},
	{
		"id": 3, "num": "三", "name": "蜂蜜烘焙屋", "bgm": "ch3",
		"bg_path": "res://assets/sprites/bg_ch3_bakery.png",
		"animal_sprite": "res://assets/sprites/char_bear.png",
		"time_range": "4:30–5:00",
		"theme_color": Color("#E8A338"),
		"sky_color": Color(0.98, 0.86, 0.68),
		"ambient_tint": Color(1.0, 0.96, 0.88),
		"particle_color": Color(1.0, 0.88, 0.52, 0.78),
		"story": "空氣裡飄著香甜奶油與蜂蜜香氣！巨型餅乾磚台與烤箱溫控轉盤需要兩人默契配合，才能打開甜點機關！"
	},
	{
		"id": 4, "num": "四", "name": "糖果星空營地", "bgm": "ch4",
		"bg_path": "res://assets/sprites/bg_ch4_camp.png",
		"animal_sprite": "res://assets/sprites/char_fox.png",
		"time_range": "5:00–6:00",
		"theme_color": Color("#9A72D2"),
		"sky_color": Color(0.28, 0.22, 0.52),
		"ambient_tint": Color(0.94, 0.90, 1.0),
		"particle_color": Color(1.0, 0.92, 0.62, 0.85),
		"story": "黃昏粉紫色的星空營地裡，小帳篷微微發光。沿著星座燈柱點亮星軌，找回藏在夜空裡的星燈碎片！"
	},
	{
		"id": 5, "num": "五", "name": "海邊燈塔港口", "bgm": "ch5",
		"bg_path": "res://assets/sprites/bg_ch5_lighthouse.png",
		"animal_sprite": "res://assets/sprites/char_penguin.png",
		"time_range": "6:00–8:00",
		"theme_color": Color("#E06655"),
		"sky_color": Color(0.96, 0.76, 0.56),
		"ambient_tint": Color(1.0, 0.95, 0.88),
		"particle_color": Color(1.0, 0.94, 0.70, 0.80),
		"story": "來到沙灘木棧道與紅白大燈塔港口！透過折射鏡與壓力板協作，點亮最後的星燈塔迎向大結局！"
	}
]

const LEVELS: Array[Dictionary] = [
	# Chapter 1: 外婆的果園 (3:00–3:30)
	{"id": 1, "chapter": 1, "stage": 1, "code": "1-1", "name": "果園木拱橋", "time_limit": 180,
	 "animal": "小白兔", "animal_tint": Color(1.0, 1.0, 1.0), "accessory": "bow",
	 "animal_bio": "住在外婆果園裡最愛吃紅蘿蔔的小白兔，耳朵上綁著粉紅蝴蝶結！",
	 "hint": "走過中央木拱橋，姊弟各踩上粉紅與天藍踏板，打開北側兔籠！",
	 "mechanics": {"bridge_open": true, "gate": false, "crates": 0, "switches": 0, "seq_len": 0, "beacons": 0}},
	{"id": 2, "chapter": 1, "stage": 2, "code": "1-2", "name": "蘋果木箱小徑", "time_limit": 190,
	 "animal": "小刺蝟", "animal_tint": Color(1.0, 0.92, 0.84), "accessory": "star_hat",
	 "animal_bio": "背上總是頂著一顆紅蘋果的小刺蝟，害羞但最喜歡跟人牽手散步。",
	 "hint": "把蘋果木箱推到發光方塊上，再啟動果園開關並同時踩下雙色踏板！",
	 "mechanics": {"bridge_open": true, "gate": false, "crates": 1, "switches": 1, "seq_len": 0, "beacons": 0}},
	{"id": 3, "chapter": 1, "stage": 3, "code": "1-3", "name": "果園木柵機關", "time_limit": 200,
	 "animal": "小松鼠", "animal_tint": Color(1.0, 0.88, 0.78), "accessory": "scarf",
	 "animal_bio": "蓬鬆大尾巴的小松鼠，最擅長在蘋果樹梢間找尋閃亮果實。",
	 "hint": "先推木箱壓住閘門方塊打開北側柵欄，再一起踩上高地雙色踏板！",
	 "mechanics": {"bridge_open": true, "gate": true, "crates": 1, "switches": 0, "seq_len": 0, "beacons": 0}},
	{"id": 4, "chapter": 1, "stage": 4, "code": "1-4", "name": "豐收果園試煉", "time_limit": 210,
	 "animal": "小麻雀", "animal_tint": Color(1.0, 0.96, 0.82), "accessory": "crown",
	 "animal_bio": "歌聲清脆的小麻雀，每天清晨都在果園木拱門上報曉。",
	 "hint": "推箱解鎖木柵、依招牌順序踩下 2 色數字板，最後雙踏板救出小麻雀！",
	 "mechanics": {"bridge_open": true, "gate": true, "crates": 1, "switches": 1, "seq_len": 2, "beacons": 0}},

	# Chapter 2: 彩虹小溪橋 (4:00–4:30)
	{"id": 5, "chapter": 2, "stage": 1, "code": "2-1", "name": "彩虹伸縮木橋", "time_limit": 240,
	 "animal": "小青蛙", "animal_tint": Color(1.0, 1.0, 1.0), "accessory": "none",
	 "animal_bio": "坐在荷葉上唱歌的小青蛙，最愛聽溪水拍打木橋的節奏。",
	 "hint": "先在南岸互動轉動水車開關伸出彩虹橋，過橋後一起踩下雙色踏板！",
	 "mechanics": {"bridge_open": false, "gate": false, "crates": 0, "switches": 1, "seq_len": 0, "beacons": 0}},
	{"id": 6, "chapter": 2, "stage": 2, "code": "2-2", "name": "河岸跳石接力", "time_limit": 250,
	 "animal": "小鴨子", "animal_tint": Color(1.0, 0.98, 0.80), "accessory": "bow",
	 "animal_bio": "毛茸茸的黃色小鴨子，喜歡跟著姊弟的腳步一搖一擺過橋。",
	 "hint": "推木箱壓住南岸橋樑方塊固定彩虹橋，再開啟北岸水車與雙踏板！",
	 "mechanics": {"bridge_open": false, "gate": false, "crates": 1, "switches": 1, "seq_len": 0, "beacons": 0}},
	{"id": 7, "chapter": 2, "stage": 3, "code": "2-3", "name": "雙水車溪谷", "time_limit": 260,
	 "animal": "小烏龜", "animal_tint": Color(0.88, 1.0, 0.94), "accessory": "star_hat",
	 "animal_bio": "背著彩繪圓殼的小烏龜，雖然走得慢卻從來不會迷路。",
	 "hint": "先轉南岸水車伸橋，再啟動東西兩岸水車解除水閘，雙踏板救小烏龜！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 0, "switches": 2, "seq_len": 0, "beacons": 0}},
	{"id": 8, "chapter": 2, "stage": 4, "code": "2-4", "name": "彩虹溪谷星謎", "time_limit": 270,
	 "animal": "小水獺", "animal_tint": Color(0.96, 0.90, 0.84), "accessory": "halo",
	 "animal_bio": "愛抱著鵝卵石漂浮的小水獺，是彩虹溪谷的快樂領航員。",
	 "hint": "伸出彩虹橋後，依招牌順序踩下 3 個彩虹順序板，最後雙踏板通關！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 1, "seq_len": 3, "beacons": 0}},

	# Chapter 3: 蜂蜜烘焙屋 (4:30–5:00)
	{"id": 9, "chapter": 3, "stage": 1, "code": "3-1", "name": "奶油餅乾橋", "time_limit": 270,
	 "animal": "小蜜蜂", "animal_tint": Color(1.0, 0.98, 0.84), "accessory": "crown",
	 "animal_bio": "圓滾滾的小蜜蜂，負責幫烘焙屋採集最香甜的百花蜜。",
	 "hint": "把蜂蜜木箱推到餅乾開關上伸出餅乾橋，再啟動烘焙轉盤與雙踏板！",
	 "mechanics": {"bridge_open": false, "gate": false, "crates": 1, "switches": 1, "seq_len": 0, "beacons": 0}},
	{"id": 10, "chapter": 3, "stage": 2, "code": "3-2", "name": "烤箱溫控密碼", "time_limit": 280,
	 "animal": "泰迪熊", "animal_tint": Color(1.0, 1.0, 1.0), "accessory": "none",
	 "animal_bio": "圍著奶油圍裙的小泰迪熊，烤出來的蜂蜜餅乾總是特別酥脆。",
	 "hint": "看清烘焙招牌的 3 碼溫控順序，依序踩下踏板開啟蛋糕門與雙踏板！",
	 "mechanics": {"bridge_open": true, "gate": true, "crates": 0, "switches": 1, "seq_len": 3, "beacons": 0}},
	{"id": 11, "chapter": 3, "stage": 3, "code": "3-3", "name": "雙層蛋糕轉盤", "time_limit": 290,
	 "animal": "奶油貓", "animal_tint": Color(1.0, 0.96, 0.90), "accessory": "bow",
	 "animal_bio": "愛在暖呼呼烤箱旁打盹的奶油小貓，尾巴像捲起來的蛋捲。",
	 "hint": "推蜂蜜箱固定餅乾橋，轉動東西兩側溫控轉盤，再同步踩下雙色踏板！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 2, "seq_len": 0, "beacons": 0}},
	{"id": 12, "chapter": 3, "stage": 4, "code": "3-4", "name": "蜂蜜工坊大烘焙", "time_limit": 300,
	 "animal": "餅乾狗", "animal_tint": Color(1.0, 0.92, 0.82), "accessory": "star_hat",
	 "animal_bio": "耳朵像焦糖餅乾的可愛小狗，聞到剛出爐的點心就會開心地轉圈。",
	 "hint": "推箱伸橋、依招牌順序完成 4 碼烘焙密碼，最後踩雙踏板迎出餅乾狗！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 1, "seq_len": 4, "beacons": 0}},

	# Chapter 4: 糖果星空營地 (5:00–6:00)
	{"id": 13, "chapter": 4, "stage": 1, "code": "4-1", "name": "營火星座燈柱", "time_limit": 300,
	 "animal": "星空羊", "animal_tint": Color(0.96, 0.94, 1.0), "accessory": "halo",
	 "animal_bio": "毛髮像粉紫棉花糖的小綿羊，夜晚會散發出淡淡星光。",
	 "hint": "靠近互動點亮東西兩座星座燈柱連通星軌，再一起踩上雙色踏板！",
	 "mechanics": {"bridge_open": true, "gate": false, "crates": 0, "switches": 0, "seq_len": 0, "beacons": 2}},
	{"id": 14, "chapter": 4, "stage": 2, "code": "4-2", "name": "帳篷星軌密碼", "time_limit": 320,
	 "animal": "小貓頭鷹", "animal_tint": Color(0.94, 0.88, 1.0), "accessory": "crown",
	 "animal_bio": "戴著圓眼鏡的小貓頭鷹，認得營地上空每一顆閃爍星座。",
	 "hint": "點亮星座燈柱並依星圖招牌踩下 3 碼星軌板，開啟星光木籠！",
	 "mechanics": {"bridge_open": true, "gate": true, "crates": 0, "switches": 0, "seq_len": 3, "beacons": 2}},
	{"id": 15, "chapter": 4, "stage": 3, "code": "4-3", "name": "星橋雙人守望", "time_limit": 340,
	 "animal": "小狐狸", "animal_tint": Color(1.0, 1.0, 1.0), "accessory": "none",
	 "animal_bio": "尾巴尖端發著微光的紅毛小狐狸，最愛在營火旁聽故事。",
	 "hint": "推星晶箱啟動星光橋，點亮 3 座星座燈柱後，一起站上雙色踏板！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 1, "seq_len": 0, "beacons": 3}},
	{"id": 16, "chapter": 4, "stage": 4, "code": "4-4", "name": "糖果銀河大連線", "time_limit": 360,
	 "animal": "螢火鹿", "animal_tint": Color(1.0, 0.94, 0.86), "accessory": "star_hat",
	 "animal_bio": "鹿角掛著小星燈的溫柔小鹿，走過的地方會綻放星星花朵。",
	 "hint": "點亮全部 3 座星柱、解開 3 碼星軌密碼，最後雙踏板救出螢火鹿！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 1, "seq_len": 3, "beacons": 3}},

	# Chapter 5: 海邊燈塔港口 (6:00–8:00)
	{"id": 17, "chapter": 5, "stage": 1, "code": "5-1", "name": "漁港木棧道", "time_limit": 360,
	 "animal": "小企鵝", "animal_tint": Color(1.0, 1.0, 1.0), "accessory": "none",
	 "animal_bio": "戴著水手小藍帽的小企鵝，常在紅白大燈塔港口邊搖擺加油。",
	 "hint": "轉動碼頭絞盤伸出木棧橋，對準 2 座折射鏡後同步踩下雙色踏板！",
	 "mechanics": {"bridge_open": false, "gate": false, "crates": 0, "switches": 1, "seq_len": 0, "beacons": 2}},
	{"id": 18, "chapter": 5, "stage": 2, "code": "5-2", "name": "碼頭浮標密碼", "time_limit": 400,
	 "animal": "小海鷗", "animal_tint": Color(0.98, 0.98, 1.0), "accessory": "bow",
	 "animal_bio": "乘著金色夕陽海風盤旋的小海鷗，最愛幫姊弟指路！",
	 "hint": "推貨箱固定木棧道、依燈塔招牌完成 3 碼浮標順序，最後雙踏板通關！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 1, "seq_len": 3, "beacons": 1}},
	{"id": 19, "chapter": 5, "stage": 3, "code": "5-3", "name": "雙鏡折射大協作", "time_limit": 440,
	 "animal": "小海豹", "animal_tint": Color(0.92, 0.96, 1.0), "accessory": "crown",
	 "animal_bio": "圓滾滾愛拍手的小海豹，每次燈塔亮起來都會在港口鼓掌。",
	 "hint": "伸出棧橋、點亮 3 座海岸折射鏡並開啟燈塔閘門，同步踩雙踏板！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 2, "seq_len": 0, "beacons": 3}},
	{"id": 20, "chapter": 5, "stage": 4, "code": "5-4", "name": "點亮星夜大燈塔", "time_limit": 480,
	 "animal": "星燈獸", "animal_tint": Color(1.0, 0.95, 0.78), "accessory": "halo",
	 "animal_bio": "守護整個星燈谷的傳說小星燈獸！集齊 20 顆星燈碎片，點亮幸福光芒！",
	 "hint": "終極挑戰！推箱伸橋、點亮 3 座折射鏡、解開 4 碼星燈密碼並雙踏板點亮大燈塔！",
	 "mechanics": {"bridge_open": false, "gate": true, "crates": 1, "switches": 1, "seq_len": 4, "beacons": 3}},
]

static func get_chapter(ch_id: int) -> Dictionary:
	return CHAPTERS[clampi(ch_id - 1, 0, CHAPTERS.size() - 1)]

static func get_level(level_id: int) -> Dictionary:
	return LEVELS[clampi(level_id - 1, 0, LEVELS.size() - 1)]

static func new_level_seed() -> int:
	return randi_range(100000, 2147483000)

static func seed_tag(level_seed: int) -> String:
	return "#%04X" % (absi(level_seed) % 65536)

# Map normalized island logical coords (lx in [-6, 6], lz in [-7, 7]) to 1440x2560 2.5D world coords
static func to_world(lx: float, lz: float) -> Vector2:
	return Vector2(720.0 + lx * 74.0, 1410.0 + lz * 66.0)

# 動態多解法生成器：4 套驗證過可解的機關配置模板 × 50% 左右鏡像 ＋ 密碼／踏板順序洗牌
static func generate_level_layout(level_id: int, level_seed: int) -> Dictionary:
	var lvl := get_level(level_id)
	var mech: Dictionary = lvl["mechanics"]
	var rng := RandomNumberGenerator.new()
	rng.seed = level_seed

	var template_idx: int = rng.randi_range(0, 3)
	var mirrored: bool = (rng.randi() % 2) == 1
	var mx: float = -1.0 if mirrored else 1.0

	# 4 verified template offsets for twin pressure plates (always well inside walkable island surface)
	var plate_templates := [
		[Vector2(-4.4, -1.2), Vector2(4.4, -1.2)],
		[Vector2(-4.1, -2.0), Vector2(4.3, -0.3)],
		[Vector2(-3.8, -0.2), Vector2(4.3, -1.9)],
		[Vector2(-4.6, -0.6), Vector2(3.9, -2.1)],
	]

	# P12：有木柵的關卡，雙踏板放在木柵北側（動物籠兩旁），木柵打開才踩得到
	var gate_plate_templates:= [
		[Vector2(-3.0, -5.1), Vector2(3.0, -5.1)],
		[Vector2(-3.3, -5.0), Vector2(2.7, -5.5)],
		[Vector2(-2.7, -5.5), Vector2(3.3, -5.0)],
		[Vector2(-3.1, -5.4), Vector2(3.0, -5.0)],
	]
	var chosen_plates: Array = gate_plate_templates[template_idx] if bool(mech.get("gate", false)) else plate_templates[template_idx]
	var pink_pos := to_world(chosen_plates[0].x * mx, chosen_plates[0].y)
	var blue_pos := to_world(chosen_plates[1].x * mx, chosen_plates[1].y)

	# South island spawns (comfortable on southern meadow / beach)
	var xinxin_spawn := to_world(-1.5 * mx, 5.1)
	var xingxing_spawn := to_world(1.6 * mx, 4.8)

	# Crates (guaranteed unobstructed push path on South zone)
	var crates: Array[Dictionary] = []
	var num_crates: int = int(mech.get("crates", 0))
	if num_crates > 0:
		var crate_templates := [
			{"start": Vector2(-2.9, 4.2), "target": Vector2(-2.9, 3.0)},
			{"start": Vector2(2.9, 4.3), "target": Vector2(2.9, 3.1)},
			{"start": Vector2(-3.3, 3.6), "target": Vector2(-1.8, 3.6)},
			{"start": Vector2(3.3, 3.7), "target": Vector2(1.8, 3.7)},
		]
		var ct: Dictionary = crate_templates[(template_idx + level_id) % 4]
		var purpose: String = "bridge" if not bool(mech.get("bridge_open", true)) else "gate"
		crates.append({
			"id": 0,
			"start": to_world(ct["start"].x * mx, ct["start"].y),
			"target": to_world(ct["target"].x * mx, ct["target"].y),
			"purpose": purpose,
		})

	# Switches (South bridge winch or West/East levers)
	var switches: Array[Dictionary] = []
	var num_sw: int = int(mech.get("switches", 0))
	var bridge_starts_open: bool = bool(mech.get("bridge_open", true))
	var crate_controls_bridge: bool = (num_crates > 0 and not bridge_starts_open)
	if num_sw >= 1:
		var sw0_pos: Vector2
		var sw0_purpose: String = "gate"
		if not bridge_starts_open and not crate_controls_bridge:
			sw0_pos = to_world((-2.8 if template_idx % 2 == 0 else 2.8) * mx, 3.8)
			sw0_purpose = "bridge"
		else:
			# P13：開關避開踏板
			sw0_pos = to_world((-2.7 if template_idx == 0 or template_idx == 3 else 2.7) * mx, 1.0)
			sw0_purpose = "gate"
		switches.append({"id": 0, "pos": sw0_pos, "purpose": sw0_purpose})
	if num_sw >= 2:
		var sw1_pos := to_world((2.7 if template_idx == 0 or template_idx == 3 else -2.7) * mx, 1.0)
		switches.append({"id": 1, "pos": sw1_pos, "purpose": "gate"})

	# Sequence password pads (deterministic Fisher-Yates shuffle from level_seed)
	var seq_len: int = int(mech.get("seq_len", 0))
	var seq_pads: Array[Dictionary] = []
	var seq_order: Array[int] = []
	if seq_len > 0:
		# P11：順序板往中間收，與粉紅／天藍踏板保持距離
		var pad_slots_3 := [
			Vector2(-2.0, -0.5),
			Vector2(0.0, -1.5),
			Vector2(2.0, -0.5),
		]
		var pad_slots_4 := [
			Vector2(-2.0, -0.5),
			Vector2(-0.75, -1.6),
			Vector2(0.75, -1.6),
			Vector2(2.0, -0.5),
		]
		var base_slots: Array = pad_slots_4 if seq_len >= 4 else pad_slots_3
		var pad_colors := [
			Color(0.96, 0.42, 0.48), # 1 紅粉
			Color(0.32, 0.72, 0.96), # 2 天藍
			Color(0.98, 0.78, 0.20), # 3 金黃
			Color(0.66, 0.48, 0.96), # 4 星紫
		]
		var pad_names := ["紅", "藍", "黃", "紫"]
		for i in range(seq_len):
			var sp: Vector2 = base_slots[i]
			seq_pads.append({
				"idx": i,
				"pos": to_world(sp.x * mx, sp.y),
				"color": pad_colors[i],
				"label": pad_names[i],
			})
			seq_order.append(i)
		for i in range(seq_order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := seq_order[i]
			seq_order[i] = seq_order[j]
			seq_order[j] = tmp

	# Constellation lamp pillars / Harbor reflector mirrors (beacons)
	var beacons: Array[Dictionary] = []
	var num_beacons: int = int(mech.get("beacons", 0))
	var beacon_slots := [
		Vector2(-1.0, -3.1),
		Vector2(1.0, -3.1),
		Vector2(0.0, 1.0),
	]
	for i in range(mini(num_beacons, 3)):
		var bp: Vector2 = beacon_slots[i]
		beacons.append({
			"idx": i,
			"pos": to_world(bp.x * mx, bp.y),
		})

	return {
		"level_id": level_id,
		"level_seed": level_seed,
		"seed_tag": seed_tag(level_seed),
		"template_idx": template_idx,
		"mirrored": mirrored,
		"xinxin_spawn": xinxin_spawn,
		"xingxing_spawn": xingxing_spawn,
		"pink_plate_pos": pink_pos,
		"blue_plate_pos": blue_pos,
		"bridge_starts_open": bridge_starts_open,
		"has_gate": bool(mech.get("gate", false)),
		"crates": crates,
		"switches": switches,
		"seq_pads": seq_pads,
		"seq_order": seq_order,
		"beacons": beacons,
		"cage_pos": to_world(0.0, -5.2),
		"bridge_pos": Vector2(720.0, STREAM_Y),
		"gate_pos": Vector2(720.0, GATE_Y),
	}
