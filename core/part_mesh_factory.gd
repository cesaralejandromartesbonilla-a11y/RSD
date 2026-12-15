## part_mesh_factory.gd
## Fábrica de geometrías y mallas 3D para piezas en RSD.
## Diseñada con mallas de alta precisión PBR con proporciones y módulos idénticos:
##   • Ruedas: Malla original Tire (neumático con estrías) + Rim de aleación auténtica
##   • Engranajes: Geometría modular paramétrica de precisión con dientes trapezoidales
##     involutos, espesor uniforme (0.18), buje de acero maquinado y agujero central
##   • Ejes: Eje octagonal de acero pulido maquinado con longitud proporcional a micro-voxeles
##   • Motores: Bloque industrial de competición con túnel pasante coaxial y polea rotatoria
##   • Estructura: Bloques de chasis con túnel pasante central (Technic hole)
##   • Pines: Pasadores cilíndricos de fijación con chaflán

class_name PartMeshFactory
extends RefCounted

const EngineMeshBuilder = preload("res://core/meshes/engine_mesh_builder.gd")
const ModularEngineMeshBuilder = preload("res://core/meshes/modular_engine_mesh_builder.gd")
const FluidTankMeshBuilder = preload("res://core/meshes/fluid_tank_mesh_builder.gd")
const SuspensionMeshBuilder = preload("res://core/meshes/suspension_mesh_builder.gd")

static var _gear_mesh_cache: Dictionary = {} # cache_key -> ArrayMesh
static var _block_mesh_cache: Dictionary = {} # cell_size_key -> ArrayMesh
static var _beam_mesh_cache: Dictionary = {} # cache_key -> ArrayMesh
static var _motor_body_mesh_cache: Dictionary = {} # cell_size_key -> ArrayMesh
static var _tube_mesh_cache: Dictionary = {} # key -> ArrayMesh
static var _axle_mesh_cache: Dictionary = {} # cache_key -> Mesh
static var _pin_mesh_cache: Mesh = null

# ─── Mallas 3D originales cargadas ─────────────────────────────────────────────
static var _resources_initialized: bool = false
static var _mesh_tire: Mesh = null
static var _mesh_rim: Mesh = null

# ─── Materiales PBR en caché ───────────────────────────────────────────────────
static var _mat_brass: StandardMaterial3D = null
static var _mat_steel: StandardMaterial3D = null
static var _mat_dark_metal: StandardMaterial3D = null
static var _mat_tire: StandardMaterial3D = null
static var _mat_rim: StandardMaterial3D = null
static var _mat_motor: StandardMaterial3D = null
static var _mat_motor_fin: StandardMaterial3D = null
static var _mat_wood_pin: StandardMaterial3D = null
static var _mat_structure: StandardMaterial3D = null
static var _mat_hole: StandardMaterial3D = null
static var _mat_aero_plate: StandardMaterial3D = null

static func _init_resources() -> void:
	if _resources_initialized:
		return
	_resources_initialized = true

	# 1. Cargar mallas de rueda auténticas (Tire + Rim)
	_mesh_tire = _load_mesh("res://assets/models/Tire.obj")
	if _mesh_tire == null:
		_mesh_tire = _load_mesh("res://assets/models/wheel_street.obj")
	_mesh_rim = _load_mesh("res://assets/models/wheel_rim.obj")

	# 2. Materiales PBR calibrados
	_mat_brass = StandardMaterial3D.new()
	_mat_brass.albedo_color = Color(0.85, 0.68, 0.22) # Latón / bronce pulido
	_mat_brass.metallic = 0.88
	_mat_brass.roughness = 0.28

	_mat_steel = StandardMaterial3D.new()
	_mat_steel.albedo_color = Color(0.72, 0.74, 0.78) # Acero maquinado brillante
	_mat_steel.metallic = 0.95
	_mat_steel.roughness = 0.18

	_mat_dark_metal = StandardMaterial3D.new()
	_mat_dark_metal.albedo_color = Color(0.22, 0.23, 0.26) # Acero fundido / soporte
	_mat_dark_metal.metallic = 0.70
	_mat_dark_metal.roughness = 0.45

	_mat_tire = StandardMaterial3D.new()
	_mat_tire.albedo_color = Color(0.10, 0.10, 0.12) # Caucho sintético negro mate
	_mat_tire.roughness = 0.92
	_mat_tire.metallic = 0.05

	_mat_rim = StandardMaterial3D.new()
	_mat_rim.albedo_color = Color(0.88, 0.90, 0.94) # Aleación aluminio/magnesio
	_mat_rim.metallic = 0.90
	_mat_rim.roughness = 0.20

	_mat_motor = StandardMaterial3D.new()
	_mat_motor.albedo_color = Color(0.95, 0.42, 0.10) # Naranja competición
	_mat_motor.metallic = 0.50
	_mat_motor.roughness = 0.35
	_mat_motor.emission_enabled = true
	_mat_motor.emission = Color(0.95, 0.42, 0.10) * 0.20

	_mat_motor_fin = StandardMaterial3D.new()
	_mat_motor_fin.albedo_color = Color(0.35, 0.37, 0.40) # Disipador aluminio extruido
	_mat_motor_fin.metallic = 0.85
	_mat_motor_fin.roughness = 0.30

	_mat_wood_pin = StandardMaterial3D.new()
	_mat_wood_pin.albedo_color = Color(0.74, 0.54, 0.34) # Madera / pasador
	_mat_wood_pin.roughness = 0.75

	_mat_structure = StandardMaterial3D.new()
	_mat_structure.albedo_color = Color(0.26, 0.48, 0.82) # Azul industrial polímero
	_mat_structure.roughness = 0.55
	_mat_structure.metallic = 0.15

	_mat_hole = StandardMaterial3D.new()
	_mat_hole.albedo_color = Color(0.12, 0.13, 0.15) # Interior hueco
	_mat_hole.roughness = 0.90

	_mat_aero_plate = StandardMaterial3D.new()
	_mat_aero_plate.albedo_color = Color(0.16, 0.17, 0.19) # Fibra de carbono / anodizado oscuro
	_mat_aero_plate.metallic = 0.40
	_mat_aero_plate.roughness = 0.35

static func _load_mesh(path: String) -> Mesh:
	if ResourceLoader.exists(path):
		var res: Variant = load(path)
		if res != null and res is Mesh:
			return res as Mesh
	return null

