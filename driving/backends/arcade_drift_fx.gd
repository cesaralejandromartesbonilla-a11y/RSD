## arcade_drift_fx.gd
## Efectos visuales ligeros de derrape/polvo para ruedas en Modo Arcade.
## Usa CPUParticles3D para compatibilidad uniforme en Forward+, Mobile y headless.

class_name ArcadeDriftFX
extends RefCounted

const SURFACE_COLORS := {
	"asphalt": Color(0.82, 0.84, 0.88, 0.45),
	"wet_asphalt": Color(0.75, 0.82, 0.90, 0.35),
	"dirt": Color(0.62, 0.48, 0.32, 0.55),
	"gravel": Color(0.66, 0.62, 0.56, 0.50),
	"grass": Color(0.45, 0.52, 0.36, 0.45),
	"mud": Color(0.30, 0.22, 0.14, 0.65),
}

static func create_wheel_particles(parent: Node3D, wheel_r: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "DriftParticles"
	p.emitting = false
	p.amount = 14
	p.lifetime = 0.48
	p.one_shot = false
	p.local_coords = false
	p.position = Vector3(0.0, -wheel_r * 0.85, 0.0)
	p.direction = Vector3(0.0, 0.55, 0.85)
	p.spread = 32.0
	p.gravity = Vector3(0.0, -2.5, 0.0)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.4
	p.scale_amount_min = 0.14
	p.scale_amount_max = 0.34

	var mesh := SphereMesh.new()
	mesh.radius = 0.18
	mesh.height = 0.36
	mesh.radial_segments = 6
	mesh.rings = 4
	p.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = SURFACE_COLORS["asphalt"]
	p.material_override = mat

	parent.add_child(p)
	return p

static func update_wheel_particles(p: CPUParticles3D, should_emit: bool, surface_type: String) -> void:
	if p == null or not is_instance_valid(p):
		return
	p.emitting = should_emit
	if should_emit and p.material_override is StandardMaterial3D:
		(p.material_override as StandardMaterial3D).albedo_color = SURFACE_COLORS.get(surface_type, SURFACE_COLORS["dirt"])
