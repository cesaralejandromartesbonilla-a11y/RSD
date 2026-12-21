## spawner_factory_builder.gd
## Colisionadores y controladores de bloques de factoría compartidos entre
## la isla principal y las islas secundarias.

class_name SpawnerFactoryBuilder
extends RefCounted

const PartData = preload("res://core/part_data.gd")
const PartConfig = preload("res://core/part_config.gd")
const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const BlockExtractorController = preload("res://factory/machines/block_extractor_controller.gd")
const BlockConveyorController = preload("res://factory/logistics/block_conveyor_controller.gd")
const BlockFurnaceController = preload("res://factory/machines/block_furnace_controller.gd")
const BlockPressController = preload("res://factory/machines/block_press_controller.gd")
const BlockSellZoneController = preload("res://factory/machines/block_sell_zone_controller.gd")
const BlockStorageHopperController = preload("res://factory/machines/block_storage_hopper_controller.gd")

## Crea colisionadores segmentados para máquinas con túnel pasante (Horno y Prensa).
static func add_tunnel_machine_colliders(parent: Node3D, lp: Vector3, p_cell_size: float, direction: int, rotation: int) -> void:
	var top_col := CollisionShape3D.new()
	var top_box := BoxShape3D.new()
	top_box.size = Vector3(p_cell_size * 0.90, p_cell_size * 1.15, p_cell_size * 0.90)
	top_col.shape = top_box
	PartMeshFactory._apply_part_basis(top_col, direction, rotation)
	top_col.position = lp + top_col.basis * Vector3(0.0, p_cell_size * 0.90, 0.0)
	parent.add_child(top_col)

	var bot_col := CollisionShape3D.new()
	var bot_box := BoxShape3D.new()
	bot_box.size = Vector3(p_cell_size * 0.90, p_cell_size * 0.22, p_cell_size * 0.90)
	bot_col.shape = bot_box
	PartMeshFactory._apply_part_basis(bot_col, direction, rotation)
	bot_col.position = lp + bot_col.basis * Vector3(0.0, -p_cell_size * 0.25, 0.0)
	parent.add_child(bot_col)

	for x_dir in [-1.0, 1.0]:
		var wall_col := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(p_cell_size * 0.12, p_cell_size * 0.55, p_cell_size * 0.90)
		wall_col.shape = wall_box
		PartMeshFactory._apply_part_basis(wall_col, direction, rotation)
		wall_col.position = lp + wall_col.basis * Vector3(x_dir * p_cell_size * 0.39, p_cell_size * 0.14, 0.0)
		parent.add_child(wall_col)

## Adjunta el controlador de factoría correspondiente a la pieza si aplica.
static func attach_factory_controller(parent: Node3D, c: PartConfig, lp: Vector3, visual: Node3D, cell_size: float) -> void:
	var suffix := "%d_%d_%d" % [c.position.x, c.position.y, c.position.z]
	if PartData.is_extractor(c.part_type):
		var ctrl := BlockExtractorController.new()
		ctrl.name = "ExtractorCtrl_" + suffix
		ctrl.position = lp
		PartMeshFactory._apply_part_basis(ctrl, c.direction, c.rotation)
		ctrl.visual_node = visual
		parent.add_child(ctrl)
	elif PartData.is_conveyor(c.part_type):
		var ctrl := BlockConveyorController.new()
		ctrl.name = "ConveyorCtrl_" + suffix
		ctrl.position = lp
		PartMeshFactory._apply_part_basis(ctrl, c.direction, c.rotation)
		ctrl.visual_node = visual
		var a_col := CollisionShape3D.new()
		var a_box := BoxShape3D.new()
		a_box.size = Vector3(cell_size * 0.85, cell_size * 0.35, cell_size * 0.95)
		a_col.shape = a_box
		a_col.position = Vector3(0.0, cell_size * 0.18, 0.0)
		ctrl.add_child(a_col)
		parent.add_child(ctrl)
	elif PartData.is_furnace(c.part_type):
		var ctrl := BlockFurnaceController.new()
		ctrl.name = "FurnaceCtrl_" + suffix
		ctrl.position = lp
		PartMeshFactory._apply_part_basis(ctrl, c.direction, c.rotation)
		ctrl.setup(visual, cell_size)
		parent.add_child(ctrl)
	elif PartData.is_press(c.part_type):
		var ctrl := BlockPressController.new()
		ctrl.name = "PressCtrl_" + suffix
		ctrl.position = lp
		PartMeshFactory._apply_part_basis(ctrl, c.direction, c.rotation)
		ctrl.setup(visual, cell_size)
		parent.add_child(ctrl)
	elif PartData.is_sell_zone(c.part_type):
		var ctrl := BlockSellZoneController.new()
		ctrl.name = "SellZoneCtrl_" + suffix
		ctrl.position = lp
		PartMeshFactory._apply_part_basis(ctrl, c.direction, c.rotation)
		ctrl.setup(visual, cell_size)
		parent.add_child(ctrl)
	elif PartData.is_storage_hopper(c.part_type):
		var ctrl := BlockStorageHopperController.new()
		ctrl.name = "HopperCtrl_" + suffix
		ctrl.position = lp
		PartMeshFactory._apply_part_basis(ctrl, c.direction, c.rotation)
		ctrl.setup(visual, cell_size)
		parent.add_child(ctrl)