## Crea un nodo visual completo con orientación correcta para un PartConfig.
## Si la pieza es rotatoria (engranaje o eje), incluye un hijo 'Rotator' que gira en su eje local Y.
static func create_visual_node(config: PartConfig, cell_size: float) -> Node3D:
	_init_resources()

	var root := Node3D.new()
	root.name = "PartVisual_%d" % config.part_type
	var props := PartData.get_props(config.part_type)

	if props.is_gear:
		var rotator := Node3D.new()
		rotator.name = "Rotator"
		root.add_child(rotator)

		var gear_radius: int = props.gear_radius
		if gear_radius <= 0:
			gear_radius = 1

		# Malla paramétrica de precisión con dientes involutos y orificio pasante central
		var mi := MeshInstance3D.new()
		mi.mesh = get_gear_mesh(gear_radius, cell_size)
		mi.material_override = _mat_brass
		rotator.add_child(mi)

		# Buje central de acero maquinado con orificio pasante (donut)
		var hub_mi := MeshInstance3D.new()
		var r_bore: float = (cell_size / 3.0) * 0.48
		var r_hub_outer: float = r_bore + cell_size * 0.04
		hub_mi.mesh = get_tube_mesh(r_bore, r_hub_outer, cell_size * 0.20, 16)
		hub_mi.material_override = _mat_steel
		rotator.add_child(hub_mi)

		_apply_direction_orientation(root, config.direction)

	elif props.is_axle:
		var rotator := Node3D.new()
		rotator.name = "Rotator"
		root.add_child(rotator)

		var mi := MeshInstance3D.new()
		var axle_len: int = config.length_in_voxels if config.length_in_voxels > 0 else 3
		mi.mesh = get_axle_mesh_for_length(cell_size, axle_len)
		mi.material_override = _mat_steel
		rotator.add_child(mi)

		_apply_direction_orientation(root, config.direction)

	elif props.is_motor:
		var r_bore: float = (cell_size / 3.0) * 0.48
		var r_socket_outer: float = r_bore + cell_size * 0.04
		var motor_node := EngineMeshBuilder.build_motor_visual(
			config.part_type,
			cell_size,
			get_motor_body_mesh(cell_size),
			get_tube_mesh(r_bore, r_socket_outer, cell_size * 0.20, 16)
		)
		for child in motor_node.get_children():
			motor_node.remove_child(child)
			root.add_child(child)
		motor_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif props.is_wheel:
		var w_rad: float = PartData.get_wheel_radius(config.part_type, config.length_in_voxels)
		var wheel_node := create_wheel_visual(w_rad, cell_size)
		root.add_child(wheel_node)
		_apply_direction_orientation(root, config.direction)

	elif PartData.is_modular_engine_part(config.part_type):
		var r_bore_m: float = (cell_size / 3.0) * 0.48
		var r_outer_m: float = r_bore_m + cell_size * 0.04
		var mod_node := ModularEngineMeshBuilder.build_part_visual(
			config.part_type,
			cell_size,
			get_motor_body_mesh(cell_size),
			get_tube_mesh(r_bore_m, r_outer_m, cell_size * 0.20, 16)
		)
		for child in mod_node.get_children():
			mod_node.remove_child(child)
			root.add_child(child)
		mod_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_suspension(config.part_type):
		var susp_node := SuspensionMeshBuilder.build_suspension_visual(config.part_type, cell_size)
		for child in susp_node.get_children():
			susp_node.remove_child(child)
			root.add_child(child)
		susp_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_brake(config.part_type):
		var brk_node := SuspensionMeshBuilder.build_brake_visual(cell_size, config.part_type)
		for child in brk_node.get_children():
			brk_node.remove_child(child)
			root.add_child(child)
		brk_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_piston(config.part_type):
		var pst_node := SuspensionMeshBuilder.build_piston_visual(cell_size, config.part_type)
		for child in pst_node.get_children():
			pst_node.remove_child(child)
			root.add_child(child)
		pst_node.free()
		_apply_direction_orientation(root, config.direction)

	elif PartData.is_seat(config.part_type):
		var seat_node := SuspensionMeshBuilder.build_seat_visual(cell_size)
		for child in seat_node.get_children():
			seat_node.remove_child(child)
			root.add_child(child)
		seat_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_fluid_tank(config.part_type):
		var tank_node := FluidTankMeshBuilder.build_tank_visual(cell_size)
		for child in tank_node.get_children():
			tank_node.remove_child(child)
			root.add_child(child)
		tank_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_data_bridge(config.part_type):
		var db_node := FluidTankMeshBuilder.build_data_bridge_visual(cell_size)
		for child in db_node.get_children():
			db_node.remove_child(child)
			root.add_child(child)
		db_node.free()
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_aero_surface(config.part_type):
		var plate_node := create_aero_plate_visual(config.part_type, cell_size)
		root.add_child(plate_node)
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_extractor(config.part_type):
		var extractor_node := create_extractor_drill_visual(cell_size)
		root.add_child(extractor_node)
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_conveyor(config.part_type):
		var conveyor_node := create_conveyor_belt_visual(cell_size)
		root.add_child(conveyor_node)
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_furnace(config.part_type):
		var furnace_node := create_furnace_visual(cell_size)
		root.add_child(furnace_node)
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_press(config.part_type):
		var press_node := create_press_visual(cell_size)
		root.add_child(press_node)
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_sell_zone(config.part_type):
		var sell_node := create_sell_zone_visual(cell_size)
		root.add_child(sell_node)
		_apply_part_basis(root, config.direction, config.rotation)

	elif PartData.is_storage_hopper(config.part_type):
		var hopper_node := create_storage_hopper_visual(cell_size)
		root.add_child(hopper_node)
		_apply_part_basis(root, config.direction, config.rotation)

	else:
		# Pines y conectores de madera
		if (config.part_type == 2 or config.part_type == 10):
			var mi := MeshInstance3D.new()
			mi.mesh = get_pin_mesh(cell_size)
			mi.material_override = _mat_wood_pin
			root.add_child(mi)
			_apply_direction_orientation(root, config.direction)
		else:
			# Bloque de chasis modular con orificio central tipo LEGO Technic
			# Se instancia hijo con orientación neutra y se aplica la base al nodo raíz
			var block_node := create_chassis_block_visual(cell_size, 0, config.length_in_voxels, 0)
			root.add_child(block_node)
			_apply_part_basis(root, config.direction, config.rotation)

	return root

