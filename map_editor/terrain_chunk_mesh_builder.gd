#==============================================================================
# Archivo: res://map_editor/terrain_chunk_mesh_builder.gd
# Descripción: Constructor de mallas ArrayMesh y shader espacial por pendiente
#              para chunks individuales de terreno 64x64m.
#==============================================================================
class_name TerrainChunkMeshBuilder
extends RefCounted

static func build_chunk_mesh(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	origin_x: float,
	origin_z: float,
	grid_res: int
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for iz in range(grid_res - 1):
		for ix in range(grid_res - 1):
			var i00 := iz * grid_res + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * grid_res + ix
			var i11 := i01 + 1

			var uv00 := Vector2((origin_x + verts[i00].x) * 0.05, (origin_z + verts[i00].z) * 0.05)
			var uv10 := Vector2((origin_x + verts[i10].x) * 0.05, (origin_z + verts[i10].z) * 0.05)
			var uv01 := Vector2((origin_x + verts[i01].x) * 0.05, (origin_z + verts[i01].z) * 0.05)
			var uv11 := Vector2((origin_x + verts[i11].x) * 0.05, (origin_z + verts[i11].z) * 0.05)

			# Triángulo 1: i00 -> i10 -> i11 (CW frontal en Godot)
			st.set_normal(normals[i00]); st.set_uv(uv00); st.add_vertex(verts[i00])
			st.set_normal(normals[i10]); st.set_uv(uv10); st.add_vertex(verts[i10])
			st.set_normal(normals[i11]); st.set_uv(uv11); st.add_vertex(verts[i11])

			# Triángulo 2: i00 -> i11 -> i01 (CW frontal en Godot)
			st.set_normal(normals[i00]); st.set_uv(uv00); st.add_vertex(verts[i00])
			st.set_normal(normals[i11]); st.set_uv(uv11); st.add_vertex(verts[i11])
			st.set_normal(normals[i01]); st.set_uv(uv01); st.add_vertex(verts[i01])

	return st.commit()

static func create_terrain_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_back;

varying vec3 v_world_normal;
varying vec3 v_world_pos;

void vertex() {
    v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
    v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec3 grass = vec3(0.24, 0.44, 0.19);
    vec3 dirt  = vec3(0.45, 0.35, 0.24);
    vec3 rock  = vec3(0.38, 0.38, 0.40);

    float slope = v_world_normal.y;
    vec3 col = mix(rock, dirt, smoothstep(0.62, 0.78, slope));
    col = mix(col, grass, smoothstep(0.80, 0.92, slope));

    // Patrón sutil de micro-grilla para sensación de velocidad
    float checker = mod(floor(v_world_pos.x * 0.25) + floor(v_world_pos.z * 0.25), 2.0);
    col *= mix(0.95, 1.04, checker);

    ALBEDO = col;
    ROUGHNESS = 0.92;
    METALLIC = 0.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat
