## build_mode.gd
## Modo construcción: ghost, placement, deletion y cámara orbital.
## Sin UI propia — delega toda la UI al CatalogScreen + HudBuild.
##
## Colores de bloques por categoría (sin texturas, 100% procedural):
##   BEAMS=azul, CONNECTORS=verde, MECHANICS=amarillo, ENGINES=naranja, SPECIALS=morado
##
## ROTACIÓN CON R+MOUSE:
##   Mantener R → entra en modo rotación (cursor capturado)
##   Mover mouse X → gira en plano horizontal (N→E→S→W cada 40px)
##   Mover mouse Y → cambia a eje vertical (UP/DOWN cada 60px)
##   Soltar R → confirma y sale del modo rotación

class_name BuildMode
extends Node3D

const PartMeshFactory = preload("res://core/part_mesh_factory.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")
const PartData = preload("res://core/part_data.gd")
const GearsAnalyzer = preload("res://core/gears_analyzer.gd")
const VehicleGraphScript = preload("res://core/vehicle_graph.gd")
const InputSystem = preload("res://core/input_system.gd")
const AerodynamicsValidator = preload("res://core/validators/aerodynamics_validator.gd")
const AeroVisualizerScript = preload("res://building/aero_visualizer.gd")
const MirrorSystemScript = preload("res://building/mirror_system.gd")
const RadialOrientationMenuScript = preload("res://ui/radial_orientation_menu.gd")

var VehicleGraph: Node = null
var _aero_validator: AerodynamicsValidator = null
var _aero_visualizer: AeroVisualizer = null

## Atajos de Hotbar en teclas 1..0:
## 1: Bloque | 2: Motor | 3: Gear 8 | 4: Gear 24 | 5: Gear 40 | 6: Eje | 7: Rueda Calle | 8: Plancha Aero 1x2 | 9: Extractor | 0: Cinta
const HOTBAR_PARTS: Array[int] = [9, 23, 21, 22, 83, 15, 26, 351, 360, 361]

# ─── Configuración ─────────────────────────────────────────────────────────────
@export var cell_size: float = PartData.CELL_SIZE
@export var micro_cell_size: float = PartData.MICRO_CELL_SIZE

# Compatibilidad con código previo que consulte grid_cell_size
var grid_cell_size: float:
	get: return cell_size

# ─── Pieza seleccionada ────────────────────────────────────────────────────────
var selected_part_type: int = -1   # -1 = ninguna
var selected_direction: int = 0    # PartDirection (0..5)
var selected_rotation:  int = 0    # PartRotation  (0..3)
var selected_axle_length: int = 3  # Longitud activa para ejes (en micro-voxeles)

# ─── Modo Espejo (Simetría Bilateral X = 0) y Hotbar Dual ────────────────────
var mirror_mode_active: bool = false
var hotbar_mode: int = 0  # 0: Piezas, 1: Herramientas
var _mirror_ghost: Node3D = null
var _mirror_ghost_mesh: MeshInstance3D = null
var _mirror_plane_visual: MeshInstance3D = null

# ─── Modos de Edición (Construcción vs Herramientas: Extensor / Cincel / Cableado) ──
enum EditSubMode {
	BUILD = 0,     ## Colocación estándar de piezas y borrado
	EXTENDER = 1,  ## Herramienta Extensor: alarga ejes/vigas o escala ruedas/engranajes/motores
	CHISEL = 2,    ## Herramienta Cincel: recorta/secciona ejes/vigas o reduce ruedas/engranajes/motores
	WIRING = 3,      ## Herramienta Cableado: conecta/asigna bloques con el Módulo Central (Cabina)
	CHAIN_TRACK = 4, ## Herramienta Cadena/Oruga: enlaza engranajes (cadena) o ruedas (oruga)
	CONFIGURE = 5,   ## Herramienta Configurar Bloque: abre panel de ajustes del bloque
}
const ChainToolScript = preload("res://building/chain_tool.gd")
const HoseToolScript = preload("res://building/hose_tool.gd")
const PartConfigPanelScript = preload("res://ui/part_config_panel.gd")
var _chain_tool = ChainToolScript.new()
var _hose_tool = HoseToolScript.new()
var _config_panel: CanvasLayer = null
var _link_preview_root: Node3D = null
var current_submode: EditSubMode = EditSubMode.BUILD

# ─── Pila de Historial (Deshacer Alt+Z / Rehacer Alt+Y) ──────────────────────
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
const MAX_UNDO_DEPTH: int = 50

# ─── Ghost de Herramientas (Extensor / Cincel) ──────────────────────────────
var _tool_ghost: Node3D = null
var _hovered_config: PartConfig = null
var _preview_config: PartConfig = null
var _mat_extender: StandardMaterial3D = null
var _mat_chisel: StandardMaterial3D = null

# ─── Visualización 3D de Cables (Herramienta Cableado) ───────────────────────
var _wiring_root: Node3D = null
var _wiring_preview_mesh: MeshInstance3D = null
var _mat_wire_steer: StandardMaterial3D = null
var _mat_wire_steer_inv: StandardMaterial3D = null
var _mat_wire_throttle: StandardMaterial3D = null
var _mat_wire_preview: StandardMaterial3D = null

# ─── Ghost de previsualización ────────────────────────────────────────────────
var _ghost:          Node3D         = null
var _ghost_mesh:     MeshInstance3D = null
var _ghost_grid_pos: Vector3i       = Vector3i.ZERO
var _frozen_ghost_grid_pos: Vector3i = Vector3i.ZERO
var _ghost_direction: int           = 0    # Dirección efectiva contextual (auto-alineada a ejes)
var _ghost_valid:    bool           = false
var _mat_ok:         StandardMaterial3D   # verde semitransparente (posición libre)
var _mat_bad:        StandardMaterial3D   # rojo semitransparente  (posición ocupada)
var _mat_rot:        StandardMaterial3D   # cian semitransparente  (modo rotación activo)

# ─── Sistema de rotación con R+mouse ──────────────────────────────────────────
var _r_held:          bool   = false   # R está presionada ahora
var _rot_accum_x:     float  = 0.0    # píxeles acumulados en X
var _rot_accum_y:     float  = 0.0    # píxeles acumulados en Y
const ROT_PIX_H:      float  = 40.0   # píxeles para cambiar dirección horizontal
const ROT_PIX_V:      float  = 55.0   # píxeles para cambiar al eje vertical
# Mapa de índices horizontales en orden de giro: N→E→S→W
const HORIZ_DIRS: Array[int] = [0, 1, 2, 3]   # NORTH, EAST, SOUTH, WEST
var _horiz_idx:   int = 0                       # índice actual en HORIZ_DIRS
# Estado vertical: -1=DOWN, 0=horizontal, 1=UP
var _vert_state:  int = 0

# ─── Piezas colocadas (hash de PartConfig → nodo raíz) ─────────────────────────
var _placed: Dictionary = {}

# ─── Cámara orbital ───────────────────────────────────────────────────────────
var _camera:         Camera3D = null
var _orbit_pivot:    Vector3  = Vector3.ZERO   # punto de foco
var _orbit_yaw:      float    = 45.0           # grados horizontales
var _orbit_pitch:    float    = 35.0           # grados verticales (35 = isométrico)
var _orbit_distance: float    = 12.0
var _orbit_dragging: bool     = false
var _orbit_last_mouse: Vector2 = Vector2.ZERO
const ORBIT_SPEED:   float = 0.4    # grados por pixel
const ZOOM_SPEED:    float = 1.2    # factor por scroll
const ZOOM_MIN:      float = 3.0
const ZOOM_MAX:      float = 40.0

# ─── Señales hacia el HUD ─────────────────────────────────────────────────────
signal direction_changed(dir: int)
signal rotation_mode_changed(active: bool)
signal part_placed()
signal part_deleted()
signal powertrain_updated(summary: String, ratio: float)
signal hotbar_slot_selected(slot_idx: int, part_type: int)
signal submode_changed(mode: int, mode_name: String)
signal history_action(desc: String)
signal mirror_mode_changed(active: bool)
signal hotbar_mode_changed(mode: int)
signal open_catalog_requested()
signal checks_dialog_requested()
signal shortcuts_dialog_requested()

var _radial_menu: Node = null
var _r_press_time: float = 0.0

# ─── Colores por categoría ─────────────────────────────────────────────────────
const CAT_COLORS: Dictionary = {
	0: Color(0.30, 0.55, 0.90),   # BEAMS
	1: Color(0.40, 0.80, 0.45),   # CONNECTORS
	2: Color(0.90, 0.75, 0.15),   # MECHANICS
	3: Color(0.95, 0.42, 0.12),   # ENGINES
	4: Color(0.75, 0.30, 0.80),   # SPECIALS
	255: Color(0.60, 0.60, 0.65), # fallback
}

# ─── Init ──────────────────────────────────────────────────────────────────────
func _init() -> void:
	_init_vehicle_graph()

