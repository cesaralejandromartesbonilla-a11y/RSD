#==============================================================================
# Archivo: res://map_editor/road_mesh_builder.gd
# Descripción: Generador de malla procedural extruida 3D a lo largo de Curve3D.
#              (Sprint 7.3 - Etapa 7).
#              Genera calzada 3D con espesor, arcenes, bordillos, mapeo UV continuo,
#              colisión física y cota de seguridad (Delta Y >= 0.04m) para cero Z-fighting.
#==============================================================================
class_name RoadMeshBuilder
extends RefCounted

## --- Constantes Nominales del Perfil Transversal ---

const DEFAULT_ROAD_WIDTH: float = 6.0         ## 2 carriles de 3.0m
const DEFAULT_SHOULDER_WIDTH: float = 1.0     ## Arcenes de grava de 1.0m
const DEFAULT_CURB_WIDTH: float = 0.25        ## Bordillo exterior de 0.25m
const DEFAULT_CURB_HEIGHT: float = 0.12       ## Altura de bordillo (0.12m)
const DEFAULT_ROAD_THICKNESS: float = 0.15    ## Espesor de capa asfáltica (0.15m)
const SAFETY_ELEVATION: float = 0.04          ## Elevación mínima de seguridad (Cero Z-fighting)
const DEFAULT_STEP_INTERVAL: float = 2.0      ## Distancia de muestreo longitudinal (m)
const DEFAULT_UV_SCALE_V: float = 0.25        ## Escala de repetición de texturas UV

## --- Métodos Principales ---

## Genera un Node3D completo que contiene MeshInstance3D y StaticBody3D con colisión.
static func build_road_node(curve: Curve3D, config: Dictionary = {}) -> Node3D:
	var container := Node3D.new()
	container.name = "RoadMeshNetwork"

	var mesh := build_road_mesh(curve, config)
	if mesh == null:
		return container

	var mi := MeshInstance3D.new()
	mi.name = "RoadMeshInstance"
	mi.mesh = mesh
	mi.material_override = get_material_for_config(config)
	container.add_child(mi)

	var with_collision: bool = config.get("generate_collision", true)
	if with_collision:
		var sb := StaticBody3D.new()
		sb.name = "RoadStaticBody"
		sb.add_to_group("road")
		sb.set_meta("surface_type", config.get("surface_type", "asphalt"))
		sb.set_meta("friction", config.get("friction", 1.05))

		var col_shape := ConcavePolygonShape3D.new()
		col_shape.set_faces(mesh.get_faces())

		var col_node := CollisionShape3D.new()
		col_node.name = "RoadCollisionShape"
		col_node.shape = col_shape
		sb.add_child(col_node)
		container.add_child(sb)

	return container