## Crea un ensamblado visual completo de rueda (Tire + Llanta) con radio dado.
## El eje de rodadura está alineado a lo largo del eje local Y.
static func create_wheel_visual(radius: float, cell_size: float) -> Node3D:
	_init_resources()
	var wheel_node := Node3D.new()
	wheel_node.name = "WheelVisual"

	if _mesh_tire != null:
		# Neumático auténtico de Screw Drivers
		var tire_mi := MeshInstance3D.new()
		tire_mi.name = "Tire"
		tire_mi.mesh = _mesh_tire
		tire_mi.material_override = _mat_tire
		# Raw diameter en XZ es 0.049, espesor en Y es 0.027
		var s_t: float = (radius * 2.0 / 0.049)
		tire_mi.scale = Vector3(s_t, s_t * 0.70, s_t)
		wheel_node.add_child(tire_mi)

		# Llanta de aleación central
		if _mesh_rim != null:
			var rim_mi := MeshInstance3D.new()
			rim_mi.name = "Rim"
			rim_mi.mesh = _mesh_rim
			rim_mi.material_override = _mat_rim
			rim_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			var s_r: float = (radius * 1.16 / 0.0652)
			rim_mi.scale = Vector3(s_r * 2.0, s_r, s_r)
			wheel_node.add_child(rim_mi)
	else:
		# Fallback procedural
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = radius * 0.95
		cyl.bottom_radius = radius * 0.95
		cyl.height = cell_size * 0.38
		mi.mesh = cyl
		mi.material_override = _mat_tire
		wheel_node.add_child(mi)

		var rim := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.40, radius * 1.6, radius * 0.22)
		rim.mesh = bm
		rim.material_override = _mat_rim
		wheel_node.add_child(rim)

	return wheel_node