func _init_vehicle_graph() -> void:
	if VehicleGraph != null:
		return
	if Engine.has_singleton("VehicleGraph"):
		VehicleGraph = Engine.get_singleton("VehicleGraph")
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.has_node("VehicleGraph"):
		VehicleGraph = tree.root.get_node("VehicleGraph")
		return
	# Fallback a instancia local si corre de forma aislada en tests unitarios
	VehicleGraph = VehicleGraphScript.new()

func _ready() -> void:
	_init_vehicle_graph()
	if get_viewport() != null:
		_camera = get_viewport().get_camera_3d()
	_build_ghost_mats()
	_create_ghost()
	_setup_radial_menu()
	_setup_wiring_nodes()
	_aero_validator = AerodynamicsValidator.new()
	_aero_visualizer = AeroVisualizerScript.new()
	_aero_visualizer.name = "AeroVisualizer"
	_aero_visualizer.visible = false
	add_child(_aero_visualizer)
	_apply_camera()
	if VehicleGraph != null:
		VehicleGraph.part_added.connect(_on_part_added)
		VehicleGraph.part_removed.connect(_on_part_removed)
		push_undo_state()

func _setup_radial_menu() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "RadialMenuCanvas"
	canvas.layer = 15
	add_child(canvas)
	_radial_menu = RadialOrientationMenuScript.new()
	_radial_menu.name = "RadialOrientationMenu"
	_radial_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(_radial_menu)
	_radial_menu.referential_rotated.connect(func(_action: int, new_dir: int, new_rot: int):
		selected_direction = new_dir
		selected_rotation = new_rot
		direction_changed.emit(selected_direction)
		_update_ghost()
	)
	_radial_menu.preview_changed.connect(func(prev_dir: int, prev_rot: int):
		_ghost_direction = prev_dir
		selected_rotation = prev_rot
		if is_instance_valid(_ghost):
			if PartData.is_aero_surface(selected_part_type) or PartData.is_structure(selected_part_type) or PartData.is_motor(selected_part_type):
				PartMeshFactory._apply_part_basis(_ghost, prev_dir, prev_rot)
			else:
				PartMeshFactory._apply_direction_orientation(_ghost, prev_dir)

		if mirror_mode_active and is_instance_valid(_mirror_ghost):
			var temp_cfg := PartConfig.make(selected_part_type, _ghost_grid_pos, prev_dir, prev_rot, selected_axle_length)
			if not MirrorSystemScript.is_centerline_piece(temp_cfg):
				var m_cfg := MirrorSystemScript.get_mirrored_config(temp_cfg)
				if m_cfg != null:
					if PartData.is_aero_surface(selected_part_type) or PartData.is_structure(selected_part_type) or PartData.is_motor(selected_part_type):
						PartMeshFactory._apply_part_basis(_mirror_ghost, m_cfg.direction, m_cfg.rotation)
					else:
						PartMeshFactory._apply_direction_orientation(_mirror_ghost, m_cfg.direction)
	)
	_radial_menu.orientation_selected.connect(func(dir: int):
		selected_direction = dir
		direction_changed.emit(selected_direction)
		_update_ghost()
	)
	_radial_menu.roll_toggled.connect(func():
		selected_rotation = (selected_rotation + 1) % 4
		_update_ghost()
	)
	_radial_menu.reset_orientation_requested.connect(func():
		selected_direction = 0
		selected_rotation = 0
		direction_changed.emit(selected_direction)
		_update_ghost()
	)

func _setup_wiring_nodes() -> void:
	_wiring_root = Node3D.new()
	_wiring_root.name = "WiringVisuals"
	add_child(_wiring_root)

	_wiring_preview_mesh = MeshInstance3D.new()
	_wiring_preview_mesh.name = "WiringPreview"
	_wiring_preview_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wiring_preview_mesh)
	_wiring_preview_mesh.visible = false

func _build_ghost_mats() -> void:
	_mat_ok = StandardMaterial3D.new()
	_mat_ok.albedo_color  = Color(0.3, 1.0, 0.4, 0.40)
	_mat_ok.transparency  = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ok.shading_mode  = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ok.cull_mode     = BaseMaterial3D.CULL_DISABLED

	_mat_bad = StandardMaterial3D.new()
	_mat_bad.albedo_color = Color(1.0, 0.2, 0.2, 0.40)
	_mat_bad.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_bad.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_bad.cull_mode    = BaseMaterial3D.CULL_DISABLED

	# Modo rotación → cian brillante
	_mat_rot = StandardMaterial3D.new()
	_mat_rot.albedo_color = Color(0.2, 0.9, 1.0, 0.55)
	_mat_rot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_rot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_rot.cull_mode    = BaseMaterial3D.CULL_DISABLED
	_mat_rot.emission_enabled = true
	_mat_rot.emission         = Color(0.0, 0.4, 0.6)

	# Modo Extensor -> Verde esmeralda brillante translúcido
	_mat_extender = StandardMaterial3D.new()
	_mat_extender.albedo_color = Color(0.2, 1.0, 0.5, 0.55)
	_mat_extender.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_extender.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_extender.cull_mode    = BaseMaterial3D.CULL_DISABLED
	_mat_extender.emission_enabled = true
	_mat_extender.emission     = Color(0.1, 0.5, 0.2)

	# Modo Cincel -> Naranja ámbar translúcido
	_mat_chisel = StandardMaterial3D.new()
	_mat_chisel.albedo_color = Color(1.0, 0.6, 0.1, 0.55)
	_mat_chisel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_chisel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_chisel.cull_mode    = BaseMaterial3D.CULL_DISABLED
	_mat_chisel.emission_enabled = true
	_mat_chisel.emission     = Color(0.6, 0.3, 0.0)

	# Modo Cableado -> Cables en 3D
	_mat_wire_steer = StandardMaterial3D.new()
	_mat_wire_steer.albedo_color = Color(0.2, 1.0, 0.4)
	_mat_wire_steer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_wire_steer.render_priority = 10

	_mat_wire_steer_inv = StandardMaterial3D.new()
	_mat_wire_steer_inv.albedo_color = Color(1.0, 0.6, 0.1)
	_mat_wire_steer_inv.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_wire_steer_inv.render_priority = 10

	_mat_wire_throttle = StandardMaterial3D.new()
	_mat_wire_throttle.albedo_color = Color(0.2, 0.8, 1.0)
	_mat_wire_throttle.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_wire_throttle.render_priority = 10

	_mat_wire_preview = StandardMaterial3D.new()
	_mat_wire_preview.albedo_color = Color(1.0, 0.9, 0.2, 0.8)
	_mat_wire_preview.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_wire_preview.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_wire_preview.render_priority = 11

func _create_ghost() -> void:
	_ghost = Node3D.new()
	_ghost.name = "Ghost"
	_ghost_mesh = MeshInstance3D.new()
	_ghost_mesh.name = "GhostMesh"
	var bm  := BoxMesh.new()
	bm.size  = Vector3.ONE * cell_size * 0.97
	_ghost_mesh.mesh              = bm
	_ghost_mesh.material_override = _mat_ok
	_ghost_mesh.cast_shadow        = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(_ghost_mesh)
	add_child(_ghost)
	_ghost.visible = false

	# Ghost secundario simétrico (Modo Espejo)
	_mirror_ghost = Node3D.new()
	_mirror_ghost.name = "MirrorGhost"
	_mirror_ghost_mesh = MeshInstance3D.new()
	_mirror_ghost_mesh.name = "MirrorGhostMesh"
	var m_bm := BoxMesh.new()
	m_bm.size = Vector3.ONE * cell_size * 0.97
	_mirror_ghost_mesh.mesh = m_bm
	_mirror_ghost_mesh.material_override = _mat_ok
	_mirror_ghost_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mirror_ghost.add_child(_mirror_ghost_mesh)
	add_child(_mirror_ghost)
	_mirror_ghost.visible = false

	# Plano guía de simetría X = 0 (translúcido)
	_mirror_plane_visual = MeshInstance3D.new()
	_mirror_plane_visual.name = "MirrorPlaneVisual"
	var plane_mesh := QuadMesh.new()
	plane_mesh.size = Vector2(24.0, 12.0)
	plane_mesh.orientation = PlaneMesh.FACE_X
	var plane_mat := StandardMaterial3D.new()
	plane_mat.albedo_color = Color(0.2, 0.7, 1.0, 0.12)
	plane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plane_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mirror_plane_visual.mesh = plane_mesh
	_mirror_plane_visual.material_override = plane_mat
	_mirror_plane_visual.position = Vector3(0.0, 5.0, 0.0)
	_mirror_plane_visual.visible = false
	add_child(_mirror_plane_visual)

# ─── Ciclos de Modificación para Herramientas (Extensor y Cincel) ─────────────
const GEAR_CYCLE: Array[int] = [21, 306, 22, 307, 83]          # 8T -> 16T -> 24T -> 32T -> 40T
const WHEEL_STREET_CYCLE: Array[int] = [26, 31, 32, 33]        # Street S -> M -> L -> XL
const WHEEL_DIRT_CYCLE: Array[int] = [134, 49, 135]            # Off-Road S -> M -> L
const WHEEL_RACING_CYCLE: Array[int] = [313, 314, 315, 316]    # Racing S -> M -> L -> XL
const MOTOR_COMBUSTION_CYCLE: Array[int] = [58, 59, 78, 112]   # Combustión 1 -> 2 -> 3 -> 4
const MOTOR_ELECTRIC_CYCLE: Array[int] = [23, 29, 30, 60]      # Eléctrico 1 -> 2 -> 3 -> 4

