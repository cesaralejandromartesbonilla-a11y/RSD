## part_config.gd
## Configuración de una pieza: su identidad en el grid.
## Equivalente directo de la clase PartConfiguration de Screw Drivers.
## Un PartConfig describe DÓNDE y QUÉ es una pieza, sin estado físico de runtime.
## Es el "átomo" del sistema: blueprints, CarGraph, serialización todo lo usa.

class_name PartConfig
extends Resource

# ─── Datos de posición / orientación ───────────────────────────────────────
## Posición en el grid 3D discreto de micro-voxeles.
@export var position: Vector3i = Vector3i.ZERO
## Dirección "frontal" de la pieza (hacia dónde apunta su eje principal).
@export var direction: int = 0  # PartDirection.NORTH
## Rotación sobre el eje de dirección.
@export var rotation: int = 0   # PartRotation.UP
## Tipo de pieza (PartType enum).
@export var part_type: int = 0  # PartType.NONE
## Longitud en micro-voxeles (por defecto 3 para piezas estándar, extensible para ejes).
@export var length_in_voxels: int = 3

# ─── Constructor helper ────────────────────────────────────────────────────
static func make(p_type: int, p_pos: Vector3i,
		p_dir: int = 0, p_rot: int = 0, p_len: int = 3) -> PartConfig:
	var c := PartConfig.new()
	c.part_type = p_type
	c.position  = p_pos
	c.direction = p_dir
	c.rotation  = p_rot
	c.length_in_voxels = p_len
	if PartData.is_wheel(c.part_type):
		if p_len != 3:
			c.sync_wheel_type_and_length(true)
		else:
			c.sync_wheel_type_and_length(false)
	return c

## Sincroniza bidireccionalmente el tipo de rueda y su tier de tamaño (length_in_voxels)
func sync_wheel_type_and_length(has_explicit_len: bool = false) -> void:
	if not PartData.is_wheel(part_type):
		return

	if has_explicit_len:
		match length_in_voxels:
			1:
				if part_type in [31, 32, 33]: part_type = 26
				elif part_type in [49, 135]: part_type = 134
				elif part_type in [314, 315, 316]: part_type = 313
			2:
				if part_type in [26, 32, 33]: part_type = 31
				elif part_type in [134, 135]: part_type = 49
				elif part_type in [313, 315, 316]: part_type = 314
			3:
				if part_type in [26, 31, 33]: part_type = 32
				elif part_type in [134, 49]: part_type = 135
				elif part_type in [313, 314, 316]: part_type = 315
			4:
				if part_type in [26, 31, 32]: part_type = 33
				elif part_type in [134, 49]: part_type = 135
				elif part_type in [313, 314, 315]: part_type = 316
			5, 6:
				if part_type in [26, 31, 33]: part_type = 32
				elif part_type in [134, 49]: part_type = 135
				elif part_type in [313, 314, 316]: part_type = 315
			_:
				if length_in_voxels >= 7:
					if part_type in [26, 31, 32]: part_type = 33
					elif part_type in [134, 49]: part_type = 135
					elif part_type in [313, 314, 315]: part_type = 316
	else:
		match part_type:
			26, 134, 313: length_in_voxels = 1
			31, 49, 314:  length_in_voxels = 2
			32, 135, 315: length_in_voxels = 3
			33, 316:      length_in_voxels = 4
			_:            length_in_voxels = 2

## Clona profundamente este PartConfig
func clone() -> PartConfig:
	return PartConfig.make(part_type, position, direction, rotation, length_in_voxels)

# ─── Serialización ─────────────────────────────────────────────────────────
## Formato idéntico al de Screw Drivers: "tipo_x_y_z_dir_rot[_len]"
func to_file_string() -> String:
	if length_in_voxels != 3 or PartData.is_wheel(part_type):
		return "%d_%d_%d_%d_%d_%d_%d" % [
			part_type,
			position.x, position.y, position.z,
			direction,
			rotation,
			length_in_voxels
		]
	return "%d_%d_%d_%d_%d_%d" % [
		part_type,
		position.x, position.y, position.z,
		direction,
		rotation
	]

