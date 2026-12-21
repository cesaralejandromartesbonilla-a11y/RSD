## scene_setup_signals.gd
## Conecta señales entre BuildMode, HudBuild, CatalogScreen y BlueprintDialog
## para mantener SceneSetup enfocado en la máquina de estados.

class_name SceneSetupSignals
extends RefCounted

static func connect_all(
	owner: Node,
	build_mode: Node3D,
	hud: Node,
	catalog: Node,
	blueprint_dialog: Node
) -> void:
	if catalog:
		if catalog.has_signal("part_selected"):
			catalog.part_selected.connect(owner._on_part_selected)
		if catalog.has_signal("catalog_closed"):
			catalog.catalog_closed.connect(owner._on_catalog_closed)

	if build_mode:
		if build_mode.has_signal("direction_changed"):
			build_mode.direction_changed.connect(owner._on_direction_changed)
		if build_mode.has_signal("rotation_mode_changed"):
			build_mode.rotation_mode_changed.connect(owner._on_rotation_mode_changed)
		if build_mode.has_signal("powertrain_updated"):
			build_mode.powertrain_updated.connect(func(summary: String, ratio: float):
				if hud and hud.has_method("update_powertrain_status"):
					hud.call("update_powertrain_status", summary, ratio)
			)
		if build_mode.has_signal("hotbar_slot_selected"):
			build_mode.hotbar_slot_selected.connect(func(slot_idx: int, part_type: int):
				if hud and hud.has_method("select_hotbar_slot"):
					hud.call("select_hotbar_slot", slot_idx)
				owner._on_part_selected(part_type)
			)
		if build_mode.has_signal("submode_changed"):
			build_mode.submode_changed.connect(func(mode: int, mode_name: String):
				if hud and hud.has_method("set_submode"):
					hud.call("set_submode", mode, mode_name)
			)
		if build_mode.has_signal("history_action"):
			build_mode.history_action.connect(func(desc: String):
				if hud and hud.has_method("show_history_action"):
					hud.call("show_history_action", desc)
			)
		if build_mode.has_signal("mirror_mode_changed"):
			build_mode.mirror_mode_changed.connect(func(active: bool):
				if hud and hud.has_method("set_mirror_mode_active"):
					hud.call("set_mirror_mode_active", active)
			)
		if build_mode.has_signal("hotbar_mode_changed"):
			build_mode.hotbar_mode_changed.connect(func(mode: int):
				if hud and hud.has_method("set_hotbar_mode"):
					hud.call("set_hotbar_mode", mode)
			)
		if build_mode.has_signal("open_catalog_requested"):
			build_mode.open_catalog_requested.connect(owner._enter_catalog)
		if build_mode.has_signal("checks_dialog_requested"):
			build_mode.checks_dialog_requested.connect(owner._toggle_vehicle_checks)
		if build_mode.has_signal("shortcuts_dialog_requested"):
			build_mode.shortcuts_dialog_requested.connect(owner._toggle_shortcuts)

	if hud:
		if hud.has_signal("hotbar_selected"):
			hud.hotbar_selected.connect(owner._on_part_selected)
		if hud.has_signal("open_catalog_requested"):
			hud.open_catalog_requested.connect(owner._enter_catalog)
		if hud.has_signal("open_save_requested"):
			hud.open_save_requested.connect(owner._open_save_blueprint)
		if hud.has_signal("open_load_requested"):
			hud.open_load_requested.connect(owner._open_load_blueprint)
		if hud.has_signal("submode_selected"):
			hud.submode_selected.connect(func(mode: int):
				if build_mode and build_mode.has_method("set_submode"):
					build_mode.call("set_submode", mode)
			)
		if hud.has_signal("undo_requested"):
			hud.undo_requested.connect(func():
				if build_mode and build_mode.has_method("undo"):
					build_mode.call("undo")
			)
		if hud.has_signal("redo_requested"):
			hud.redo_requested.connect(func():
				if build_mode and build_mode.has_method("redo"):
					build_mode.call("redo")
			)
		if hud.has_signal("wind_tunnel_toggled"):
			hud.wind_tunnel_toggled.connect(func():
				if build_mode and build_mode.has_method("toggle_wind_tunnel"):
					build_mode.call("toggle_wind_tunnel")
			)
		if hud.has_signal("mirror_toggled"):
			hud.mirror_toggled.connect(func():
				if build_mode and build_mode.has_method("toggle_mirror_mode"):
					build_mode.call("toggle_mirror_mode")
			)
		if hud.has_signal("rotate_requested"):
			hud.rotate_requested.connect(func():
				if build_mode and build_mode.has_method("cycle_direction"):
					build_mode.call("cycle_direction")
			)
		if hud.has_signal("hotbar_mode_toggled"):
			hud.hotbar_mode_toggled.connect(func():
				if build_mode and build_mode.has_method("toggle_hotbar_mode"):
					build_mode.call("toggle_hotbar_mode")
			)
		if hud.has_signal("focus_requested"):
			hud.focus_requested.connect(func():
				if build_mode and build_mode.has_method("focus_camera_on_vehicle"):
					build_mode.call("focus_camera_on_vehicle")
			)
		if hud.has_signal("vehicle_checks_requested"):
			hud.vehicle_checks_requested.connect(owner._toggle_vehicle_checks)
		if hud.has_signal("shortcuts_requested"):
			hud.shortcuts_requested.connect(owner._toggle_shortcuts)

	if blueprint_dialog:
		if blueprint_dialog.has_signal("blueprint_loaded"):
			blueprint_dialog.blueprint_loaded.connect(owner._on_blueprint_loaded)
		if blueprint_dialog.has_signal("vehicle_cleared"):
			blueprint_dialog.vehicle_cleared.connect(owner._on_vehicle_cleared)
		if blueprint_dialog.has_signal("dialog_closed"):
			blueprint_dialog.dialog_closed.connect(owner._on_blueprint_dialog_closed)