# ─── Input ─────────────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:

	# ── Deshacer (Alt+Z) y Rehacer (Alt+Y) ────────────────────────────────────
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.alt_pressed or Input.is_key_pressed(KEY_ALT):
			if ke.keycode == KEY_Z:
				undo()
				return
			elif ke.keycode == KEY_Y:
				redo()
				return

		# ── Cambio de herramientas / submodos ──────────────────────────────────
		if ke.keycode == KEY_T:
			cycle_submode()
			return
		elif ke.keycode == KEY_B:
			set_submode(EditSubMode.BUILD)
			return
		elif ke.keycode == KEY_E:
			set_submode(EditSubMode.EXTENDER)
			return
		elif ke.keycode == KEY_C:
			set_submode(EditSubMode.CHISEL)
			return
		elif ke.keycode == KEY_K:
			set_submode(EditSubMode.WIRING)
			return
		elif ke.keycode == KEY_V:
			toggle_wind_tunnel()
			return
		elif ke.keycode == KEY_M:
			toggle_mirror_mode()
			return
		elif ke.keycode == KEY_G:
			toggle_hotbar_mode()
			return
		elif ke.keycode == KEY_F:
			focus_camera_on_vehicle()
			return
		elif ke.keycode == KEY_X:
			checks_dialog_requested.emit()
			return
		elif ke.keycode == KEY_F1:
			shortcuts_dialog_requested.emit()
			return

	# ── Tecla R y atajos de Hotbar 1..8 ───────────────────────────────────────
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.keycode == KEY_R and not ke.echo:
			if ke.pressed and not _r_held:
				_enter_rotation_mode()
			elif not ke.pressed and _r_held:
				_exit_rotation_mode()
			return

		if ke.pressed and not ke.echo and not _r_held and not ke.alt_pressed and not ke.ctrl_pressed:
			var slot_idx: int = -1
			if ke.keycode >= KEY_1 and ke.keycode <= KEY_9:
				slot_idx = ke.keycode - KEY_1
			elif ke.keycode == KEY_0:
				slot_idx = 9

			if slot_idx >= 0:
				if hotbar_mode == 1:
					# Modo Herramientas
					_trigger_tool_hotbar_slot(slot_idx)
					return
				else:
					# Modo Piezas
					if slot_idx < HOTBAR_PARTS.size():
						var pt: int = HOTBAR_PARTS[slot_idx]
						select_part_type(pt)
						hotbar_slot_selected.emit(slot_idx, pt)
						return

			# Tecla Q: Rodar/rotar pieza 90° sobre su propio eje (roll)
			if ke.keycode == KEY_Q:
				selected_rotation = (selected_rotation + 1) % 4
				_update_ghost()
				return

			# Tecla X sin Alt/Ctrl abre Chequeos (redundante con bloque superior pero explícito)
			if ke.keycode == KEY_X:
				checks_dialog_requested.emit()
				return
			elif ke.keycode == KEY_F1:
				shortcuts_dialog_requested.emit()
				return

			# Ajuste interactivo de longitud de ejes con [ / ] o Shift+Wheel
			if PartData.is_axle(selected_part_type):
				if ke.keycode == KEY_BRACKETLEFT:
					set_axle_length(selected_axle_length - 1)
					return
				elif ke.keycode == KEY_BRACKETRIGHT:
					set_axle_length(selected_axle_length + 1)
					return

	# ── En modo rotación: consumir eventos mientras R está presionada (el menú radial gestiona hover) ──
	if _r_held:
		return

	# ── Cámara orbital y Clics de Construcción / Herramientas ──────────────────
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbit_dragging = mb.pressed
			_orbit_last_mouse = mb.position
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if mb.shift_pressed and PartData.is_axle(selected_part_type):
				set_axle_length(selected_axle_length + 1)
			else:
				_orbit_distance = clampf(_orbit_distance / ZOOM_SPEED, ZOOM_MIN, ZOOM_MAX)
				_apply_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if mb.shift_pressed and PartData.is_axle(selected_part_type):
				set_axle_length(selected_axle_length - 1)
			else:
				_orbit_distance = clampf(_orbit_distance * ZOOM_SPEED, ZOOM_MIN, ZOOM_MAX)
				_apply_camera()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if current_submode == EditSubMode.WIRING:
				_apply_wiring_action(true, mb.shift_pressed)
			elif current_submode == EditSubMode.CHAIN_TRACK:
				_apply_chain_track_action(true)
			elif current_submode == EditSubMode.CONFIGURE:
				_apply_configure_action()
			elif current_submode != EditSubMode.BUILD:
				_apply_tool_action(current_submode == EditSubMode.EXTENDER)
			else:
				if _ghost_valid and selected_part_type >= 0:
					_place_part()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if current_submode == EditSubMode.WIRING:
				_apply_wiring_action(false, mb.shift_pressed)
			elif current_submode == EditSubMode.CHAIN_TRACK:
				_apply_chain_track_action(false)
			elif current_submode != EditSubMode.BUILD:
				# Clic secundario en modo herramienta: acción inversa
				_apply_tool_action(current_submode != EditSubMode.EXTENDER)
			else:
				_delete_at_cursor()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbit_dragging:
			_orbit_yaw   -= mm.relative.x * ORBIT_SPEED
			_orbit_pitch  = clampf(_orbit_pitch - mm.relative.y * ORBIT_SPEED, 5.0, 85.0)
			_apply_camera()
			_orbit_last_mouse = mm.position

# ─── Modo rotación R con Rueda Radial de 6 Ejes ───────────────────────────────
func _enter_rotation_mode() -> void:
	_r_held = true
	_r_press_time = Time.get_ticks_msec() / 1000.0
	_frozen_ghost_grid_pos = _ghost_grid_pos

	# Sincronizar estado interno horizontal/vertical para consistencia
	match selected_direction:
		0: _horiz_idx = 0; _vert_state = 0
		1: _horiz_idx = 1; _vert_state = 0
		2: _horiz_idx = 2; _vert_state = 0
		3: _horiz_idx = 3; _vert_state = 0
		4: _vert_state = 1
		5: _vert_state = -1

	# Abrir menú radial centrado en la proyección 3D del bloque en pantalla
	if _radial_menu != null:
		var menu_pos: Vector2 = Vector2(640, 360)
		var vp := get_viewport()
		if _camera != null and is_instance_valid(_ghost) and _ghost.visible and not _camera.is_position_behind(_ghost.global_position):
			menu_pos = _camera.unproject_position(_ghost.global_position)
		elif vp != null:
			menu_pos = vp.get_mouse_position()

		if vp != null:
			var vp_size := vp.get_visible_rect().size
			var margin := 210.0
			menu_pos = menu_pos.clamp(Vector2(margin, margin), vp_size - Vector2(margin, margin))
		_radial_menu.open_menu(menu_pos, selected_direction, selected_rotation)

	if _ghost_mesh:
		_ghost_mesh.material_override = _mat_rot
	rotation_mode_changed.emit(true)

func _exit_rotation_mode() -> void:
	var press_duration := (Time.get_ticks_msec() / 1000.0) - _r_press_time
	_r_held = false

	var changed := false
	if _radial_menu != null and _radial_menu.is_menu_open():
		var res: Variant = _radial_menu.close_menu()
		if res is Vector2i:
			if res.x != selected_direction or res.y != selected_rotation:
				selected_direction = res.x
				selected_rotation = res.y
				changed = true
		elif res is int:
			if res != selected_direction:
				selected_direction = res
				changed = true

	if not changed and press_duration < 0.22:
		# Tap rápido en R (< 220ms) sin cambio de sector: cicla el Roll 90°
		selected_rotation = (selected_rotation + 1) % 4

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _ghost_mesh:
		_ghost_mesh.material_override = _mat_ok if _ghost_valid else _mat_bad
	rotation_mode_changed.emit(false)
	direction_changed.emit(selected_direction)
	_update_ghost()

func _apply_rotation_from_state() -> void:
	if _vert_state == 1:
		selected_direction = 4  # UP
	elif _vert_state == -1:
		selected_direction = 5  # DOWN
	else:
		selected_direction = HORIZ_DIRS[_horiz_idx]
	direction_changed.emit(selected_direction)