static func from_file_string(s: String) -> PartConfig:
	var parts := s.split("_")
	if parts.size() < 6:
		push_error("PartConfig.from_file_string: formato inválido '%s'" % s)
		return null
	var c := PartConfig.new()
	c.part_type = int(parts[0])
	c.position  = Vector3i(int(parts[1]), int(parts[2]), int(parts[3]))
	c.direction = int(parts[4])
	c.rotation  = int(parts[5])
	var has_explicit_len: bool = (parts.size() >= 7)
	if has_explicit_len:
		c.length_in_voxels = int(parts[6])
	else:
		c.length_in_voxels = 3
	if PartData.is_wheel(c.part_type):
		c.sync_wheel_type_and_length(has_explicit_len)
	return c

# ─── Hash compacto ─────────────────────────────────────────────────────────
## Mismo algoritmo que Screw Drivers: 12 bits x, 12 bits y, 12 bits z, 12 bits tipo.
## Permite comparaciones rápidas y uso como clave de diccionario.
func compute_hash() -> int:
	var h: int = (position.x + 2048) & 0xFFF
	h |= ((position.y + 2048) & 0xFFF) << 12
	h |= ((position.z + 2048) & 0xFFF) << 24
	h |= (part_type & 0xFFF) << 36
	h |= (direction & 0x7) << 48
	h |= (rotation & 0x3) << 51
	h |= (length_in_voxels & 0xF) << 53
	return h

# ─── Comparación ───────────────────────────────────────────────────────────
func equals(other: PartConfig) -> bool:
	if other == null:
		return false
	return (part_type == other.part_type
		and position   == other.position
		and direction  == other.direction
		and rotation   == other.rotation
		and length_in_voxels == other.length_in_voxels)

func _to_string() -> String:
	return "PartConfig(%s @ %s, len=%d)" % [part_type, position, length_in_voxels]

# ─── Geometría de micro-voxeles y orientación ──────────────────────────────
static func get_direction_vector(dir: int) -> Vector3i:
	match dir:
		0: return Vector3i(0, 0, 1)   # NORTH (+Z)
		1: return Vector3i(1, 0, 0)   # EAST (+X)
		2: return Vector3i(0, 0, -1)  # SOUTH (-Z)
		3: return Vector3i(-1, 0, 0)  # WEST (-X)
		4: return Vector3i(0, 1, 0)   # UP (+Y)
		5: return Vector3i(0, -1, 0)  # DOWN (-Y)
		_: return Vector3i(0, 0, 1)

static func get_orientation_basis(dir: int, rot: int) -> Array[Vector3i]:
	var fwd := get_direction_vector(dir)
	var base_up := Vector3i(0, 1, 0)
	var base_right := Vector3i(1, 0, 0)
	match dir:
		0: # NORTH (+Z)
			base_up = Vector3i(0, 1, 0)
			base_right = Vector3i(1, 0, 0)
		1: # EAST (+X)
			base_up = Vector3i(0, 1, 0)
			base_right = Vector3i(0, 0, -1)
		2: # SOUTH (-Z)
			base_up = Vector3i(0, 1, 0)
			base_right = Vector3i(-1, 0, 0)
		3: # WEST (-X)
			base_up = Vector3i(0, 1, 0)
			base_right = Vector3i(0, 0, 1)
		4: # UP (+Y)
			base_up = Vector3i(0, 0, -1)
			base_right = Vector3i(1, 0, 0)
		5: # DOWN (-Y)
			base_up = Vector3i(0, 0, 1)
			base_right = Vector3i(1, 0, 0)

	var right := base_right
	var up := base_up
	match rot % 4:
		0: # UP (0 deg)
			right = base_right
			up = base_up
		1: # RIGHT (90 deg)
			right = base_up
			up = -base_right
		2: # DOWN (180 deg)
			right = -base_right
			up = -base_up
		3: # LEFT (270 deg)
			right = -base_up
			up = base_right

	return [right, up, fwd]

