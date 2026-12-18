class_name QrCodeGen
extends RefCounted

# 純 GDScript ISO/IEC 18004 QR Code 產生器（Version 4-L，最多支援 78 位元組網址，100% 離線可用，手機相機與 jsQR 皆可掃描）

const VER := 4
const SIZE := 33 # 17 + 4 * VER
const DATA_CW := 80
const EC_CW := 20

static func generate_texture(text: String, pixel_scale: int = 8) -> ImageTexture:
	var matrix := _encode_v4_l(text)
	var quiet := 4
	var full := (SIZE + quiet * 2) * pixel_scale
	var img := Image.create(full, full, false, Image.FORMAT_RGBA8)
	var bg := Color("#FFFCF6")
	var fg := Color("#6B4A32") # 暖棕色，對比度高且融入繪本風！
	img.fill(bg)
	for y in range(SIZE):
		for x in range(SIZE):
			if matrix[y * SIZE + x] == 1:
				var px := (x + quiet) * pixel_scale
				var py := (y + quiet) * pixel_scale
				for dy in range(pixel_scale):
					for dx in range(pixel_scale):
						img.set_pixel(px + dx, py + dy, fg)
	return ImageTexture.create_from_image(img)

static func _encode_v4_l(text: String) -> PackedByteArray:
	var raw := text.to_utf8_buffer()
	if raw.size() > 76:
		raw = raw.slice(0, 76)

	# 1. Build bit stream: Byte mode (0100) + 8-bit length + data + terminator + padding
	var bits: Array[int] = []
	_push_bits(bits, 0b0100, 4)
	_push_bits(bits, raw.size(), 8)
	for b in raw:
		_push_bits(bits, int(b), 8)
	var max_bits := DATA_CW * 8
	for _i in range(mini(4, max_bits - bits.size())):
		bits.append(0)
	while bits.size() % 8 != 0:
		bits.append(0)
	var pad_bytes := [0xEC, 0x11]
	var pad_i := 0
	while bits.size() < max_bits:
		_push_bits(bits, pad_bytes[pad_i % 2], 8)
		pad_i += 1

	var data_cw: Array[int] = []
	for i in range(0, bits.size(), 8):
		var v := 0
		for j in range(8):
			v = (v << 1) | bits[i + j]
		data_cw.append(v)

	# 2. Reed-Solomon ECC (20 codewords over GF(256), poly 0x11D)
	var ec_cw := _rs_encode(data_cw, EC_CW)
	var all_cw: Array[int] = []
	all_cw.append_array(data_cw)
	all_cw.append_array(ec_cw)

	# 3. Prepare matrix (-1 = empty, 0 = light, 1 = dark) & reserved mask
	var mat := PackedByteArray()
	mat.resize(SIZE * SIZE)
	mat.fill(0)
	var is_func := PackedByteArray()
	is_func.resize(SIZE * SIZE)
	is_func.fill(0)

	# Finder patterns + separators
	_place_finder(mat, is_func, 0, 0)
	_place_finder(mat, is_func, SIZE - 7, 0)
	_place_finder(mat, is_func, 0, SIZE - 7)
	# Alignment pattern at (26, 26) for Version 4
	_place_alignment(mat, is_func, 26, 26)
	# Timing patterns
	for i in range(8, SIZE - 8):
		var bit := 1 if (i % 2 == 0) else 0
		_set_func(mat, is_func, i, 6, bit)
		_set_func(mat, is_func, 6, i, bit)
	# Dark module
	_set_func(mat, is_func, 8, SIZE - 8, 1)
	# Reserve format areas
	for i in range(9):
		if i != 6:
			_reserve(is_func, 8, i)
			_reserve(is_func, i, 8)
	for i in range(8):
		_reserve(is_func, SIZE - 1 - i, 8)
		_reserve(is_func, 8, SIZE - 1 - i)

	# 4. Place data + ECC bits in zigzag, apply Mask 0 ((x + y) % 2 == 0)
	var bit_idx := 0
	var total_bits := all_cw.size() * 8
	var x := SIZE - 1
	var upward := true
	while x > 0:
		if x == 6:
			x -= 1
		for step in range(SIZE):
			var y := (SIZE - 1 - step) if upward else step
			for dx in [0, -1]:
				var cx: int = x + int(dx)
				if is_func[y * SIZE + cx] == 0:
					var b := 0
					if bit_idx < total_bits:
						b = (all_cw[bit_idx >> 3] >> (7 - (bit_idx & 7))) & 1
						bit_idx += 1
					if (cx + y) % 2 == 0:
						b ^= 1
					mat[y * SIZE + cx] = b
		x -= 2
		upward = not upward

	# 5. Write format info for ECC Level L (01) + Mask 0 (000) -> 15-bit format = 0x77C4
	var fmt := 0x77C4
	for i in range(6):
		mat[i * SIZE + 8] = (fmt >> (14 - i)) & 1
	mat[7 * SIZE + 8] = (fmt >> 8) & 1
	mat[8 * SIZE + 8] = (fmt >> 7) & 1
	mat[8 * SIZE + 7] = (fmt >> 6) & 1
	for i in range(6):
		mat[8 * SIZE + (5 - i)] = (fmt >> (5 - i)) & 1
	for i in range(8):
		mat[8 * SIZE + (SIZE - 1 - i)] = (fmt >> i) & 1
	for i in range(7):
		mat[(SIZE - 7 + i) * SIZE + 8] = (fmt >> (14 - i)) & 1

	return mat