# ─── Proceso y Navegación WASD de Cámara en Taller ──────────────────────────
func _process(delta: float) -> void:
	if _camera == null:
		_camera = get_viewport().get_camera_3d()
		if _camera == null:
			return

	_process_camera_navigation(delta)

	if current_submode == EditSubMode.BUILD:
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		if is_instance_valid(_wiring_preview_mesh):
			_wiring_preview_mesh.visible = false
		_update_ghost()
	elif current_submode == EditSubMode.WIRING:
		if is_instance_valid(_ghost):
			_ghost.visible = false
		if is_instance_valid(_mirror_ghost):
			_mirror_ghost.visible = false
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		_update_wiring_mode()
	elif current_submode == EditSubMode.CHAIN_TRACK or current_submode == EditSubMode.CONFIGURE:
		if is_instance_valid(_ghost):
			_ghost.visible = false
		if is_instance_valid(_mirror_ghost):
			_mirror_ghost.visible = false
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		if is_instance_valid(_wiring_preview_mesh):
			_wiring_preview_mesh.visible = false
	else:
		if is_instance_valid(_ghost):
			_ghost.visible = false
		if is_instance_valid(_mirror_ghost):
			_mirror_ghost.visible = false
		if is_instance_valid(_wiring_preview_mesh):
			_wiring_preview_mesh.visible = false
		_update_tool_ghost()

## Navegación de foco de cámara en el plano horizontal XZ usando WASD / Flechas.
func _process_camera_navigation(delta: float) -> void:
	if _r_held:
		return

	var move_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_vec.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_vec.y -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_vec.x += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_vec.x -= 1.0

	if move_vec.length_squared() > 0.001:
		move_vec = move_vec.normalized()
		var yaw_rad := deg_to_rad(_orbit_yaw)
		var cam_fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad)).normalized()
		var cam_right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad)).normalized()

		var speed: float = 12.0
		if Input.is_key_pressed(KEY_SHIFT):
			speed = 24.0

		var delta_pos := (cam_fwd * move_vec.y + cam_right * move_vec.x) * speed * delta
		_orbit_pivot += delta_pos
		_apply_camera()

# ─── Control de Modo Espejo y Hotbar Dual ──────────────────────────────────
func toggle_mirror_mode() -> bool:
	set_mirror_mode(not mirror_mode_active)
	return mirror_mode_active

func cycle_direction() -> void:
	selected_direction = (selected_direction + 1) % 6
	_update_ghost()
	direction_changed.emit(selected_direction)

func set_mirror_mode(active: bool) -> void:
	mirror_mode_active = active
	if is_instance_valid(_mirror_plane_visual):
		_mirror_plane_visual.visible = mirror_mode_active
	if not mirror_mode_active and is_instance_valid(_mirror_ghost):
		_mirror_ghost.visible = false
	mirror_mode_changed.emit(mirror_mode_active)
	history_action.emit("🪞 Modo Espejo: " + ("ACTIVADO [M]" if mirror_mode_active else "DESACTIVADO [M]"))

func toggle_hotbar_mode() -> int:
	var new_mode: int = 1 if hotbar_mode == 0 else 0
	set_hotbar_mode(new_mode)
	return hotbar_mode

func set_hotbar_mode(mode: int) -> void:
	hotbar_mode = clampi(mode, 0, 1)
	hotbar_mode_changed.emit(hotbar_mode)
	var mode_title: String = "🛠️ Herramientas de Edición" if hotbar_mode == 1 else "📦 Piezas Rápidas"
	history_action.emit("Barra: " + mode_title)

func _trigger_tool_hotbar_slot(slot_idx: int) -> void:
	match slot_idx:
		0: set_submode(EditSubMode.BUILD)
		1: set_submode(EditSubMode.EXTENDER)
		2: set_submode(EditSubMode.CHISEL)
		3: set_submode(EditSubMode.WIRING)
		4: toggle_mirror_mode()
		5: toggle_wind_tunnel()
		6: focus_camera_on_vehicle()
		7: set_submode(EditSubMode.CHAIN_TRACK)
		8: set_submode(EditSubMode.CONFIGURE)

# ─── Cámara orbital ────────────────────────────────────────────────────────────
func _apply_camera() -> void:
	if _camera == null:
		return
	var yaw_rad   := deg_to_rad(_orbit_yaw)
	var pitch_rad := deg_to_rad(_orbit_pitch)
	var offset := Vector3(
		_orbit_distance * cos(pitch_rad) * sin(yaw_rad),
		_orbit_distance * sin(pitch_rad),
		_orbit_distance * cos(pitch_rad) * cos(yaw_rad)
	)
	_camera.position = _orbit_pivot + offset
	_camera.look_at(_orbit_pivot + Vector3(0, 0.5, 0), Vector3.UP)

# ─── Ghost (previsualización) ──────────────────────────────────────────────────
func _update_ghost() -> void:
	if selected_part_type < 0:
		_ghost.visible = false
		if is_instance_valid(_mirror_ghost):
			_mirror_ghost.visible = false
		return

	var gp: Vector3i = Vector3i.ZERO
	var effective_dir: int = selected_direction
	var can_mount_on_axle: bool = (
		PartData.is_gear(selected_part_type) or
		PartData.is_wheel(selected_part_type) or
		PartData.is_structure(selected_part_type) or
		PartData.is_motor(selected_part_type)
	)

	if _r_held:
		# Durante la rotación referencial con [R], congelar posición del ghost para previsualización fija
		gp = _frozen_ghost_grid_pos
		effective_dir = _ghost_direction
	else:
		var mouse    := get_viewport().get_mouse_position()
		var vp_size  := get_viewport().get_visible_rect().size

		# Ocultar ghost si el cursor está fuera de la zona 3D (sobre el HUD)
		if mouse.x < 0 or mouse.y < 0 or mouse.x > vp_size.x or mouse.y > vp_size.y - 64.0:
			_ghost.visible = false
			if is_instance_valid(_mirror_ghost):
				_mirror_ghost.visible = false
			return

		var ray_o := _camera.project_ray_origin(mouse)
		var ray_d := _camera.project_ray_normal(mouse)

		# ── Raycast físico: detecta bloques colocados Y el piso ──────────────────
		var space  := get_world_3d().direct_space_state
		var query  := PhysicsRayQueryParameters3D.create(ray_o, ray_o + ray_d * 300.0)
		query.collision_mask = 0xFFFFFFFF
		var result: Dictionary = space.intersect_ray(query)

		var is_shift_pressed := Input.is_key_pressed(KEY_SHIFT)
		var step: int = 1 if is_shift_pressed else PartData.SUBDIVISIONS

		if not result.is_empty():
			var col: Variant = result.get("collider")
			if col != null and (col as Object).has_meta("part_config"):
				var cfg: PartConfig = (col as Object).get_meta("part_config")
				if PartData.is_axle(cfg.part_type) and can_mount_on_axle:
					# Snapping coaxial sobre el eje: proyectar hit_pos a lo largo de la línea del eje
					var fwd := PartConfig.get_direction_vector(cfg.direction)
					var fwd_world := Vector3(fwd)
					var axle_center := Vector3(cfg.position) * micro_cell_size
					var hit_pos: Vector3 = to_local(result.get("position", to_global(axle_center)))
					var dist: float = (hit_pos - axle_center).dot(fwd_world)
					var offset_micro: float = dist / micro_cell_size
					var snapped_offset: int = int(round(offset_micro / float(step))) * step

					var axle_len: int = maxi(1, cfg.length_in_voxels)
					var half_len: int = axle_len / 2
					snapped_offset = clampi(snapped_offset, -half_len, axle_len - 1 - half_len)

					gp = cfg.position + fwd * snapped_offset
					effective_dir = cfg.direction
				else:
					# Golpeó un bloque colocado u otra pieza — colocar en la celda adyacente según el paso
					var normal: Vector3 = (global_basis.inverse() * result.get("normal", Vector3.UP)).normalized()
					gp = cfg.position + _normal_to_grid_offset(normal, step)
			else:
				# Golpeó el piso u otro collider — snap a Y = 0 local (micro o macro según Shift)
				var hit_pos: Vector3 = to_local(result.get("position", global_position))
				if is_shift_pressed:
					gp = Vector3i(
						int(round(hit_pos.x / micro_cell_size)),
						0,
						int(round(hit_pos.z / micro_cell_size))
					)
				else:
					gp = Vector3i(
						int(round(hit_pos.x / cell_size)) * PartData.SUBDIVISIONS,
						0,
						int(round(hit_pos.z / cell_size)) * PartData.SUBDIVISIONS
					)
		else:
			# Sin colisión — fallback al plano Y = global_position.y
			var plane := Plane(Vector3.UP, global_position.y)
			var hit: Variant = plane.intersects_ray(ray_o, ray_d)
			if hit == null:
				_ghost.visible = false
				return
			var hv := to_local(hit as Vector3)
			if is_shift_pressed:
				gp = Vector3i(
					int(round(hv.x / micro_cell_size)),
					0,
					int(round(hv.z / micro_cell_size))
				)
			else:
				gp = Vector3i(
					int(round(hv.x / cell_size)) * PartData.SUBDIVISIONS,
					0,
					int(round(hv.z / cell_size)) * PartData.SUBDIVISIONS
				)

		# Auto-alineación contextual si la celda 'gp' está atravesada por un eje:
		if can_mount_on_axle:
			var part_in_cell: PartConfig = VehicleGraph.get_part_at_voxel(gp)
			if part_in_cell != null and PartData.is_axle(part_in_cell.part_type):
				effective_dir = part_in_cell.direction

	_ghost_direction = effective_dir
	_ghost_grid_pos  = gp
	_ghost.position  = Vector3(gp) * micro_cell_size
	if PartData.is_aero_surface(selected_part_type) or PartData.is_structure(selected_part_type) or PartData.is_motor(selected_part_type):
		PartMeshFactory._apply_part_basis(_ghost, _ghost_direction, selected_rotation)
	else:
		PartMeshFactory._apply_direction_orientation(_ghost, _ghost_direction)
	_ghost.visible   = true

	var temp_cfg := PartConfig.make(selected_part_type, gp, _ghost_direction, selected_rotation, selected_axle_length)
	var can_place: bool = VehicleGraph.can_place_part(temp_cfg)
	var is_connected: bool = VehicleGraph.is_part_connected_to_graph(temp_cfg)
	_ghost_valid = can_place and is_connected
	if not _r_held and _ghost_mesh:
		_ghost_mesh.material_override = _mat_ok if _ghost_valid else _mat_bad

	# Actualizar Ghost secundario de Modo Espejo
	if mirror_mode_active and is_instance_valid(_mirror_ghost):
		if MirrorSystemScript.is_centerline_piece(temp_cfg):
			_mirror_ghost.visible = false
		else:
			var m_cfg := MirrorSystemScript.get_mirrored_config(temp_cfg)
			if m_cfg != null:
				_mirror_ghost.position = Vector3(m_cfg.position) * micro_cell_size
				if PartData.is_aero_surface(selected_part_type) or PartData.is_structure(selected_part_type) or PartData.is_motor(selected_part_type):
					PartMeshFactory._apply_part_basis(_mirror_ghost, m_cfg.direction, m_cfg.rotation)
				else:
					PartMeshFactory._apply_direction_orientation(_mirror_ghost, m_cfg.direction)

				var m_can_place: bool = VehicleGraph.can_place_part(m_cfg)
				var m_connected: bool = VehicleGraph.is_part_connected_to_graph(m_cfg) or _ghost_valid
				var m_valid: bool = m_can_place and m_connected
				if _mirror_ghost_mesh:
					_mirror_ghost_mesh.material_override = _mat_ok if m_valid else _mat_bad
				_mirror_ghost.visible = true
			else:
				_mirror_ghost.visible = false
	else:
		if is_instance_valid(_mirror_ghost):
			_mirror_ghost.visible = false