## Construye la ArrayMesh extruyendo el perfil transversal 3D a lo largo de la spline Curve3D.
static func build_road_mesh(curve: Curve3D, config: Dictionary = {}) -> ArrayMesh:
	if curve == null or curve.get_baked_length() < 1.0:
		return null

	var total_len := curve.get_baked_length()
	var step_interval: float = config.get("step_interval", DEFAULT_STEP_INTERVAL)
	var closed_loop: bool = config.get("closed_loop", false)
	var uv_scale_v: float = config.get("uv_scale_v", DEFAULT_UV_SCALE_V)

	# 1. Definir los puntos del perfil transversal 2D (ancho X, altura Y, coordenada U)
	var profile := get_cross_section_profile(config)
	var num_prof_pts := profile.size()

	# 2. Muestrear los anillos de transformación a lo largo de la curva
	var num_slices := maxi(2, int(ceil(total_len / step_interval)))
	var slice_step := total_len / float(num_slices)
	var rings_to_generate := num_slices + (0 if closed_loop else 1)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Matriz de vértices generados: [ring_idx][profile_idx]
	var ring_vertices: Array = []

	for r in range(rings_to_generate):
		var dist := float(r) * slice_step
		if dist > total_len:
			dist = total_len

		# Muestrear posición, vector forward y roll (tilt) desde la Curve3D
		var t := curve.sample_baked_with_rotation(dist, true, true)
		var fwd := -t.basis.z.normalized()
		var up := t.basis.y.normalized()
		var right := up.cross(fwd).normalized()

		var v_coord := dist * uv_scale_v
		var current_ring: Array[Vector3] = []

		for p_idx in range(num_prof_pts):
			var p_info: Dictionary = profile[p_idx]
			var lx: float = p_info["x"]
			var ly: float = p_info["y"]
			var u_coord: float = p_info["u"]

			# Transformación tridimensional con peralte dinámico
			var world_pos := t.origin + right * lx + up * ly
			current_ring.append(world_pos)

		ring_vertices.append({"positions": current_ring, "v_coord": v_coord})

	# 3. Ensamblado de quads triangulados entre anillos adyacentes
	var ring_count := ring_vertices.size()
	for r in range(ring_count - 1 if not closed_loop else ring_count):
		var next_r := (r + 1) % ring_count
		var ring_a: Dictionary = ring_vertices[r]
		var ring_b: Dictionary = ring_vertices[next_r]

		var pts_a: Array = ring_a["positions"]
		var pts_b: Array = ring_b["positions"]
		var v_a: float = ring_a["v_coord"]
		var v_b: float = ring_b["v_coord"]
		if closed_loop and next_r == 0:
			v_b = float(ring_count) * slice_step * uv_scale_v

		for p in range(num_prof_pts - 1):
			var u_curr: float = profile[p]["u"]
			var u_next: float = profile[p + 1]["u"]

			var v0 := pts_a[p] as Vector3
			var v1 := pts_a[p + 1] as Vector3
			var v2 := pts_b[p + 1] as Vector3
			var v3 := pts_b[p] as Vector3

			# Triángulo 1: v0 -> v1 -> v2
			st.set_uv(Vector2(u_curr, v_a))
			st.add_vertex(v0)
			st.set_uv(Vector2(u_next, v_a))
			st.add_vertex(v1)
			st.set_uv(Vector2(u_next, v_b))
			st.add_vertex(v2)

			# Triángulo 2: v0 -> v2 -> v3
			st.set_uv(Vector2(u_curr, v_a))
			st.add_vertex(v0)
			st.set_uv(Vector2(u_next, v_b))
			st.add_vertex(v2)
			st.set_uv(Vector2(u_curr, v_b))
			st.add_vertex(v3)

	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## Retorna la lista ordenada de vértices 2D que componen la sección transversal.
static func get_cross_section_profile(config: Dictionary) -> Array[Dictionary]:
	var w_lane: float = config.get("road_width", DEFAULT_ROAD_WIDTH) * 0.5
	var w_sh: float = config.get("shoulder_width", DEFAULT_SHOULDER_WIDTH)
	var w_curb: float = config.get("curb_width", DEFAULT_CURB_WIDTH)
	var h_base: float = config.get("safety_elevation", SAFETY_ELEVATION)
	var h_road: float = h_base + config.get("road_thickness", DEFAULT_ROAD_THICKNESS)
	var has_curbs: bool = bool(config.get("has_curbs", true))
	var h_curb: float = (h_road + config.get("curb_height", DEFAULT_CURB_HEIGHT)) if has_curbs else (h_road - 0.03)
	var h_center: float = h_road + config.get("cross_fall", 0.015)

	var x_outer := w_lane + w_sh + w_curb
	var x_sh := w_lane + w_sh
	var x_lane := w_lane

	return [
		# 0: Pie exterior izquierdo (anclaje al terreno con cota de seguridad Y >= 0.04)
		{"x": -x_outer, "y": h_base, "u": 0.00},
		# 1: Cima exterior bordillo izquierdo
		{"x": -x_outer, "y": h_curb, "u": 0.05},
		# 2: Cima interior bordillo izquierdo
		{"x": -x_sh,    "y": h_curb, "u": 0.10},
		# 3: Arcén exterior izquierdo (caída suave 2%)
		{"x": -x_sh,    "y": h_road - 0.02, "u": 0.15},
		# 4: Borde de calzada asfáltica izquierda (línea blanca)
		{"x": -x_lane,  "y": h_road, "u": 0.20},
		# 5: Corona central (bombeo / línea discontinua)
		{"x": 0.0,      "y": h_center, "u": 0.50},
		# 6: Borde de calzada asfáltica derecha (línea blanca)
		{"x": x_lane,   "y": h_road, "u": 0.80},
		# 7: Arcén exterior derecho
		{"x": x_sh,     "y": h_road - 0.02, "u": 0.85},
		# 8: Cima interior bordillo derecho
		{"x": x_sh,     "y": h_curb, "u": 0.90},
		# 9: Cima exterior bordillo derecho
		{"x": x_outer,  "y": h_curb, "u": 0.95},
		# 10: Pie exterior derecho (anclaje al terreno)
		{"x": x_outer,  "y": h_base, "u": 1.00}
	]

