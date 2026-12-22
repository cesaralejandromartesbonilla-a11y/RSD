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
const FactoryMachineMeshes = preload("res://core/meshes/factory_machine_meshes.gd")
const FactoryLogisticsMeshes = preload("res://core/meshes/factory_logistics_meshes.gd")
const ProceduralPartMeshes = preload("res://core/meshes/procedural_part_meshes.gd")
const ForceBlocksMeshes = preload("res://core/meshes/force_blocks_meshes.gd")

static var _beam_mesh_cache: Dictionary = {} # cache_key -> ArrayMesh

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

	elif ForceBlocksMeshes.owns(config.part_type):
		# Bloques de fuerza (Wave 0, 380..399): identidad visual propia
		var fb := ForceBlocksMeshes.create_visual(config.part_type, cell_size)
		if fb != null:
			root.add_child(fb)
			_apply_part_basis(root, config.direction, config.rotation)
			return root

		# Fallback explícito: nunca caer al bloque de chasis por accidente
		var block_fallback := create_chassis_block_visual(cell_size, 0, config.length_in_voxels, 0)
		root.add_child(block_fallback)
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
	return FactoryMachineMeshes.create_extractor_drill_visual(cell_size, _mat_steel, _mat_dark_metal, _mat_hole)

static func create_conveyor_belt_visual(cell_size: float) -> Node3D:
	_init_resources()
	return FactoryLogisticsMeshes.create_conveyor_belt_visual(cell_size, _mat_steel, _mat_dark_metal, _mat_structure)

static func create_furnace_visual(cell_size: float) -> Node3D:
	_init_resources()
	return FactoryMachineMeshes.create_furnace_visual(cell_size, _mat_steel, _mat_dark_metal, _mat_hole)

static func create_press_visual(cell_size: float) -> Node3D:
	_init_resources()
	return FactoryMachineMeshes.create_press_visual(cell_size, _mat_steel, _mat_dark_metal, _mat_hole)

static func create_sell_zone_visual(cell_size: float) -> Node3D:
	_init_resources()
	return FactoryLogisticsMeshes.create_sell_zone_visual(cell_size, _mat_dark_metal)

static func create_storage_hopper_visual(cell_size: float) -> Node3D:
	_init_resources()
	return FactoryLogisticsMeshes.create_storage_hopper_visual(cell_size, _mat_steel, _mat_dark_metal)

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
	return ProceduralPartMeshes.get_axle_mesh_for_length(cell_size, length_in_voxels)

static func get_axle_mesh_for_length(cell_size: float, length_in_voxels: int) -> Mesh:
	return ProceduralPartMeshes.get_axle_mesh_for_length(cell_size, length_in_voxels)

static func get_pin_mesh(cell_size: float) -> Mesh:
	return ProceduralPartMeshes.get_pin_mesh(cell_size)

static func get_chassis_block_mesh(cell_size: float) -> ArrayMesh:
	return ProceduralPartMeshes.get_chassis_block_mesh(cell_size)

static func get_motor_body_mesh(cell_size: float) -> ArrayMesh:
	return ProceduralPartMeshes.get_motor_body_mesh(cell_size)

static func _build_hollow_box_mesh(outer_size: Vector3, bore_size: float) -> ArrayMesh:
	return ProceduralPartMeshes.build_hollow_box_mesh(outer_size, bore_size)

static func get_tube_mesh(r_inner: float, r_outer: float, height: float, segments: int = 16) -> ArrayMesh:
	return ProceduralPartMeshes.get_tube_mesh(r_inner, r_outer, height, segments)

static func get_gear_mesh(radius: int, cell_size: float) -> ArrayMesh:
	return ProceduralPartMeshes.get_gear_mesh(radius, cell_size)

static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	ProceduralPartMeshes.add_tri(st, a, b, c)

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	ProceduralPartMeshes.add_quad(st, a, b, c, d)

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