## Convierte una normal de colisión al offset de micro-voxeles correspondiente.
## Encuentra el eje dominante y devuelve +step o -step en ese eje.
func _normal_to_grid_offset(normal: Vector3, step: int = 3) -> Vector3i:
	var ax := absf(normal.x)
	var ay := absf(normal.y)
	var az := absf(normal.z)
	if ax >= ay and ax >= az:
		return Vector3i((1 if normal.x > 0.0 else -1) * step, 0, 0)
	elif ay >= ax and ay >= az:
		return Vector3i(0, (1 if normal.y > 0.0 else -1) * step, 0)
	else:
		return Vector3i(0, 0, (1 if normal.z > 0.0 else -1) * step)

# ─── Colocar / Borrar ─────────────────────────────────────────────────────────
func _place_part() -> void:
	push_undo_state()
	var cfg := PartConfig.make(selected_part_type, _ghost_grid_pos,
		_ghost_direction, selected_rotation, selected_axle_length)
	VehicleGraph.add_part(cfg)

	# Modo Espejo: colocar contraparte simétrica en -X si no está en la línea central
	if mirror_mode_active and not MirrorSystemScript.is_centerline_piece(cfg):
		var m_cfg := MirrorSystemScript.get_mirrored_config(cfg)
		if m_cfg != null and VehicleGraph.can_place_part(m_cfg):
			VehicleGraph.add_part(m_cfg)

	part_placed.emit()
	recalculate_powertrain()

func _delete_at_cursor() -> void:
	if _camera == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var from   := _camera.project_ray_origin(mouse)
	var to     := from + _camera.project_ray_normal(mouse) * 300.0
	var space  := get_world_3d().direct_space_state
	var query  := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 0xFFFFFFFF
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		return
	var col: Variant = result.get("collider")
	if col != null and (col as Object).has_meta("part_config"):
		var cfg: PartConfig = (col as Object).get_meta("part_config")
		push_undo_state()
		VehicleGraph.remove_part(cfg, false)

		# Modo Espejo: borrar también la pieza simétrica homóloga si existe
		if mirror_mode_active and not MirrorSystemScript.is_centerline_piece(cfg):
			var m_cfg := MirrorSystemScript.get_mirrored_config(cfg)
			if m_cfg != null:
				var m_voxels: Array[Vector3i] = m_cfg.get_occupied_voxels()
				var sym_part: PartConfig = null
				for v in m_voxels:
					var p: PartConfig = VehicleGraph.get_part_at_voxel(v)
					if p != null and p != cfg:
						sym_part = p
						break
				if sym_part != null:
					VehicleGraph.remove_part(sym_part, false)

		part_deleted.emit()
		recalculate_powertrain()

# ─── Herramientas: Extensor y Cincel (Ghost y Modificaciones) ────────────────
func _update_tool_ghost() -> void:
	if _camera == null:
		return

	var mouse := get_viewport().get_mouse_position()
	var vp_size := get_viewport().get_visible_rect().size

	if mouse.x < 0 or mouse.y < 0 or mouse.x > vp_size.x or mouse.y > vp_size.y - 64.0:
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		_hovered_config = null
		_preview_config = null
		return

	var ray_o := _camera.project_ray_origin(mouse)
	var ray_d := _camera.project_ray_normal(mouse)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_o, ray_o + ray_d * 300.0)
	query.collision_mask = 0xFFFFFFFF
	var result: Dictionary = space.intersect_ray(query)

	if result.is_empty():
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		_hovered_config = null
		_preview_config = null
		return

	var col: Variant = result.get("collider")
	if col == null or not (col as Object).has_meta("part_config"):
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		_hovered_config = null
		_preview_config = null
		return

	var cfg: PartConfig = (col as Object).get_meta("part_config")
	_hovered_config = cfg
	var is_ext: bool = (current_submode == EditSubMode.EXTENDER)
	var mod_cfg := _calculate_modified_config(cfg, is_ext)

	if mod_cfg == null:
		if is_instance_valid(_tool_ghost):
			_tool_ghost.visible = false
		_preview_config = null
		return

	if _preview_config == null or not _preview_config.equals(mod_cfg) or not is_instance_valid(_tool_ghost):
		_preview_config = mod_cfg
		if is_instance_valid(_tool_ghost):
			_tool_ghost.queue_free()
		_tool_ghost = PartMeshFactory.create_visual_node(mod_cfg, cell_size)
		add_child(_tool_ghost)

	_tool_ghost.position = Vector3(mod_cfg.position) * micro_cell_size
	var can_fit: bool = VehicleGraph.can_place_part(mod_cfg, cfg)
	var mat: Material = (_mat_extender if is_ext else _mat_chisel) if can_fit else _mat_bad
	_apply_tool_material_recursive(_tool_ghost, mat)
	_tool_ghost.visible = true

func _apply_tool_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_tool_material_recursive(child, mat)