## Crea el material shader procedimental de asfalto con marcas viales y bordillos.
static func get_default_road_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_back;

uniform vec4 asphalt_color : source_color = vec4(0.20, 0.20, 0.22, 1.0);
uniform vec4 shoulder_color : source_color = vec4(0.35, 0.32, 0.28, 1.0);
uniform vec4 line_color : source_color = vec4(0.95, 0.95, 0.95, 1.0);
uniform vec4 curb_color_a : source_color = vec4(0.90, 0.20, 0.20, 1.0);
uniform vec4 curb_color_b : source_color = vec4(0.95, 0.95, 0.95, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;

void fragment() {
    vec2 uv = UV;
    vec3 col = asphalt_color.rgb;

    // Arcenes de grava (U < 0.20 o U > 0.80)
    if (uv.x < 0.20 || uv.x > 0.80) {
        col = shoulder_color.rgb;
    }
    // Bordillos rojo/blanco (U < 0.10 o U > 0.90)
    if (uv.x < 0.10 || uv.x > 0.90) {
        float curb_pat = step(0.5, fract(uv.y * 1.0));
        col = mix(curb_color_a.rgb, curb_color_b.rgb, curb_pat);
    }
    // Línea continua blanca en los bordes de la calzada
    if ((uv.x >= 0.19 && uv.x <= 0.21) || (uv.x >= 0.79 && uv.x <= 0.81)) {
        col = line_color.rgb;
    }
    // Línea central discontinua
    if (uv.x >= 0.485 && uv.x <= 0.515) {
        float dash = step(0.35, fract(uv.y * 0.25));
        col = mix(col, line_color.rgb, dash);
    }

    ALBEDO = col;
    ROUGHNESS = roughness;
    METALLIC = 0.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat

static func get_material_for_config(config: Dictionary) -> ShaderMaterial:
	var mat := get_default_road_material()
	var is_dirt: bool = str(config.get("surface_type", "asphalt")) == "dirt"
	var has_curbs: bool = bool(config.get("has_curbs", true))
	if is_dirt:
		mat.set_shader_parameter("asphalt_color", Color(0.45, 0.33, 0.21))
		mat.set_shader_parameter("shoulder_color", Color(0.36, 0.27, 0.18))
		mat.set_shader_parameter("line_color", Color(0.48, 0.36, 0.24))
		mat.set_shader_parameter("roughness", 0.94)
	if is_dirt or not has_curbs:
		var sh_col := Color(0.36, 0.27, 0.18) if is_dirt else Color(0.35, 0.32, 0.28)
		mat.set_shader_parameter("curb_color_a", sh_col)
		mat.set_shader_parameter("curb_color_b", sh_col)
	return mat