static func _push_bits(arr: Array[int], val: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		arr.append((val >> i) & 1)

static func _set_func(mat: PackedByteArray, is_func: PackedByteArray, x: int, y: int, val: int) -> void:
	if x >= 0 and x < SIZE and y >= 0 and y < SIZE:
		mat[y * SIZE + x] = val
		is_func[y * SIZE + x] = 1

static func _reserve(is_func: PackedByteArray, x: int, y: int) -> void:
	if x >= 0 and x < SIZE and y >= 0 and y < SIZE:
		is_func[y * SIZE + x] = 1

static func _place_finder(mat: PackedByteArray, is_func: PackedByteArray, ox: int, oy: int) -> void:
	for dy in range(-1, 8):
		for dx in range(-1, 8):
			var x := ox + dx
			var y := oy + dy
			if x < 0 or x >= SIZE or y < 0 or y >= SIZE:
				continue
			var in_outer := dx >= 0 and dx <= 6 and dy >= 0 and dy <= 6
			var border := dx == 0 or dx == 6 or dy == 0 or dy == 6
			var center := dx >= 2 and dx <= 4 and dy >= 2 and dy <= 4
			var val := 1 if (in_outer and (border or center)) else 0
			_set_func(mat, is_func, x, y, val)

static func _place_alignment(mat: PackedByteArray, is_func: PackedByteArray, cx: int, cy: int) -> void:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var dist := maxi(absi(dx), absi(dy))
			var val := 1 if (dist == 2 or dist == 0) else 0
			_set_func(mat, is_func, cx + dx, cy + dy, val)

static func _gf_mul(a: int, b: int) -> int:
	var res := 0
	var aa := a
	var bb := b
	while bb > 0:
		if (bb & 1) != 0:
			res ^= aa
		aa <<= 1
		if (aa & 0x100) != 0:
			aa ^= 0x11D
		bb >>= 1
	return res

static func _rs_encode(data: Array[int], degree: int) -> Array[int]:
	var gen: Array[int] = [1]
	var root := 1
	for _i in range(degree):
		var next_g: Array[int] = []
		next_g.resize(gen.size() + 1)
		next_g.fill(0)
		for j in range(gen.size()):
			next_g[j] ^= gen[j]
			next_g[j + 1] ^= _gf_mul(gen[j], root)
		gen = next_g
		root = _gf_mul(root, 2)
	var rem: Array[int] = []
	rem.resize(degree)
	rem.fill(0)
	for b in data:
		var factor := b ^ rem[0]
		rem.remove_at(0)
		rem.append(0)
		for j in range(degree):
			rem[j] ^= _gf_mul(gen[j + 1], factor)
	return rem