func _calculate_modified_config(cfg: PartConfig, is_extender: bool) -> PartConfig:
	if cfg == null:
		return null

	if PartData.is_axle(cfg.part_type):
		var step: int = 3 if Input.is_key_pressed(KEY_SHIFT) else 1
		var cur_len: int = cfg.length_in_voxels if cfg.length_in_voxels > 0 else 3
		var new_len: int = mini(cur_len + step, PartData.MAX_EXTENDED_LENGTH) if is_extender else maxi(cur_len - step, 1)
		if new_len == cur_len:
			return null
		return PartConfig.make(cfg.part_type, cfg.position, cfg.direction, cfg.rotation, new_len)

	elif PartData.is_structure(cfg.part_type):
		var cur_len: int = cfg.length_in_voxels if cfg.length_in_voxels > 0 else 3
		var new_len: int = mini(cur_len + 3, PartData.MAX_EXTENDED_LENGTH) if is_extender else maxi(cur_len - 3, 3)
		if new_len == cur_len:
			return null
		return PartConfig.make(cfg.part_type, cfg.position, cfg.direction, cfg.rotation, new_len)

	elif PartData.is_gear(cfg.part_type):
		var idx: int = GEAR_CYCLE.find(cfg.part_type)
		if idx == -1:
			return null
		var new_idx: int = mini(idx + 1, GEAR_CYCLE.size() - 1) if is_extender else maxi(idx - 1, 0)
		if new_idx == idx:
			return null
		return PartConfig.make(GEAR_CYCLE[new_idx], cfg.position, cfg.direction, cfg.rotation, cfg.length_in_voxels)

	elif PartData.is_wheel(cfg.part_type):
		var cycle: Array[int] = []
		if WHEEL_STREET_CYCLE.has(cfg.part_type):
			cycle = WHEEL_STREET_CYCLE
		elif WHEEL_DIRT_CYCLE.has(cfg.part_type):
			cycle = WHEEL_DIRT_CYCLE
		elif WHEEL_RACING_CYCLE.has(cfg.part_type):
			cycle = WHEEL_RACING_CYCLE
		else:
			cycle = WHEEL_STREET_CYCLE

		var idx: int = cycle.find(cfg.part_type)
		if idx == -1:
			idx = 0
		var new_idx: int = mini(idx + 1, cycle.size() - 1) if is_extender else maxi(idx - 1, 0)
		if new_idx == idx:
			return null
		var new_len: int = new_idx + 1
		return PartConfig.make(cycle[new_idx], cfg.position, cfg.direction, cfg.rotation, new_len)

	elif PartData.is_motor(cfg.part_type):
		if MOTOR_COMBUSTION_CYCLE.has(cfg.part_type):
			var idx: int = MOTOR_COMBUSTION_CYCLE.find(cfg.part_type)
			var new_idx: int = mini(idx + 1, MOTOR_COMBUSTION_CYCLE.size() - 1) if is_extender else maxi(idx - 1, 0)
			if new_idx == idx:
				return null
			return PartConfig.make(MOTOR_COMBUSTION_CYCLE[new_idx], cfg.position, cfg.direction, cfg.rotation, cfg.length_in_voxels)
		elif MOTOR_ELECTRIC_CYCLE.has(cfg.part_type):
			var idx: int = MOTOR_ELECTRIC_CYCLE.find(cfg.part_type)
			var new_idx: int = mini(idx + 1, MOTOR_ELECTRIC_CYCLE.size() - 1) if is_extender else maxi(idx - 1, 0)
			if new_idx == idx:
				return null
			return PartConfig.make(MOTOR_ELECTRIC_CYCLE[new_idx], cfg.position, cfg.direction, cfg.rotation, cfg.length_in_voxels)

	return null

func _apply_tool_action(is_extender: bool) -> void:
	if _hovered_config == null:
		return
	var modified := _calculate_modified_config(_hovered_config, is_extender)
	if modified == null:
		return
	if not VehicleGraph.can_place_part(modified, _hovered_config):
		history_action.emit("⚠️ Sin espacio para modificar " + PartData.get_part_name(_hovered_config.part_type))
		return

	push_undo_state()
	var old_name: String = PartData.get_part_name(_hovered_config.part_type)
	var new_name: String = PartData.get_part_name(modified.part_type)
	var verb: String = "Extendido" if is_extender else "Cincelado"
	var desc: String = "%s: %s -> %s" % [verb, old_name, new_name]

	var ok: bool = VehicleGraph.replace_part(_hovered_config, modified)
	if ok:
		var orig_hovered := _hovered_config
		_hovered_config = modified

		# Modo Espejo: modificar también la pieza homóloga simétrica si existe
		if mirror_mode_active and not MirrorSystemScript.is_centerline_piece(orig_hovered):
			var m_orig := MirrorSystemScript.get_mirrored_config(orig_hovered)
			if m_orig != null:
				var m_part: PartConfig = null
				for v in m_orig.get_occupied_voxels():
					var p: PartConfig = VehicleGraph.get_part_at_voxel(v)
					if p != null and p != orig_hovered and p != modified:
						m_part = p
						break
				if m_part != null:
					var m_mod := _calculate_modified_config(m_part, is_extender)
					if m_mod != null and VehicleGraph.can_place_part(m_mod, m_part):
						VehicleGraph.replace_part(m_part, m_mod)

		recalculate_powertrain()
		history_action.emit(desc)
		if is_instance_valid(_tool_ghost):
			_tool_ghost.queue_free()
			_tool_ghost = null

# ─── Pila de Historial (Deshacer Alt+Z / Rehacer Alt+Y) ──────────────────────
func push_undo_state() -> void:
	if VehicleGraph == null:
		return
	var snap: Dictionary = {
		"configs": VehicleGraph.serialize_to_snapshot(),
		"wires": VehicleGraph.get_input_wires(),
		"central": VehicleGraph.get_central_module()
	}
	_undo_stack.append(snap)
	if _undo_stack.size() > MAX_UNDO_DEPTH:
		_undo_stack.pop_front()
	_redo_stack.clear()

func undo() -> void:
	if _undo_stack.is_empty():
		history_action.emit("⚠️ Nada que deshacer")
		return
	var current_snap: Dictionary = {
		"configs": VehicleGraph.serialize_to_snapshot(),
		"wires": VehicleGraph.get_input_wires(),
		"central": VehicleGraph.get_central_module()
	}
	_redo_stack.append(current_snap)
	var prev_entry: Variant = _undo_stack.pop_back()
	clear_all_visuals()
	var configs_data: Array = prev_entry if prev_entry is Array else (prev_entry as Dictionary).get("configs", [])
	VehicleGraph.restore_from_snapshot(configs_data)
	if prev_entry is Dictionary:
		var d := prev_entry as Dictionary
		if d.has("wires"):
			VehicleGraph.set_input_wires(d["wires"])
		if d.has("central") and d["central"] != null:
			VehicleGraph.set_central_module(d["central"])
	focus_camera_on_vehicle()
	recalculate_powertrain()
	if current_submode == EditSubMode.WIRING:
		_refresh_wiring_visuals()
	history_action.emit("↩️ Deshacer (Alt+Z)")

func redo() -> void:
	if _redo_stack.is_empty():
		history_action.emit("⚠️ Nada que rehacer")
		return
	var current_snap: Dictionary = {
		"configs": VehicleGraph.serialize_to_snapshot(),
		"wires": VehicleGraph.get_input_wires(),
		"central": VehicleGraph.get_central_module()
	}
	_undo_stack.append(current_snap)
	var next_entry: Variant = _redo_stack.pop_back()
	clear_all_visuals()
	var configs_data: Array = next_entry if next_entry is Array else (next_entry as Dictionary).get("configs", [])
	VehicleGraph.restore_from_snapshot(configs_data)
	if next_entry is Dictionary:
		var d := next_entry as Dictionary
		if d.has("wires"):
			VehicleGraph.set_input_wires(d["wires"])
		if d.has("central") and d["central"] != null:
			VehicleGraph.set_central_module(d["central"])
	focus_camera_on_vehicle()
	recalculate_powertrain()
	if current_submode == EditSubMode.WIRING:
		_refresh_wiring_visuals()
	history_action.emit("↪️ Rehacer (Alt+Y)")

func set_submode(mode: EditSubMode) -> void:
	current_submode = mode
	if is_instance_valid(_tool_ghost):
		_tool_ghost.visible = false
	if is_instance_valid(_ghost):
		_ghost.visible = (current_submode == EditSubMode.BUILD and selected_part_type >= 0)
	var mode_name: String = ""
	match current_submode:
		EditSubMode.BUILD: mode_name = "Construir"
		EditSubMode.EXTENDER: mode_name = "Extensor"
		EditSubMode.CHISEL: mode_name = "Cincel"
		EditSubMode.WIRING: mode_name = "Cablear"
		EditSubMode.CHAIN_TRACK: mode_name = "Cadena / Oruga"
		EditSubMode.CONFIGURE: mode_name = "Configurar Bloque"
	if current_submode == EditSubMode.WIRING:
		_refresh_wiring_visuals()
	else:
		_clear_wiring_visuals()
	if current_submode != EditSubMode.CHAIN_TRACK:
		_chain_tool.reset()
	if current_submode != EditSubMode.CONFIGURE and _config_panel != null and is_instance_valid(_config_panel):
		_config_panel.call("close")
	submode_changed.emit(int(current_submode), mode_name)
	history_action.emit("Modo: " + mode_name)

func _apply_configure_action() -> void:
	var hovered: PartConfig = _get_hovered_part()
	if hovered == null:
		return
	if _config_panel == null or not is_instance_valid(_config_panel):
		_config_panel = PartConfigPanelScript.new()
		add_child(_config_panel)
	_config_panel.call("open_for_part", VehicleGraph, hovered)

func _apply_chain_track_action(is_add: bool) -> void:
	var hovered: PartConfig = _get_hovered_part()
	if hovered == null:
		_chain_tool.reset()
		return
	if not is_add:
		_chain_tool.reset()
		_hose_tool.reset()
		if VehicleGraph != null and VehicleGraph.has_method("remove_chain_links_at"):
			VehicleGraph.call("remove_chain_links_at", hovered.position)
			history_action.emit("⛓️ Enlaces de cadena/oruga/manguera eliminados")
			_refresh_link_preview()
		return
	var res: Dictionary
	if PartData.is_gear(hovered.part_type) or PartData.is_wheel(hovered.part_type) or _chain_tool.has_pending:
		res = _chain_tool.handle_part_click(VehicleGraph, hovered)
	else:
		res = _hose_tool.handle_part_click(VehicleGraph, hovered)
	history_action.emit(str(res.get("message", "")))
	_refresh_link_preview()

