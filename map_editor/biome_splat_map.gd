#==============================================================================
# Archivo: res://map_editor/biome_splat_map.gd
# Descripción: Splatmap 2D en espacio de mundo (1024x1024m, 512x512 RGBA8) para
#              pintar biomas/superficies (Barro, Hierba, Tierra, Grava) con
#              consulta O(1) para física de ruedas y serialización PNG/Base64.
#==============================================================================
class_name BiomeSplatMap
extends RefCounted

enum BiomeType { MUD = 0, GRASS = 1, DIRT = 2, GRAVEL = 3, ERASE = 4 }

const BIOME_IDS: Array[String] = ["mud", "grass", "dirt", "gravel"]
const BIOME_LABELS: Array[String] = [
	"💩 Barro (μ=0.35)",
	"🌿 Hierba (μ=0.45)",
	"🏜️ Tierra (μ=0.65)",
	"🪨 Grava (μ=0.55)",
	"🧽 Borrar (Auto)",
]
const BIOME_COLORS: Array[Color] = [
	Color(0.45, 0.28, 0.16),
	Color(0.28, 0.80, 0.35),
	Color(0.85, 0.62, 0.32),
	Color(0.72, 0.72, 0.75),
	Color(0.90, 0.90, 0.95),
]

const WORLD_MIN: float = -512.0
const WORLD_SIZE: float = 1024.0
const TEX_SIZE: int = 512
const TEXEL_METERS: float = WORLD_SIZE / float(TEX_SIZE) # 2.0m/texel

var _image: Image
var _texture: ImageTexture
var _data: PackedByteArray
var _has_paint: bool = false

func _init() -> void:
	_image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	_data = _image.get_data()
	_texture = ImageTexture.create_from_image(_image)

func get_texture() -> ImageTexture:
	return _texture

func clear() -> void:
	_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	_data = _image.get_data()
	_has_paint = false
	_texture.update(_image)

func apply_to_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("u_biome_splat", _texture)
	mat.set_shader_parameter("u_splat_world_min", WORLD_MIN)
	mat.set_shader_parameter("u_splat_world_size", WORLD_SIZE)

func paint_circle(world_pos: Vector3, radius: float, biome: int, strength: float = 0.85) -> void:
	var r: float = maxf(radius, 1.0)
	var min_x := maxi(0, floori((world_pos.x - r - WORLD_MIN) / TEXEL_METERS))
	var max_x := mini(TEX_SIZE - 1, ceili((world_pos.x + r - WORLD_MIN) / TEXEL_METERS))
	var min_z := maxi(0, floori((world_pos.z - r - WORLD_MIN) / TEXEL_METERS))
	var max_z := mini(TEX_SIZE - 1, ceili((world_pos.z + r - WORLD_MIN) / TEXEL_METERS))
	if min_x > max_x or min_z > max_z:
		return

	var r_sq := r * r
	var ch := clampi(biome, 0, BiomeType.ERASE)
	var str_clamped := clampf(strength, 0.05, 1.0)

	for iz in range(min_z, max_z + 1):
		var wz := WORLD_MIN + (float(iz) + 0.5) * TEXEL_METERS
		var dz := wz - world_pos.z
		var dz_sq := dz * dz
		for ix in range(min_x, max_x + 1):
			var wx := WORLD_MIN + (float(ix) + 0.5) * TEXEL_METERS
			var dx := wx - world_pos.x
			var d_sq := dx * dx + dz_sq
			if d_sq > r_sq:
				continue
			var t := 1.0 - sqrt(d_sq) / r
			var w := t * t * (3.0 - 2.0 * t) * str_clamped
			var base := (iz * TEX_SIZE + ix) * 4

			if ch == BiomeType.ERASE:
				var keep := 1.0 - w
				for c in range(4):
					_data[base + c] = int(roundf(float(_data[base + c]) * keep))
			else:
				var cur := float(_data[base + ch])
				var next_val := lerpf(cur, 255.0, w)
				var keep_other := 1.0 - w
				for c in range(4):
					if c == ch:
						_data[base + c] = clampi(int(roundf(next_val)), 0, 255)
					else:
						_data[base + c] = clampi(int(roundf(float(_data[base + c]) * keep_other)), 0, 255)
				_has_paint = true

	_sync_image_from_data()