## Acciones de rotación referencial 3D sobre los ejes del vehículo en pasos de 90°
enum ReferentialRotationAction {
	PITCH_UP = 0,    ## Cabeceo arriba (+90° eje X)
	PITCH_DOWN = 1,  ## Cabeceo abajo (-90° eje X)
	YAW_RIGHT = 2,   ## Guiñada derecha (+90° eje Y)
	YAW_LEFT = 3,    ## Guiñada izquierda (-90° eje Y)
	ROLL_CW = 4,     ## Rodamiento horario (+90° eje Z)
	ROLL_CCW = 5,    ## Rodamiento antihorario (-90° eje Z)
}

## Rota una orientación (dir, rot) referencialmente en el espacio 3D y retorna Vector2i(new_dir, new_rot).
static func rotate_referential(dir: int, rot: int, action: int) -> Vector2i:
	var basis_vecs: Array[Vector3i] = get_orientation_basis(dir, rot)
	var r: Vector3i = basis_vecs[0]
	var u: Vector3i = basis_vecs[1]
	var f: Vector3i = basis_vecs[2]

	var nr := apply_grid_rotation(r, action)
	var nu := apply_grid_rotation(u, action)
	var nf := apply_grid_rotation(f, action)

	return basis_to_dir_rot(nr, nu, nf)

static func apply_grid_rotation(v: Vector3i, action: int) -> Vector3i:
	match action:
		0: return Vector3i(v.x, v.z, -v.y)   # PITCH_UP (+90° X)
		1: return Vector3i(v.x, -v.z, v.y)  # PITCH_DOWN (-90° X)
		2: return Vector3i(v.z, v.y, -v.x)   # YAW_RIGHT (+90° Y)
		3: return Vector3i(-v.z, v.y, v.x)  # YAW_LEFT (-90° Y)
		4: return Vector3i(v.y, -v.x, v.z)   # ROLL_CW (+90° Z)
		5: return Vector3i(-v.y, v.x, v.z)  # ROLL_CCW (-90° Z)
		_: return v

static func basis_to_dir_rot(r: Vector3i, u: Vector3i, f: Vector3i) -> Vector2i:
	var new_dir: int = 0
	if f == Vector3i(0, 0, 1): new_dir = 0
	elif f == Vector3i(1, 0, 0): new_dir = 1
	elif f == Vector3i(0, 0, -1): new_dir = 2
	elif f == Vector3i(-1, 0, 0): new_dir = 3
	elif f == Vector3i(0, 1, 0): new_dir = 4
	elif f == Vector3i(0, -1, 0): new_dir = 5

	var base_b := get_orientation_basis(new_dir, 0)
	var bu := base_b[1]
	var br := base_b[0]

	var new_rot: int = 0
	if u == bu: new_rot = 0
	elif u == -br: new_rot = 1
	elif u == -bu: new_rot = 2
	elif u == br: new_rot = 3

	return Vector2i(new_dir, new_rot)