func _refresh_link_preview() -> void:
	if _link_preview_root == null or not is_instance_valid(_link_preview_root):
		_link_preview_root = Node3D.new()
		_link_preview_root.name = "ChainTrackPreviewRoot"
		add_child(_link_preview_root)
	ChainToolScript.rebuild_preview_visuals(_link_preview_root, VehicleGraph, micro_cell_size)
	HoseToolScript.rebuild_hose_previews(_link_preview_root, VehicleGraph, micro_cell_size)

func cycle_submode() -> void:
	var next_mode: int = (int(current_submode) + 1) % 4
	set_submode(next_mode as EditSubMode)

# ─── Herramienta de Cableado (Wiring Visuals & Logic) ─────────────────────────
func _get_hovered_part() -> PartConfig:
	if _camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var vp_size := get_viewport().get_visible_rect().size
	if mouse.x < 0 or mouse.y < 0 or mouse.x > vp_size.x or mouse.y > vp_size.y - 64.0:
		return null
	var ray_o := _camera.project_ray_origin(mouse)
	var ray_d := _camera.project_ray_normal(mouse)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_o, ray_o + ray_d * 300.0)
	query.collision_mask = 0xFFFFFFFF
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		return null
	var col: Variant = result.get("collider")
	if col != null and (col as Object).has_meta("part_config"):
		return (col as Object).get_meta("part_config")
	return null

func _clear_wiring_visuals() -> void:
	if is_instance_valid(_wiring_root):
		for child in _wiring_root.get_children():
			child.queue_free()
	if is_instance_valid(_wiring_preview_mesh):
		_wiring_preview_mesh.visible = false

func _refresh_wiring_visuals() -> void:
	if not is_instance_valid(_wiring_root) or VehicleGraph == null:
		return
	_clear_wiring_visuals()

	var central: PartConfig = VehicleGraph.get_central_module()
	if central == null:
		return

	var c_pos: Vector3 = Vector3(central.position) * micro_cell_size

	# Indicador 3D del Módulo Central (Cabina)
	var marker := MeshInstance3D.new()
	var box_m := BoxMesh.new()
	box_m.size = Vector3.ONE * cell_size * 0.35
	marker.mesh = box_m
	var mat_c := StandardMaterial3D.new()
	mat_c.albedo_color = Color(1.0, 0.85, 0.1) # Oro Cabina
	mat_c.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mat_c
	marker.position = c_pos
	_wiring_root.add_child(marker)

	# Agrupar cables por tipo para generar mallas de líneas 3D
	var steer_lines: Array[Vector3] = []
	var steer_inv_lines: Array[Vector3] = []
	var throttle_lines: Array[Vector3] = []

	var bus: InputSystem.InputBus = VehicleGraph.get_input_bus()
	for w in bus.wires:
		var target_pos: Vector3 = Vector3(w.target_pos) * micro_cell_size
		if w.source_id == "steer":
			if w.inverted:
				steer_inv_lines.append(c_pos)
				steer_inv_lines.append(target_pos)
			else:
				steer_lines.append(c_pos)
				steer_lines.append(target_pos)
		elif w.source_id == "throttle":
			throttle_lines.append(c_pos)
			throttle_lines.append(target_pos)

	_add_wire_mesh_instance(steer_lines, _mat_wire_steer)
	_add_wire_mesh_instance(steer_inv_lines, _mat_wire_steer_inv)
	_add_wire_mesh_instance(throttle_lines, _mat_wire_throttle)

func _add_wire_mesh_instance(line_points: Array[Vector3], mat: Material) -> void:
	if line_points.is_empty():
		return
	var imm := ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for pt in line_points:
		imm.surface_add_vertex(pt)
	imm.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = imm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wiring_root.add_child(mi)

	# Nodos esféricos en los puntos terminales de las piezas cableadas
	for i in range(1, line_points.size(), 2):
		var term := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.10 * cell_size
		sm.height = 0.20 * cell_size
		term.mesh = sm
		term.material_override = mat
		term.position = line_points[i]
		_wiring_root.add_child(term)

func _update_wiring_mode() -> void:
	if VehicleGraph == null:
		return
	var central: PartConfig = VehicleGraph.get_central_module()
	if central == null:
		if is_instance_valid(_wiring_preview_mesh):
			_wiring_preview_mesh.visible = false
		return

	var hovered: PartConfig = _get_hovered_part()
	if hovered == null or hovered.equals(central):
		if is_instance_valid(_wiring_preview_mesh):
			_wiring_preview_mesh.visible = false
		return

	var c_pos: Vector3 = Vector3(central.position) * micro_cell_size
	var h_pos: Vector3 = Vector3(hovered.position) * micro_cell_size

	var imm := ImmediateMesh.new()
	imm.surface_begin(Mesh.PRIMITIVE_LINES, _mat_wire_preview)
	imm.surface_add_vertex(c_pos)
	imm.surface_add_vertex(h_pos)
	imm.surface_end()
	_wiring_preview_mesh.mesh = imm
	_wiring_preview_mesh.visible = true

func _apply_wiring_action(is_left: bool, is_shift: bool) -> void:
	if VehicleGraph == null:
		return
	var hovered: PartConfig = _get_hovered_part()
	if hovered == null:
		return

	var bus: InputSystem.InputBus = VehicleGraph.get_input_bus()

	# Shift + Clic izquierdo: Reasignar como nuevo Módulo Central (Cabina)
	if is_left and is_shift:
		push_undo_state()
		VehicleGraph.set_central_module(hovered)
		_refresh_wiring_visuals()
		var p_name: String = PartData.get_part_name(hovered.part_type)
		history_action.emit("🕹️ Cabina reasignada a: %s en %s" % [p_name, hovered.position])
		return

	# Clic derecho: Desconectar cables y tuberías del bloque seleccionado
	if not is_left:
		_hose_tool.reset()
		var removed_any := false
		if bus.has_wire_for_port(hovered.position, "steer") or bus.has_wire_for_port(hovered.position, "throttle") or bus.has_wire_for_port(hovered.position, "brake"):
			push_undo_state()
			bus.remove_wires_for_target(hovered.position)
			_refresh_wiring_visuals()
			removed_any = true
		if VehicleGraph.has_method("remove_chain_links_at"):
			VehicleGraph.call("remove_chain_links_at", hovered.position)
			_refresh_link_preview()
			removed_any = true
		if removed_any:
			var p_name: String = PartData.get_part_name(hovered.part_type)
			history_action.emit("✂️ Cables/tuberías desconectados de: %s" % p_name)
		return

	# Clic izquierdo en Ruedas: Ciclo de dirección (Normal -> Invertida -> Desconectado -> Normal)
	if PartData.is_wheel(hovered.part_type):
		push_undo_state()
		var existing: InputSystem.InputWire = bus.get_wire_for_port(hovered.position, "steer")
		if existing == null:
			bus.add_wire(InputSystem.InputWire.new("steer", hovered.position, "steer", false, 1.0))
			history_action.emit("🟢 Dirección Normal [A/D] asignada a rueda")
		elif not existing.inverted:
			existing.inverted = true
			bus.is_customized = true
			history_action.emit("🟠 Dirección Invertida (4WS) asignada a rueda")
		else:
			bus.remove_wire(hovered.position, "steer")
			history_action.emit("⚪ Rueda desacoplada de dirección (Eje fijo)")
		_refresh_wiring_visuals()
		return

	# Clic izquierdo en Motores: Toggle de acelerador (Conectado <-> Desconectado)
	if PartData.is_motor(hovered.part_type):
		push_undo_state()
		var existing: InputSystem.InputWire = bus.get_wire_for_port(hovered.position, "throttle")
		if existing == null:
			bus.add_wire(InputSystem.InputWire.new("throttle", hovered.position, "throttle", false, 1.0))
			history_action.emit("🔵 Acelerador [W/S] conectado al motor")
		else:
			bus.remove_wire(hovered.position, "throttle")
			history_action.emit("⚪ Acelerador desconectado del motor")
		_refresh_wiring_visuals()
		return

	# Clic izquierdo en Frenos: Toggle de freno [Espacio] (Conectado <-> Desconectado)
	if PartData.is_brake(hovered.part_type):
		push_undo_state()
		var existing_b: InputSystem.InputWire = bus.get_wire_for_port(hovered.position, "brake")
		if existing_b == null:
			bus.add_wire(InputSystem.InputWire.new("brake", hovered.position, "brake", false, 1.0))
			history_action.emit("🛑 Freno [Espacio] conectado")
		else:
			bus.remove_wire(hovered.position, "brake")
			history_action.emit("⚪ Freno desconectado")
		_refresh_wiring_visuals()
		return

	# Clic izquierdo en otros bloques: si tiene puerto auxiliar, conectar tubería/manguera con Cablear
	var port_check := _hose_tool._pick_aux_port(hovered, VehicleGraph)
	if port_check != null:
		var h_res: Dictionary = _hose_tool.handle_part_click(VehicleGraph, hovered)
		history_action.emit(str(h_res.get("message", "")))
		_refresh_link_preview()
		return

	var info_name: String = PartData.get_part_name(hovered.part_type)
	history_action.emit("ℹ️ Bloque: %s [Shift+Clic para designar Cabina]" % info_name)