func get_surface_at(wx: float, wz: float) -> String:
	if not _has_paint:
		return ""
	var ix := floori((wx - WORLD_MIN) / TEXEL_METERS)
	var iz := floori((wz - WORLD_MIN) / TEXEL_METERS)
	if ix < 0 or ix >= TEX_SIZE or iz < 0 or iz >= TEX_SIZE:
		return ""
	var base := (iz * TEX_SIZE + ix) * 4
	var best_ch := -1
	var best_val := 84 # ~33% umbral mínimo para activar superficie pintada
	for c in range(4):
		var v: int = _data[base + c]
		if v > best_val:
			best_val = v
			best_ch = c
	if best_ch >= 0:
		return BIOME_IDS[best_ch]
	return ""

func capture_region(world_pos: Vector3, radius: float) -> Dictionary:
	var r: float = maxf(radius, 1.0) + TEXEL_METERS
	var min_x := maxi(0, floori((world_pos.x - r - WORLD_MIN) / TEXEL_METERS))
	var max_x := mini(TEX_SIZE - 1, ceili((world_pos.x + r - WORLD_MIN) / TEXEL_METERS))
	var min_z := maxi(0, floori((world_pos.z - r - WORLD_MIN) / TEXEL_METERS))
	var max_z := mini(TEX_SIZE - 1, ceili((world_pos.z + r - WORLD_MIN) / TEXEL_METERS))
	if min_x > max_x or min_z > max_z:
		return {}
	var w := max_x - min_x + 1
	var h := max_z - min_z + 1
	var bytes := PackedByteArray()
	bytes.resize(w * h * 4)
	var dst := 0
	for iz in range(min_z, max_z + 1):
		var src := (iz * TEX_SIZE + min_x) * 4
		for i in range(w * 4):
			bytes[dst + i] = _data[src + i]
		dst += w * 4
	return { "x": min_x, "z": min_z, "w": w, "h": h, "bytes": bytes, "has_paint": _has_paint }

func restore_region(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	var min_x: int = int(snap.get("x", 0))
	var min_z: int = int(snap.get("z", 0))
	var w: int = int(snap.get("w", 0))
	var h: int = int(snap.get("h", 0))
	var bytes: PackedByteArray = snap.get("bytes", PackedByteArray())
	if w <= 0 or h <= 0 or bytes.size() != w * h * 4:
		return
	var src := 0
	for iz in range(min_z, min_z + h):
		var dst := (iz * TEX_SIZE + min_x) * 4
		for i in range(w * 4):
			_data[dst + i] = bytes[src + i]
		src += w * 4
	_has_paint = bool(snap.get("has_paint", true)) or _scan_has_paint()
	_sync_image_from_data()

func serialize_base64() -> String:
	if not _has_paint:
		return ""
	var png_buf: PackedByteArray = _image.save_png_to_buffer()
	if png_buf.is_empty():
		return ""
	return Marshalls.raw_to_base64(png_buf)

func deserialize_base64(b64: String) -> void:
	if b64 == "":
		clear()
		return
	var raw := Marshalls.base64_to_raw(b64)
	if raw.is_empty():
		clear()
		return
	var img := Image.new()
	if img.load_png_from_buffer(raw) != OK:
		clear()
		return
	if img.get_width() != TEX_SIZE or img.get_height() != TEX_SIZE:
		img.resize(TEX_SIZE, TEX_SIZE, Image.INTERPOLATE_BILINEAR)
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	_image = img
	_data = _image.get_data()
	_has_paint = _scan_has_paint()
	_texture.update(_image)

func _sync_image_from_data() -> void:
	_image.set_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8, _data)
	_texture.update(_image)

func _scan_has_paint() -> bool:
	for i in range(_data.size()):
		if _data[i] > 0:
			return true
	return false