## Crea una superficie aerodinámica delgada (plancha tipo fibra de carbono)
static func create_aero_plate_visual(part_type: int, cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "AeroPlateVisual"
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var s: float = cell_size / 3.0
	var t: float = s * 0.15

	match part_type:
		351: # 1x2 (1 de ancho, 2 de largo hacia +Z)
			bm.size = Vector3(s * 0.95, t, s * 1.95)
			mi.position = Vector3(0.0, 0.0, s * 0.5)
		352: # 2x2 (2 de ancho hacia +X, 2 de largo hacia +Z)
			bm.size = Vector3(s * 1.95, t, s * 1.95)
			mi.position = Vector3(s * 0.5, 0.0, s * 0.5)
		_: # 1x1
			bm.size = Vector3(s * 0.95, t, s * 0.95)
			mi.position = Vector3.ZERO

	mi.mesh = bm
	mi.material_override = _mat_aero_plate
	node.add_child(mi)
	return node

static func create_extractor_drill_visual(cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "ExtractorVisual"

	# 1. Carcasa principal (Bloque industrial amarillo minero)
	var body_mi := MeshInstance3D.new()
	var b_mesh := BoxMesh.new()
	b_mesh.size = Vector3(cell_size * 0.90, cell_size * 0.90, cell_size * 0.65)
	body_mi.mesh = b_mesh
	body_mi.position = Vector3(0.0, 0.0, -cell_size * 0.12)
	var mat_ext := StandardMaterial3D.new()
	mat_ext.albedo_color = Color(0.88, 0.62, 0.12) # Amarillo minero
	mat_ext.metallic = 0.65
	mat_ext.roughness = 0.38
	body_mi.material_override = mat_ext
	node.add_child(body_mi)

	# 2. Punta perforadora rotatoria (Broca cónica en +Z)
	var rotator := Node3D.new()
	rotator.name = "Rotator"
	rotator.position = Vector3(0.0, 0.0, cell_size * 0.22)
	node.add_child(rotator)

	var drill_mi := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.01
	cone.bottom_radius = cell_size * 0.32
	cone.height = cell_size * 0.45
	cone.radial_segments = 12
	drill_mi.mesh = cone
	drill_mi.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	drill_mi.position = Vector3(0.0, 0.0, cell_size * 0.20)
	drill_mi.material_override = _mat_steel
	rotator.add_child(drill_mi)

	# Aletas helicoidales en la broca
	for angle in [0.0, 90.0, 180.0, 270.0]:
		var fin := MeshInstance3D.new()
		var fin_box := BoxMesh.new()
		fin_box.size = Vector3(cell_size * 0.03, cell_size * 0.08, cell_size * 0.35)
		fin.mesh = fin_box
		fin.rotation = Vector3(0.0, 0.0, deg_to_rad(angle))
		fin.position = Vector3(0.0, 0.0, cell_size * 0.15)
		fin.material_override = _mat_dark_metal
		rotator.add_child(fin)

	# 3. Salida / Tobera eyectora (Chute) en la parte trasera-superior
	var chute_mi := MeshInstance3D.new()
	var chute_box := BoxMesh.new()
	chute_box.size = Vector3(cell_size * 0.42, cell_size * 0.35, cell_size * 0.42)
	chute_mi.mesh = chute_box
	chute_mi.rotation = Vector3(deg_to_rad(-25.0), 0.0, 0.0)
	chute_mi.position = Vector3(0.0, cell_size * 0.32, -cell_size * 0.28)
	chute_mi.material_override = _mat_dark_metal
	node.add_child(chute_mi)

	# Orificio hueco de salida
	var hole_mi := MeshInstance3D.new()
	var hole_box := BoxMesh.new()
	hole_box.size = Vector3(cell_size * 0.32, cell_size * 0.05, cell_size * 0.32)
	hole_mi.mesh = hole_box
	hole_mi.position = Vector3(0.0, cell_size * 0.45, -cell_size * 0.35)
	hole_mi.material_override = _mat_hole
	node.add_child(hole_mi)

	# Marcador para el punto de eyección
	var spawn_marker := Marker3D.new()
	spawn_marker.name = "SpawnMarker"
	spawn_marker.position = Vector3(0.0, cell_size * 0.50, -cell_size * 0.45)
	node.add_child(spawn_marker)

	return node

static func create_conveyor_belt_visual(cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "ConveyorVisual"

	# 1. Chasis / Bastidor inferior
	var frame_mi := MeshInstance3D.new()
	frame_mi.name = "BeltFrame"
	var f_box := BoxMesh.new()
	f_box.size = Vector3(cell_size * 0.92, cell_size * 0.30, cell_size * 0.95)
	frame_mi.mesh = f_box
	frame_mi.position = Vector3(0.0, -cell_size * 0.25, 0.0)
	frame_mi.material_override = _mat_dark_metal
	node.add_child(frame_mi)

	# 2. Superficie de la cinta (Banda transportadora)
	var belt_mi := MeshInstance3D.new()
	belt_mi.name = "BeltSurface"
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.76, cell_size * 0.06, cell_size * 0.92)
	belt_mi.mesh = b_box
	belt_mi.position = Vector3(0.0, 0.0, 0.0)
	var mat_belt := StandardMaterial3D.new()
	mat_belt.albedo_color = Color(0.12, 0.13, 0.15) # Goma negra
	mat_belt.roughness = 0.85
	belt_mi.material_override = mat_belt
	node.add_child(belt_mi)

	# Flecha direccional en la superficie (+Z hacia adelante en el flujo de la cinta)
	var arrow_mi := MeshInstance3D.new()
	var a_mesh := PrismMesh.new()
	a_mesh.size = Vector3(cell_size * 0.30, cell_size * 0.30, cell_size * 0.02)
	arrow_mi.mesh = a_mesh
	arrow_mi.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
	arrow_mi.position = Vector3(0.0, 0.035, 0.0)
	var mat_arrow := StandardMaterial3D.new()
	mat_arrow.albedo_color = Color(0.95, 0.85, 0.20) # Amarillo reflectante
	arrow_mi.material_override = mat_arrow
	node.add_child(arrow_mi)

	# 3. Rodillos cilíndricos en los extremos (frontal y trasero)
	for z_pos in [-cell_size * 0.44, cell_size * 0.44]:
		var roller := MeshInstance3D.new()
		var r_cyl := CylinderMesh.new()
		r_cyl.top_radius = cell_size * 0.06
		r_cyl.bottom_radius = cell_size * 0.06
		r_cyl.height = cell_size * 0.80
		r_cyl.radial_segments = 12
		roller.mesh = r_cyl
		roller.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		roller.position = Vector3(0.0, -cell_size * 0.02, z_pos)
		roller.material_override = _mat_steel
		node.add_child(roller)

	# 4. Barandillas laterales de contención (+/- X)
	for x_side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var r_box := BoxMesh.new()
		r_box.size = Vector3(cell_size * 0.08, cell_size * 0.22, cell_size * 0.95)
		rail.mesh = r_box
		rail.position = Vector3(x_side * (cell_size * 0.42), cell_size * 0.10, 0.0)
		rail.material_override = _mat_structure
		node.add_child(rail)

	return node


## Crea un bloque horno industrial de 2 bloques de altura (1x2x1) con entrada y salida a ras de cinta
static func create_furnace_visual(cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "FurnaceVisual"

	# 1. Carcasa principal de 2 bloques de altura de ladrillo refractario oscuro
	var body_mi := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.90, cell_size * 1.95, cell_size * 0.90)
	body_mi.mesh = b_box
	body_mi.position = Vector3(0.0, cell_size * 0.50, 0.0) # Centrado entre piso 1 (Y=0) y piso 2 (Y=cell_size)
	var mat_furnace := StandardMaterial3D.new()
	mat_furnace.albedo_color = Color(0.24, 0.20, 0.18)
	mat_furnace.roughness = 0.85
	body_mi.material_override = mat_furnace
	node.add_child(body_mi)

	# 2. Chimenea vertical superior en el techo del segundo bloque
	var chimney_mi := MeshInstance3D.new()
	var c_cyl := CylinderMesh.new()
	c_cyl.top_radius = cell_size * 0.14
	c_cyl.bottom_radius = cell_size * 0.18
	c_cyl.height = cell_size * 0.45
	c_cyl.radial_segments = 12
	chimney_mi.mesh = c_cyl
	chimney_mi.position = Vector3(0.0, cell_size * 1.65, 0.0)
	chimney_mi.material_override = _mat_dark_metal
	node.add_child(chimney_mi)

	# 3. Ventana de combustión / cámara térmica superior emisiva
	var fire_mi := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(cell_size * 0.45, cell_size * 0.35, cell_size * 0.04)
	fire_mi.mesh = f_box
	fire_mi.position = Vector3(0.0, cell_size * 0.75, cell_size * 0.46)
	var mat_fire := StandardMaterial3D.new()
	mat_fire.albedo_color = Color(1.0, 0.45, 0.08)
	mat_fire.emission_enabled = true
	mat_fire.emission = Color(1.0, 0.38, 0.05)
	mat_fire.emission_energy_multiplier = 2.8
	fire_mi.material_override = mat_fire
	node.add_child(fire_mi)

	# 4. Túnel de entrada trasero a ras de cinta (Y = 0.0)
	var in_tunnel := MeshInstance3D.new()
	var in_box := BoxMesh.new()
	in_box.size = Vector3(cell_size * 0.55, cell_size * 0.38, cell_size * 0.15)
	in_tunnel.mesh = in_box
	in_tunnel.position = Vector3(0.0, 0.08, -cell_size * 0.44)
	in_tunnel.material_override = _mat_hole
	node.add_child(in_tunnel)

	var drop_marker := Marker3D.new()
	drop_marker.name = "DropMarker"
	drop_marker.position = Vector3(0.0, 0.0, -cell_size * 0.35)
	node.add_child(drop_marker)

	# 5. Boca de salida frontal a ras de cinta (Y = 0.0)
	var out_tunnel := MeshInstance3D.new()
	var out_box := BoxMesh.new()
	out_box.size = Vector3(cell_size * 0.55, cell_size * 0.38, cell_size * 0.15)
	out_tunnel.mesh = out_box
	out_tunnel.position = Vector3(0.0, 0.08, cell_size * 0.44)
	out_tunnel.material_override = _mat_hole
	node.add_child(out_tunnel)

	# Rampa de colada plana a ras de cinta
	var spout_mi := MeshInstance3D.new()
	var s_box := BoxMesh.new()
	s_box.size = Vector3(cell_size * 0.48, cell_size * 0.04, cell_size * 0.22)
	spout_mi.mesh = s_box
	spout_mi.position = Vector3(0.0, -0.01, cell_size * 0.44)
	spout_mi.material_override = _mat_steel
	node.add_child(spout_mi)

	var eject_marker := Marker3D.new()
	eject_marker.name = "EjectMarker"
	eject_marker.position = Vector3(0.0, 0.0, cell_size * 0.45)
	node.add_child(eject_marker)

	return node

## Crea un bloque prensa mecánica industrial de 2 bloques de altura (1x2x1) con entrada y salida a ras de cinta
static func create_press_visual(cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "PressVisual"

	# 1. Columnas laterales de soporte de 2 bloques de altura (Pórtico azul maquinaria)
	var mat_frame := StandardMaterial3D.new()
	mat_frame.albedo_color = Color(0.20, 0.35, 0.55)
	mat_frame.metallic = 0.5
	mat_frame.roughness = 0.4

	for x_side in [-1.0, 1.0]:
		var col_mi := MeshInstance3D.new()
		var col_box := BoxMesh.new()
		col_box.size = Vector3(cell_size * 0.18, cell_size * 1.95, cell_size * 0.65)
		col_mi.mesh = col_box
		col_mi.position = Vector3(x_side * (cell_size * 0.36), cell_size * 0.50, 0.0)
		col_mi.material_override = mat_frame
		node.add_child(col_mi)

	# Viga transversal superior del pórtico en el segundo bloque
	var beam_mi := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.90, cell_size * 0.28, cell_size * 0.68)
	beam_mi.mesh = b_box
	beam_mi.position = Vector3(0.0, cell_size * 1.35, 0.0)
	beam_mi.material_override = mat_frame
	node.add_child(beam_mi)

	# Cilindro hidráulico superior
	var cyl_mi := MeshInstance3D.new()
	var cy_mesh := CylinderMesh.new()
	cy_mesh.top_radius = cell_size * 0.18
	cy_mesh.bottom_radius = cell_size * 0.18
	cy_mesh.height = cell_size * 0.45
	cyl_mi.mesh = cy_mesh
	cyl_mi.position = Vector3(0.0, cell_size * 1.10, 0.0)
	cyl_mi.material_override = _mat_dark_metal
	node.add_child(cyl_mi)

	# 2. Bancada plana inferior a ras de cinta (Y = 0.0)
	var anvil_mi := MeshInstance3D.new()
	var a_box := BoxMesh.new()
	a_box.size = Vector3(cell_size * 0.88, cell_size * 0.15, cell_size * 0.88)
	anvil_mi.mesh = a_box
	anvil_mi.position = Vector3(0.0, -cell_size * 0.15, 0.0)
	anvil_mi.material_override = _mat_dark_metal
	node.add_child(anvil_mi)

	# 3. Pistón hidráulico animable (nodo "Piston") que desciende desde el bloque superior
	var piston := Node3D.new()
	piston.name = "Piston"
	piston.position = Vector3(0.0, cell_size * 0.70, 0.0)
	node.add_child(piston)

	# Vástago cilíndrico de acero pulido
	var shaft_mi := MeshInstance3D.new()
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = cell_size * 0.10
	s_cyl.bottom_radius = cell_size * 0.10
	s_cyl.height = cell_size * 0.75
	s_cyl.radial_segments = 12
	shaft_mi.mesh = s_cyl
	shaft_mi.position = Vector3(0.0, cell_size * 0.30, 0.0)
	shaft_mi.material_override = _mat_steel
	piston.add_child(shaft_mi)

	# Cabezal de impacto / martillo prensador plano
	var head_mi := MeshInstance3D.new()
	var h_box := BoxMesh.new()
	h_box.size = Vector3(cell_size * 0.50, cell_size * 0.12, cell_size * 0.50)
	head_mi.mesh = h_box
	head_mi.position = Vector3(0.0, 0.0, 0.0)
	head_mi.material_override = _mat_dark_metal
	piston.add_child(head_mi)

	# 4. Túnel de entrada trasero a ras de cinta (Y = 0.0)
	var in_tunnel := MeshInstance3D.new()
	var in_box := BoxMesh.new()
	in_box.size = Vector3(cell_size * 0.55, cell_size * 0.38, cell_size * 0.15)
	in_tunnel.mesh = in_box
	in_tunnel.position = Vector3(0.0, 0.08, -cell_size * 0.44)
	in_tunnel.material_override = _mat_hole
	node.add_child(in_tunnel)

	var drop_marker := Marker3D.new()
	drop_marker.name = "DropMarker"
	drop_marker.position = Vector3(0.0, 0.0, -cell_size * 0.35)
	node.add_child(drop_marker)

	# 5. Salida frontal a ras de cinta (Y = 0.0)
	var out_tunnel := MeshInstance3D.new()
	var out_box := BoxMesh.new()
	out_box.size = Vector3(cell_size * 0.55, cell_size * 0.38, cell_size * 0.15)
	out_tunnel.mesh = out_box
	out_tunnel.position = Vector3(0.0, 0.08, cell_size * 0.44)
	out_tunnel.material_override = _mat_hole
	node.add_child(out_tunnel)

	var ramp_mi := MeshInstance3D.new()
	var rm_box := BoxMesh.new()
	rm_box.size = Vector3(cell_size * 0.48, cell_size * 0.04, cell_size * 0.22)
	ramp_mi.mesh = rm_box
	ramp_mi.position = Vector3(0.0, -0.01, cell_size * 0.44)
	ramp_mi.material_override = _mat_steel
	node.add_child(ramp_mi)

	var eject_marker := Marker3D.new()
	eject_marker.name = "EjectMarker"
	eject_marker.position = Vector3(0.0, 0.0, cell_size * 0.45)
	node.add_child(eject_marker)

	return node

## Crea un bloque terminal de venta con tolva de liquidación, luz holográfica y colector de créditos
static func create_sell_zone_visual(cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "SellZoneVisual"

	# 1. Carcasa principal de soporte
	var body_mi := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(cell_size * 0.90, cell_size * 0.40, cell_size * 0.90)
	body_mi.mesh = b_box
	body_mi.position = Vector3(0.0, -cell_size * 0.25, 0.0)
	var mat_sell := StandardMaterial3D.new()
	mat_sell.albedo_color = Color(0.12, 0.35, 0.22) # Verde industrial
	mat_sell.metallic = 0.6
	mat_sell.roughness = 0.35
	body_mi.material_override = mat_sell
	node.add_child(body_mi)

	# 2. Embudo receptor superior
	var funnel_mi := MeshInstance3D.new()
	var f_box := BoxMesh.new()
	f_box.size = Vector3(cell_size * 0.82, cell_size * 0.25, cell_size * 0.82)
	funnel_mi.mesh = f_box
	funnel_mi.position = Vector3(0.0, cell_size * 0.05, 0.0)
	funnel_mi.material_override = _mat_dark_metal
	node.add_child(funnel_mi)

	# 3. Luz / Panel de liquidación holográfico verde esmeralda
	var light_mi := MeshInstance3D.new()
	var l_cyl := CylinderMesh.new()
	l_cyl.top_radius = cell_size * 0.25
	l_cyl.bottom_radius = cell_size * 0.25
	l_cyl.height = cell_size * 0.04
	light_mi.mesh = l_cyl
	light_mi.position = Vector3(0.0, cell_size * 0.18, 0.0)
	var mat_light := StandardMaterial3D.new()
	mat_light.albedo_color = Color(0.2, 0.9, 0.4)
	mat_light.emission_enabled = true
	mat_light.emission = Color(0.25, 0.95, 0.45)
	mat_light.emission_energy_multiplier = 3.0
	light_mi.material_override = mat_light
	node.add_child(light_mi)

	var marker := Marker3D.new()
	marker.name = "AbsorbMarker"
	marker.position = Vector3(0.0, 0.0, 0.0)
	node.add_child(marker)

	return node

## Crea un bloque tolva de almacén con cuerpo cúbico reforzado, tolva de carga y compuerta de salida
static func create_storage_hopper_visual(cell_size: float) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "StorageHopperVisual"

	# 1. Contenedor de almacenamiento masivo
	var tank_mi := MeshInstance3D.new()
	var t_box := BoxMesh.new()
	t_box.size = Vector3(cell_size * 0.90, cell_size * 0.75, cell_size * 0.90)
	tank_mi.mesh = t_box
	tank_mi.position = Vector3(0.0, -cell_size * 0.05, 0.0)
	var mat_tank := StandardMaterial3D.new()
	mat_tank.albedo_color = Color(0.35, 0.38, 0.42) # Chapa metálica reforzada
	mat_tank.metallic = 0.7
	mat_tank.roughness = 0.4
	tank_mi.material_override = mat_tank
	node.add_child(tank_mi)

	# 2. Tolva receptora superior abierta
	var top_mi := MeshInstance3D.new()
	var tp_box := BoxMesh.new()
	tp_box.size = Vector3(cell_size * 0.80, cell_size * 0.15, cell_size * 0.80)
	top_mi.mesh = tp_box
	top_mi.position = Vector3(0.0, cell_size * 0.38, 0.0)
	top_mi.material_override = _mat_dark_metal
	node.add_child(top_mi)

	var drop_marker := Marker3D.new()
	drop_marker.name = "DropMarker"
	drop_marker.position = Vector3(0.0, cell_size * 0.45, 0.0)
	node.add_child(drop_marker)

	# 3. Compuerta / Rampa frontal de extracción
	var gate_mi := MeshInstance3D.new()
	var g_box := BoxMesh.new()
	g_box.size = Vector3(cell_size * 0.45, cell_size * 0.15, cell_size * 0.25)
	gate_mi.mesh = g_box
	gate_mi.position = Vector3(0.0, -cell_size * 0.28, cell_size * 0.42)
	gate_mi.material_override = _mat_steel
	node.add_child(gate_mi)

	var eject_marker := Marker3D.new()
	eject_marker.name = "EjectMarker"
	eject_marker.position = Vector3(0.0, -cell_size * 0.25, cell_size * 0.48)
	node.add_child(eject_marker)

	return node

static func create_chassis_block_visual(cell_size: float, direction: int = 0, length_in_voxels: int = 3, rotation: int = 0) -> Node3D:
	_init_resources()
	var node := Node3D.new()
	node.name = "ChassisBlock"

	var mi := MeshInstance3D.new()
	var len_v: int = maxi(3, length_in_voxels)
	if len_v == 3:
		mi.mesh = get_chassis_block_mesh(cell_size)
	else:
		mi.mesh = get_chassis_beam_mesh(cell_size, len_v)
	mi.material_override = _mat_structure
	node.add_child(mi)

	_apply_part_basis(node, direction, rotation)
	return node

static func get_chassis_beam_mesh(cell_size: float, length_in_voxels: int = 3) -> ArrayMesh:
	var len_v: int = maxi(3, length_in_voxels)
	var cache_key: String = "%d_%d" % [int(round(cell_size * 1000.0)), len_v]
	if _beam_mesh_cache.has(cache_key):
		return _beam_mesh_cache[cache_key]

	var len_factor: float = float(len_v) / 3.0
	var outer_size := Vector3(cell_size * 0.92, cell_size * 0.92, cell_size * len_factor * 0.92)
	var bore_size: float = cell_size / 3.0
	var mesh := _build_hollow_box_mesh(outer_size, bore_size)
	_beam_mesh_cache[cache_key] = mesh
	return mesh

## Retorna la malla y escala representativa para la previsualización fantasma (Ghost) en BuildMode.


## Retorna la malla y escala representativa para la previsualización fantasma (Ghost) en BuildMode.
static func get_part_ghost_mesh_and_scale(part_type: int, cell_size: float, length_in_voxels: int = 3) -> Dictionary:
	_init_resources()
	var props := PartData.get_props(part_type)

	if props.is_gear:
		var r: int = maxi(1, props.gear_radius)
		return { "mesh": get_gear_mesh(r, cell_size), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif props.is_axle:
		var axle_len: int = maxi(1, length_in_voxels)
		return { "mesh": get_axle_mesh_for_length(cell_size, axle_len), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif props.is_wheel:
		var w_rad: float = PartData.get_wheel_radius(part_type)
		if _mesh_tire != null:
			var s_t: float = (w_rad * 2.0 / 0.049)
			return { "mesh": _mesh_tire, "scale": Vector3(s_t, s_t * 0.70, s_t), "rotation_degrees": Vector3.ZERO }
		else:
			var cyl := CylinderMesh.new()
			cyl.top_radius = w_rad * 0.96
			cyl.bottom_radius = w_rad * 0.96
			cyl.height = cell_size * 0.38
			return { "mesh": cyl, "scale": Vector3.ONE, "rotation_degrees": Vector3(0.0, 0.0, 90.0) }

	elif props.is_motor:
		return { "mesh": get_motor_body_mesh(cell_size), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_aero_surface(part_type):
		var bm := BoxMesh.new()
		var s: float = cell_size / 3.0
		match part_type:
			351: bm.size = Vector3(s * 0.95, s * 0.15, s * 1.95)
			352: bm.size = Vector3(s * 1.95, s * 0.15, s * 1.95)
			_:   bm.size = Vector3(s * 0.95, s * 0.15, s * 0.95)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_extractor(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.90, cell_size * 0.90, cell_size * 0.90)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_modular_engine_part(part_type):
		if part_type == 370:
			return { "mesh": get_motor_body_mesh(cell_size), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * cell_size * 0.78
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_brake(part_type):
		var dcyl := CylinderMesh.new()
		dcyl.top_radius = cell_size * 0.36
		dcyl.bottom_radius = cell_size * 0.36
		dcyl.height = cell_size * 0.12
		return { "mesh": dcyl, "scale": Vector3.ONE, "rotation_degrees": Vector3(90.0, 0.0, 0.0) }

	elif PartData.is_piston(part_type):
		var pcyl := CylinderMesh.new()
		pcyl.top_radius = cell_size * 0.18
		pcyl.bottom_radius = cell_size * 0.18
		pcyl.height = cell_size * 0.90
		return { "mesh": pcyl, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_fluid_tank(part_type) or PartData.is_data_bridge(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * cell_size * 0.84
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_conveyor(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.92, cell_size * 0.35, cell_size * 0.95)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_furnace(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.90, cell_size * 1.95, cell_size * 0.90)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO, "offset": Vector3(0.0, cell_size * 0.5, 0.0) }

	elif PartData.is_press(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.90, cell_size * 1.95, cell_size * 0.90)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO, "offset": Vector3(0.0, cell_size * 0.5, 0.0) }

	elif PartData.is_sell_zone(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.90, cell_size * 0.40, cell_size * 0.90)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	elif PartData.is_storage_hopper(part_type):
		var bm := BoxMesh.new()
		bm.size = Vector3(cell_size * 0.90, cell_size * 0.85, cell_size * 0.90)
		return { "mesh": bm, "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

	else:
		if (part_type == 2 or part_type == 10):
			return { "mesh": get_pin_mesh(cell_size), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }
		else:
			var len_v: int = maxi(3, length_in_voxels)
			if len_v == 3:
				return { "mesh": get_chassis_block_mesh(cell_size), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }
			else:
				return { "mesh": get_chassis_beam_mesh(cell_size, len_v), "scale": Vector3.ONE, "rotation_degrees": Vector3.ZERO }

static func get_axle_mesh(cell_size: float, length_in_voxels: int = 3) -> Mesh:
	return get_axle_mesh_for_length(cell_size, length_in_voxels)

## Retorna una malla de eje octagonal con longitud proporcional a length_in_voxels.
static func get_axle_mesh_for_length(cell_size: float, length_in_voxels: int) -> Mesh:
	var l_clamped: int = maxi(1, length_in_voxels)
	var cache_key: String = "%d_%d" % [int(round(cell_size * 1000.0)), l_clamped]
	if _axle_mesh_cache.has(cache_key):
		return _axle_mesh_cache[cache_key]

	var cyl := CylinderMesh.new()
	var r: float = (cell_size / 3.0) * 0.42
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = float(l_clamped) * (cell_size / 3.0) * 0.98
	cyl.radial_segments = 8 # Sección octagonal
	_axle_mesh_cache[cache_key] = cyl
	return cyl

## Retorna una malla de pasador de ensamble (Pin 1x2).
static func get_pin_mesh(cell_size: float) -> Mesh:
	if _pin_mesh_cache != null:
		return _pin_mesh_cache
	var cyl := CylinderMesh.new()
	cyl.top_radius = cell_size * 0.075
	cyl.bottom_radius = cell_size * 0.075
	cyl.height = cell_size * 0.85
	cyl.radial_segments = 12
	_pin_mesh_cache = cyl
	return _pin_mesh_cache

## Retorna (o genera) una malla ArrayMesh de bloque de chasis con túnel hueco central (1 micro-voxel).
static func get_chassis_block_mesh(cell_size: float) -> ArrayMesh:
	var cache_key: int = int(round(cell_size * 1000.0))
	if _block_mesh_cache.has(cache_key):
		return _block_mesh_cache[cache_key]

	var mesh := _build_hollow_box_mesh(
		Vector3.ONE * cell_size * 0.92,
		cell_size / 3.0
	)
	_block_mesh_cache[cache_key] = mesh
	return mesh

## Retorna (o genera) una malla ArrayMesh de carcasa de motor con orificio pasante central.
static func get_motor_body_mesh(cell_size: float) -> ArrayMesh:
	var cache_key: int = int(round(cell_size * 1000.0))
	if _motor_body_mesh_cache.has(cache_key):
		return _motor_body_mesh_cache[cache_key]

	var mesh := _build_hollow_box_mesh(
		Vector3.ONE * cell_size * 0.88,
		cell_size / 3.0
	)
	_motor_body_mesh_cache[cache_key] = mesh
	return mesh

## Helper para construir una caja 3D con un orificio túnel pasante prismático a lo largo del eje Z (coaxial con fwd).
static func _build_hollow_box_mesh(outer_size: Vector3, bore_size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var x_out: float = outer_size.x * 0.5
	var y_out: float = outer_size.y * 0.5
	var z_out: float = outer_size.z * 0.5

	var x_in: float = bore_size * 0.5
	var y_in: float = bore_size * 0.5

	# Vértices frontales (Z = +z_out)
	var o_f0 := Vector3(-x_out,  y_out,  z_out)
	var o_f1 := Vector3( x_out,  y_out,  z_out)
	var o_f2 := Vector3( x_out, -y_out,  z_out)
	var o_f3 := Vector3(-x_out, -y_out,  z_out)

	var i_f0 := Vector3(-x_in,  y_in,  z_out)
	var i_f1 := Vector3( x_in,  y_in,  z_out)
	var i_f2 := Vector3( x_in, -y_in,  z_out)
	var i_f3 := Vector3(-x_in, -y_in,  z_out)

	# Vértices traseros (Z = -z_out)
	var o_b0 := Vector3(-x_out,  y_out, -z_out)
	var o_b1 := Vector3( x_out,  y_out, -z_out)
	var o_b2 := Vector3( x_out, -y_out, -z_out)
	var o_b3 := Vector3(-x_out, -y_out, -z_out)

	var i_b0 := Vector3(-x_in,  y_in, -z_out)
	var i_b1 := Vector3( x_in,  y_in, -z_out)
	var i_b2 := Vector3( x_in, -y_in, -z_out)
	var i_b3 := Vector3(-x_in, -y_in, -z_out)

	# 1. Tapa frontal (+Z) -> normal hacia +Z
	_add_quad(st, i_f0, o_f0, o_f1, i_f1)
	_add_quad(st, i_f1, o_f1, o_f2, i_f2)
	_add_quad(st, i_f2, o_f2, o_f3, i_f3)
	_add_quad(st, i_f3, o_f3, o_f0, i_f0)

	# 2. Tapa trasera (-Z) -> normal hacia -Z
	_add_quad(st, i_b1, o_b1, o_b0, i_b0)
	_add_quad(st, i_b2, o_b2, o_b1, i_b1)
	_add_quad(st, i_b3, o_b3, o_b2, i_b2)
	_add_quad(st, i_b0, o_b0, o_b3, i_b3)

	# 3. Caras exteriores (apuntando hacia afuera)
	_add_quad(st, o_f0, o_b0, o_b1, o_f1) # Superior (+Y)
	_add_quad(st, o_f3, o_f2, o_b2, o_b3) # Inferior (-Y)
	_add_quad(st, o_f1, o_b1, o_b2, o_f2) # Derecha (+X)
	_add_quad(st, o_b0, o_f0, o_f3, o_b3) # Izquierda (-X)

	# 4. Paredes interiores del túnel (apuntando hacia adentro del hueco central)
	_add_quad(st, i_f0, i_f1, i_b1, i_b0) # Techo túnel (normal -Y)
	_add_quad(st, i_b3, i_b2, i_f2, i_f3) # Suelo túnel (normal +Y)
	_add_quad(st, i_b2, i_b1, i_f1, i_f2) # Pared derecha túnel (normal -X)
	_add_quad(st, i_f3, i_f0, i_b0, i_b3) # Pared izquierda túnel (normal +X)

	return st.commit()

## Retorna (o genera) una malla ArrayMesh cilíndrica hueca (tubo / buje mecánico).
static func get_tube_mesh(r_inner: float, r_outer: float, height: float, segments: int = 16) -> ArrayMesh:
	var key := "%d_%d_%d_%d" % [
		int(round(r_inner * 10000.0)),
		int(round(r_outer * 10000.0)),
		int(round(height * 10000.0)),
		segments
	]
	if _tube_mesh_cache.has(key):
		return _tube_mesh_cache[key]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_h: float = height * 0.5
	var step: float = TAU / float(segments)

	for i in segments:
		var a0: float = float(i) * step
		var a1: float = float(i + 1) * step

		var cos0 := cos(a0)
		var sin0 := sin(a0)
		var cos1 := cos(a1)
		var sin1 := sin(a1)

		var p_out0 := Vector3(cos0 * r_outer, half_h, sin0 * r_outer)
		var p_out1 := Vector3(cos1 * r_outer, half_h, sin1 * r_outer)
		var p_in0  := Vector3(cos0 * r_inner, half_h, sin0 * r_inner)
		var p_in1  := Vector3(cos1 * r_inner, half_h, sin1 * r_inner)

		var q_out0 := Vector3(cos0 * r_outer, -half_h, sin0 * r_outer)
		var q_out1 := Vector3(cos1 * r_outer, -half_h, sin1 * r_outer)
		var q_in0  := Vector3(cos0 * r_inner, -half_h, sin0 * r_inner)
		var q_in1  := Vector3(cos1 * r_inner, -half_h, sin1 * r_inner)

		# Tapa superior (+Y)
		_add_quad(st, p_in0, p_out0, p_out1, p_in1)

		# Tapa inferior (-Y)
		_add_quad(st, q_out0, q_in0, q_in1, q_out1)

		# Pared exterior (normal hacia afuera radial suave)
		var n0 := Vector3(cos0, 0.0, sin0)
		var n1 := Vector3(cos1, 0.0, sin1)
		st.set_normal(n0); st.add_vertex(p_out0)
		st.set_normal(n1); st.add_vertex(p_out1)
		st.set_normal(n0); st.add_vertex(q_out0)
		st.set_normal(n0); st.add_vertex(q_out0)
		st.set_normal(n1); st.add_vertex(p_out1)
		st.set_normal(n1); st.add_vertex(q_out1)

		# Pared interior del túnel (normal hacia el centro Y radial suave)
		st.set_normal(-n0); st.add_vertex(q_in0)
		st.set_normal(-n1); st.add_vertex(q_in1)
		st.set_normal(-n0); st.add_vertex(p_in0)
		st.set_normal(-n0); st.add_vertex(p_in0)
		st.set_normal(-n1); st.add_vertex(q_in1)
		st.set_normal(-n1); st.add_vertex(p_in1)

	var mesh := st.commit()
	_tube_mesh_cache[key] = mesh
	return mesh

## Retorna (o genera) una malla ArrayMesh de rueda dentada sólida con dientes involutos
## y orificio central pasante de 1 micro-voxel compatible entre todos los radios (1, 2, 3, 4, 5).
static func get_gear_mesh(radius: int, cell_size: float) -> ArrayMesh:
	var r_clamped := clampi(radius, 1, 6)
	var cache_key := "%d_%d" % [r_clamped, int(round(cell_size * 1000.0))]
	if _gear_mesh_cache.has(cache_key):
		return _gear_mesh_cache[cache_key]

	var teeth := r_clamped * 8
	var r_inner := float(r_clamped) * cell_size * 0.38
	var r_outer := float(r_clamped) * cell_size * 0.48
	var half_h := cell_size * 0.08
	var r_bore: float = (cell_size / 3.0) * 0.48

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := TAU / float(teeth)
	for i in teeth:
		var a0 := float(i) * step
		var a1 := a0 + step * 0.30
		var a2 := a0 + step * 0.70
		var a3 := a0 + step

		var p0 := Vector3(cos(a0) * r_inner, half_h, sin(a0) * r_inner)
		var p1 := Vector3(cos(a1) * r_outer, half_h, sin(a1) * r_outer)
		var p2 := Vector3(cos(a2) * r_outer, half_h, sin(a2) * r_outer)
		var p3 := Vector3(cos(a3) * r_inner, half_h, sin(a3) * r_inner)

		var q0 := Vector3(p0.x, -half_h, p0.z)
		var q1 := Vector3(p1.x, -half_h, p1.z)
		var q2 := Vector3(p2.x, -half_h, p2.z)
		var q3 := Vector3(p3.x, -half_h, p3.z)

		var b_top0 := Vector3(cos(a0) * r_bore, half_h, sin(a0) * r_bore)
		var b_top1 := Vector3(cos(a1) * r_bore, half_h, sin(a1) * r_bore)
		var b_top2 := Vector3(cos(a2) * r_bore, half_h, sin(a2) * r_bore)
		var b_top3 := Vector3(cos(a3) * r_bore, half_h, sin(a3) * r_bore)

		var b_bot0 := Vector3(b_top0.x, -half_h, b_top0.z)
		var b_bot1 := Vector3(b_top1.x, -half_h, b_top1.z)
		var b_bot2 := Vector3(b_top2.x, -half_h, b_top2.z)
		var b_bot3 := Vector3(b_top3.x, -half_h, b_top3.z)

		# Caras Superior (+Y)
		_add_quad(st, b_top0, p0, p1, b_top1)
		_add_quad(st, b_top1, p1, p2, b_top2)
		_add_quad(st, b_top2, p2, p3, b_top3)

		# Caras Inferior (-Y)
		_add_quad(st, b_bot1, q1, q0, b_bot0)
		_add_quad(st, b_bot2, q2, q1, b_bot1)
		_add_quad(st, b_bot3, q3, q2, b_bot2)

		# Paredes Laterales de los Dientes
		_add_quad(st, p0, p1, q1, q0)
		_add_quad(st, p1, p2, q2, q1)
		_add_quad(st, p2, p3, q3, q2)
		_add_quad(st, p3, p0, q0, q3)

		# Pared interior del orificio central (apuntando hacia adentro)
		_add_quad(st, b_bot1, b_bot0, b_top0, b_top1)
		_add_quad(st, b_bot2, b_bot1, b_top1, b_top2)
		_add_quad(st, b_bot3, b_bot2, b_top2, b_top3)

	var mesh := st.commit()
	_gear_mesh_cache[cache_key] = mesh
	return mesh

static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(b)
	st.set_normal(n); st.add_vertex(c)

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(b)
	st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(c)
	st.set_normal(n); st.add_vertex(d)

## Aplica la rotación base para alinear el eje Y del cilindro con PartDirection.
static func _apply_direction_orientation(node: Node3D, direction: int) -> void:
	match direction:
		0: # NORTH (+Z)
			node.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
		2: # SOUTH (-Z)
			node.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
		1: # EAST (+X)
			node.rotation = Vector3(0.0, 0.0, deg_to_rad(-90.0))
		3: # WEST (-X)
			node.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		4: # UP (+Y)
			node.rotation = Vector3.ZERO
		5: # DOWN (-Y)
			node.rotation = Vector3(deg_to_rad(180.0), 0.0, 0.0)

## Aplica la orientación completa (direction y rotation) mediante la base ortonormal 3D de micro-voxeles.
static func _apply_part_basis(node: Node3D, direction: int, rotation: int) -> void:
	var basis_vecs: Array[Vector3i] = PartConfig.get_orientation_basis(direction, rotation)
	node.basis = Basis(Vector3(basis_vecs[0]), Vector3(basis_vecs[1]), Vector3(basis_vecs[2]))