## Analiza el tren motriz actual del vehículo en tiempo de construcción y emite telemetría.
func recalculate_powertrain() -> PowertrainSolver.PowertrainResult:
	var all_configs: Array = VehicleGraph.get_all_configs()
	var wheels: Array[PartConfig] = []
	var typed_configs: Array[PartConfig] = []
	for c: Variant in all_configs:
		var cfg := c as PartConfig
		typed_configs.append(cfg)
		if PartData.is_wheel(cfg.part_type):
			wheels.append(cfg)
	var res: PowertrainSolver.PowertrainResult = PowertrainSolver.solve(typed_configs, wheels)
	powertrain_updated.emit(res.powertrain_summary, res.total_ratio)
	return res

# ─── API pública ───────────────────────────────────────────────────────────────
func select_part_type(part_type: int) -> void:
	selected_part_type = part_type
	if PartData.is_axle(part_type):
		selected_axle_length = PartData.get_axle_length(part_type)

	# Teñir ghost con el color de la categoría de la pieza y adaptar su malla
	var props  := PartData.get_props(part_type)
	var color: Color = CAT_COLORS.get(props.category, CAT_COLORS[255])
	_mat_ok.albedo_color = Color(color.r, color.g, color.b, 0.42)

	if _ghost_mesh != null:
		var ghost_info: Dictionary = PartMeshFactory.get_part_ghost_mesh_and_scale(
			part_type, cell_size, selected_axle_length
		)
		_ghost_mesh.mesh = ghost_info.get("mesh", null)
		_ghost_mesh.scale = ghost_info.get("scale", Vector3.ONE)
		_ghost_mesh.rotation_degrees = ghost_info.get("rotation_degrees", Vector3.ZERO)
		_ghost_mesh.position = ghost_info.get("offset", Vector3.ZERO)
		if _mirror_ghost_mesh != null:
			_mirror_ghost_mesh.mesh = ghost_info.get("mesh", null)
			_mirror_ghost_mesh.scale = ghost_info.get("scale", Vector3.ONE)
			_mirror_ghost_mesh.rotation_degrees = ghost_info.get("rotation_degrees", Vector3.ZERO)
			_mirror_ghost_mesh.position = ghost_info.get("offset", Vector3.ZERO)

## Ajusta la longitud activa de un eje (1..50 micro-voxeles con el extensor) y actualiza la previsualización ghost.
func set_axle_length(new_len: int) -> void:
	selected_axle_length = clampi(new_len, 1, PartData.MAX_EXTENDED_LENGTH)
	if _ghost_mesh != null and PartData.is_axle(selected_part_type):
		var ghost_info: Dictionary = PartMeshFactory.get_part_ghost_mesh_and_scale(
			selected_part_type, cell_size, selected_axle_length
		)
		_ghost_mesh.mesh = ghost_info.get("mesh", null)
		if _mirror_ghost_mesh != null:
			_mirror_ghost_mesh.mesh = ghost_info.get("mesh", null)
		_update_ghost()

func get_selected_direction() -> int:
	return selected_direction

func set_workshop_origin(world_pos: Vector3, yaw_deg: float = 0.0) -> void:
	position = world_pos
	rotation_degrees.y = yaw_deg
	focus_camera_on_vehicle()

func focus_camera_on_vehicle() -> void:
	## Centra la cámara orbital sobre el centro de masa del vehículo.
	var configs: Array = VehicleGraph.get_all_configs()
	var local_center := Vector3.ZERO
	if not configs.is_empty():
		var sum := Vector3.ZERO
		for c: Variant in configs:
			sum += Vector3((c as PartConfig).position)
		local_center = (sum / float(configs.size())) * micro_cell_size
	_orbit_pivot = to_global(local_center) if is_inside_tree() else (position + local_center)
	_apply_camera()

# ─── Sync con VehicleGraph ─────────────────────────────────────────────────────
func _on_part_added(config: PartConfig) -> void:
	var root := Node3D.new()
	root.position = Vector3(config.position) * micro_cell_size
	add_child(root)

	# Visual procedural detallado (engranajes con dientes, ejes, motores, ruedas)
	var visual := PartMeshFactory.create_visual_node(config, cell_size)
	root.add_child(visual)

	# Collider para borrado con clic derecho y raycast de snapping
	var body := StaticBody3D.new()
	var csh  := CollisionShape3D.new()
	if PartData.is_axle(config.part_type):
		var cyl := CylinderShape3D.new()
		var axle_len: float = float(config.length_in_voxels if config.length_in_voxels > 0 else 3) * micro_cell_size
		cyl.height = axle_len * 0.98
		cyl.radius = micro_cell_size * 0.85
		csh.shape  = cyl
		PartMeshFactory._apply_direction_orientation(body, config.direction)
	elif PartData.is_gear(config.part_type):
		var cyl := CylinderShape3D.new()
		var g_rad: float = float(PartData.get_gear_radius(config.part_type)) * micro_cell_size
		cyl.radius = maxf(micro_cell_size, g_rad)
		cyl.height = micro_cell_size * 0.95
		csh.shape  = cyl
		PartMeshFactory._apply_direction_orientation(body, config.direction)
	elif PartData.is_wheel(config.part_type):
		var cyl := CylinderShape3D.new()
		var w_rad: float = PartData.get_wheel_radius(config.part_type, config.length_in_voxels)
		cyl.radius = w_rad
		cyl.height = cell_size * 0.85
		csh.shape  = cyl
		PartMeshFactory._apply_direction_orientation(body, config.direction)
	elif PartData.is_structure(config.part_type):
		var box  := BoxShape3D.new()
		var len_v: float = float(config.length_in_voxels if config.length_in_voxels > 0 else 3) / 3.0
		box.size = Vector3(cell_size * 0.95, cell_size * len_v * 0.95, cell_size * 0.95)
		csh.shape = box
		PartMeshFactory._apply_part_basis(body, config.direction, config.rotation)
	elif PartData.is_aero_surface(config.part_type):
		var box := BoxShape3D.new()
		var s: float = micro_cell_size
		match config.part_type:
			351: # 1x2
				box.size = Vector3(s * 0.95, s * 0.25, s * 1.95)
				csh.position = Vector3(0.0, 0.0, s * 0.5)
			352: # 2x2
				box.size = Vector3(s * 1.95, s * 0.25, s * 1.95)
				csh.position = Vector3(s * 0.5, 0.0, s * 0.5)
			_: # 1x1
				box.size = Vector3(s * 0.95, s * 0.25, s * 0.95)
		csh.shape = box
		PartMeshFactory._apply_part_basis(body, config.direction, config.rotation)
	else:
		var box  := BoxShape3D.new()
		box.size = Vector3.ONE * cell_size * 0.95
		csh.shape = box
	body.add_child(csh)
	body.set_meta("part_config", config)
	root.add_child(body)

	var key: int = config.compute_hash()
	_placed[key] = root

	if _aero_visualizer != null and _aero_visualizer.visible and _aero_validator != null:
		_aero_validator.recalculate_from_change_point(VehicleGraph, [config])
		_aero_visualizer.update_visuals(_aero_validator.streamlines)

func _on_part_removed(config: PartConfig) -> void:
	var key: int = config.compute_hash()
	if _placed.has(key):
		var n := _placed[key] as Node
		if is_instance_valid(n):
			n.queue_free()
		_placed.erase(key)

	if _aero_visualizer != null and _aero_visualizer.visible and _aero_validator != null:
		_aero_validator.recalculate_from_change_point(VehicleGraph, [config])
		_aero_visualizer.update_visuals(_aero_validator.streamlines)

## Limpia todas las mallas visuales 3D colocadas.
func clear_all_visuals() -> void:
	if _aero_visualizer != null:
		_aero_visualizer.clear_visuals()
	for key in _placed:
		var n := _placed[key] as Node
		if is_instance_valid(n):
			n.queue_free()
	_placed.clear()

## Activa o desactiva la simulación 3D del Túnel de Viento Virtual (Etapa 4)
func toggle_wind_tunnel() -> bool:
	if _aero_visualizer == null or _aero_validator == null or VehicleGraph == null:
		return false
	var is_act := not _aero_visualizer.visible
	_aero_visualizer.visible = is_act
	if is_act:
		_aero_validator.validate(VehicleGraph)
		_aero_visualizer.update_visuals(_aero_validator.streamlines)
		history_action.emit("🌬️ " + _aero_validator.message)
	else:
		_aero_visualizer.clear_visuals()
		history_action.emit("🌬️ Túnel de Viento Desactivado")
	return is_act

## Reconstruye todas las piezas 3D a partir del VehicleGraph actual (usado tras cargar un plano).
func rebuild_from_graph() -> void:
	clear_all_visuals()
	var configs: Array = VehicleGraph.get_all_configs()
	for c: Variant in configs:
		_on_part_added(c as PartConfig)
	focus_camera_on_vehicle()
	recalculate_powertrain()