## Devuelve el conjunto de micro-voxeles absolutos ocupados por esta pieza en el espacio.
func get_occupied_voxels() -> Array[Vector3i]:
	var basis: Array[Vector3i] = get_orientation_basis(direction, rotation)
	var right: Vector3i = basis[0]
	var up: Vector3i = basis[1]
	var fwd: Vector3i = basis[2]

	var result: Array[Vector3i] = []

	if PartData.is_axle(part_type):
		var length: int = clampi(length_in_voxels, 1, PartData.MAX_EXTENDED_LENGTH)
		var half_len: int = length / 2
		for i in range(length):
			var w: int = i - half_len
			result.append(position + w * fwd)
		return result

	if PartData.is_gear(part_type):
		# Engranaje con espesor axial fino de 1 micro-voxel (w = 0)
		# Núcleo pasante libre (u=0, v=0) que permite múltiples engranajes coaxiales en el mismo eje
		for u in range(-1, 2):
			for v in range(-1, 2):
				if u == 0 and v == 0:
					continue # Núcleo pasante libre para eje coaxial
				result.append(position + u * right + v * up)
		return result

	if PartData.is_motor(part_type) or PartData.is_wheel(part_type):
		# Orificio central coaxial pasante 1x1x3 a lo largo del eje primario/rotación (w)
		for u in range(-1, 2):
			for v in range(-1, 2):
				for w in range(-1, 2):
					if u == 0 and v == 0:
						continue # Núcleo pasante libre para eje coaxial
					result.append(position + u * right + v * up + w * fwd)
		return result

	if PartData.is_furnace(part_type) or PartData.is_press(part_type):
		# Bloques industriales de 2 pisos de altura (1x2x1 bloques = 3x6x3 micro-voxeles)
		# Se expanden 1 bloque hacia arriba en la dirección 'up' (v en [-1, 4])
		for u in range(-1, 2):
			for v in range(-1, 5):
				for w in range(-1, 2):
					result.append(position + u * right + v * up + w * fwd)
		return result

	if PartData.is_structure(part_type):
		# Volumen sólido = footprint (ancho_X, alto_Y, largo_Z) en BLOQUES de
		# grid, cada bloque de PartData.SUBDIVISIONS micro-voxeles por eje, y un
		# ÚNICO túnel central pasante (u == 0, v == 0) a lo largo del eje
		# primario (w), igual que el bloque de chasis estándar.
		#
		# Con el footprint por defecto (1,1,1) esto da 3x3x3 - túnel 1x1x3 = 24
		# micro-voxeles: exactamente el mismo conjunto que generaba la rama
		# anterior, por lo que TODAS las piezas 0..377 conservan su geometría.
		var fp: Vector3i = PartData.get_footprint(part_type)
		var sub: int = PartData.SUBDIVISIONS
		var span_u: int = maxi(fp.x, 1) * sub
		var span_v: int = maxi(fp.y, 1) * sub
		var span_w: int = maxi(fp.z, 1) * sub
		# El eje axial admite extensión por `length_in_voxels` (vigas
		# extensibles): nunca encoge la huella declarada, solo la alarga.
		var requested: int = clampi(length_in_voxels, 3, PartData.MAX_EXTENDED_LENGTH)
		span_w = maxi(span_w, requested)
		var base_u: int = -span_u / 2
		var base_v: int = -span_v / 2
		var base_w: int = -span_w / 2
		# Orden idéntico al de la rama original (w exterior, luego u, luego v)
		# para que el caso default sea byte-idéntico también en orden de array.
		for w in range(span_w):
			var lw: int = base_w + w
			for u in range(span_u):
				var lu: int = base_u + u
				for v in range(span_v):
					var lv: int = base_v + v
					if lu == 0 and lv == 0:
						continue # Túnel pasante único (eje coaxial libre)
					result.append(position + lu * right + lv * up + lw * fwd)
		return result

	if PartData.is_weight(part_type):
		# Pesos de lastre compactos (1 micro-voxel de alta densidad)
		result.append(position)
		return result

	if PartData.is_aero_surface(part_type):
		match part_type:
			350: # PART_AERO_PLATE_1X1
				result.append(position)
			351: # PART_AERO_PLATE_1X2
				result.append(position)
				result.append(position + fwd)
			352: # PART_AERO_PLATE_2X2
				for u in [0, 1]:
					for w in [0, 1]:
						result.append(position + u * right + w * fwd)
			_:
				result.append(position)
		return result

	# Cualquier otra pieza: bloque 3x3x3 sólido
	for u in range(-1, 2):
		for v in range(-1, 2):
			for w in range(-1, 2):
				result.append(position + u * right + v * up + w * fwd)
	return result
