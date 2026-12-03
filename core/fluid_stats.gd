## fluid_stats.gd
## Contenedor de estadísticas precalculadas de física de fluidos (Aerodinámica y Flotabilidad).
## Diseñado para el Pipeline de Precálculo y Optimización (Sección 4 de docs/screwdriver-mvp-diseno.md).
## Permite a DriveController aplicar fuerzas aerodinámicas y de flotabilidad
## en O(1) tiempo constante por frame sin raycasts en tiempo de física.

class_name FluidStats
extends RefCounted

# ─── Aerodinámica ─────────────────────────────────────────────────────────────
var frontal_area: float = 0.0                  ## Área frontal proyectada efectiva en m²
var drag_coefficient: float = 0.65              ## Coeficiente de arrastre aerodinámico (Cd)
var downforce_coefficient: float = 0.0         ## Coeficiente de carga vertical aerodinámica (Cl)
var center_of_pressure: Vector3 = Vector3.ZERO ## Centro de presión aerodinámica en espacio local

# ─── Hidrodinámica y Flotabilidad ─────────────────────────────────────────────
var displaced_volume: float = 0.0              ## Volumen total impermeable desplazado en m³
var water_drag_coefficient: float = 1.2        ## Coeficiente de arrastre en agua
var buoyancy_center: Vector3 = Vector3.ZERO    ## Centro de flotabilidad en espacio local
var total_mass: float = 0.0                    ## Masa total del vehículo (kg)
var is_floating: bool = false                  ## True si la fuerza de flotación supera el peso
var waterline_y: float = 0.0                   ## Cota Y local donde el peso equilibra el empuje

const AIR_DENSITY: float = 1.225               ## Densidad estándar del aire (kg/m³)
const WATER_DENSITY: float = 1000.0            ## Densidad del agua dulce (kg/m³)
const GRAVITY: float = 9.8                     ## Aceleración de gravedad (m/s²)

## Calcula las fuerzas aerodinámicas instantáneas a partir de la velocidad local del chasis.
## Retorna Dictionary con:
##   "drag_force": Vector3 (fuerza opuesta al avance)
##   "downforce": Vector3 (fuerza vertical hacia abajo)
##   "aerodynamic_drag_newtons": float (magnitud escalar del arrastre en N)
##   "downforce_newtons": float (magnitud escalar de la carga vertical en N)
func compute_aero_forces(velocity_local: Vector3, custom_air_density: float = AIR_DENSITY) -> Dictionary:
	var speed_sq: float = velocity_local.length_squared()
	var speed: float = sqrt(speed_sq)
	if speed < 0.1 or frontal_area <= 0.0:
		return {
			"drag_force": Vector3.ZERO,
			"downforce": Vector3.ZERO,
			"aerodynamic_drag_newtons": 0.0,
			"downforce_newtons": 0.0
		}

	# F_drag = -0.5 * rho * Cd * A * v * |v|
	var drag_mag: float = 0.5 * custom_air_density * drag_coefficient * frontal_area * speed_sq
	var drag_dir: Vector3 = -velocity_local.normalized()
	var drag_vec: Vector3 = drag_dir * drag_mag

	# Carga vertical (Downforce): generada predominantemente por la velocidad en eje Z
	# F_down = -0.5 * rho * Cl * A * v_z² (hacia -Y local)
	var fwd_speed_sq: float = velocity_local.z * velocity_local.z
	var downforce_mag: float = 0.5 * custom_air_density * downforce_coefficient * frontal_area * fwd_speed_sq
	var downforce_vec: Vector3 = Vector3.DOWN * downforce_mag

	return {
		"drag_force": drag_vec,
		"downforce": downforce_vec,
		"aerodynamic_drag_newtons": drag_mag,
		"downforce_newtons": downforce_mag
	}

## Calcula la fuerza de flotabilidad estática de Arquímedes si el vehículo ingresa a agua.
func compute_buoyancy(submerged_fraction: float) -> Vector3:
	var clamped_frac: float = clampf(submerged_fraction, 0.0, 1.0)
	var buoyancy_force_n: float = WATER_DENSITY * (displaced_volume * clamped_frac) * GRAVITY
	return Vector3.UP * buoyancy_force_n

## Resumen legible para HUD y telemetría
func get_summary() -> String:
	return "💨 Cd: %.2f | A: %.2f m² | Cl: %.2f | Flota: %s" % [
		drag_coefficient,
		frontal_area,
		downforce_coefficient,
		"Sí" if is_floating else "No"
	]
