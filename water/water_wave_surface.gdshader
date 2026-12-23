// water_wave_surface.gdshader — Superficie ondulada y corriente visible (Agua F2/F3).
//
// Réplica EXACTA de `water/water_waves.gd`:
//   h(p,t) = A · [0.72·sin(k₁·d₁·p − ω₁·t) + 0.28·sin(k₂·d₂·p − ω₂·t + 1.7)]
// con d₂ perpendicular a d₁, k₂ = k₁/0.62 y ω₂ = k₂·speed·1.35.
//
// El uniform `wave_time` lo escribe `WaterVolume` cada frame con el MISMO
// contador que alimenta `query_at()`, para que la física y lo que se ve no se
// desincronicen. Si `wave_height` es 0 el shader degenera en superficie plana
// pero mantiene las líneas de corriente animadas cuando `current_flow != 0`.

shader_type spatial;
render_mode cull_disabled, blend_mix, specular_schlick_ggx;

uniform float wave_height = 0.55;
uniform float wave_length = 12.0;
uniform float wave_speed = 1.2;
uniform float wave_time = 0.0;
uniform vec2 wave_direction = vec2(1.0, 0.0);
uniform vec2 current_flow = vec2(0.0, 0.0);
uniform vec4 water_color : source_color = vec4(0.10, 0.46, 0.80, 0.62);
uniform float water_roughness = 0.14;

const float TAU_W = 6.28318530718;

varying float v_wave_h;
varying vec2 v_world_xz;

float wave_h(vec2 p) {
    vec2 d1 = wave_direction;
    if (dot(d1, d1) < 0.000001) {
        d1 = vec2(1.0, 0.0);
    }
    d1 = normalize(d1);
    vec2 d2 = vec2(-d1.y, d1.x);

    float k1 = TAU_W / max(wave_length, 0.01);
    float k2 = k1 / 0.62;
    float w1 = k1 * wave_speed;
    float w2 = k2 * wave_speed * 1.35;

    float primary = sin(k1 * dot(d1, p) - w1 * wave_time);
    float secondary = sin(k2 * dot(d2, p) - w2 * wave_time + 1.7);
    return max(wave_height, 0.0) * (0.72 * primary + 0.28 * secondary);
}

void vertex() {
    vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float h = wave_h(world.xz);
    VERTEX.y += h;
    v_wave_h = h;
    v_world_xz = world.xz;

    // Normal por diferencias finitas de la MISMA h (coincide con water_waves.gd).
    float eps = max(wave_length * 0.02, 0.05);
    float hx = wave_h(world.xz + vec2(eps, 0.0)) - wave_h(world.xz - vec2(eps, 0.0));
    float hz = wave_h(world.xz + vec2(0.0, eps)) - wave_h(world.xz - vec2(0.0, eps));
    vec3 n_world = normalize(vec3(-hx / (2.0 * eps), 1.0, -hz / (2.0 * eps)));
    NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * n_world);
}

void fragment() {
    vec3 deep_col = water_color.rgb * 0.55;
    vec3 crest_col = vec3(0.24, 0.78, 0.94);
    vec3 foam_col = vec3(0.92, 0.97, 1.0);

    // Contraste entre senos (oscuro) y crestas (turquesa + espuma)
    float h_norm = (wave_height > 0.01) ? clamp((v_wave_h / wave_height) * 0.5 + 0.5, 0.0, 1.0) : 0.5;
    vec3 col = mix(deep_col, crest_col, smoothstep(0.15, 0.90, h_norm));
    float crest_foam = (wave_height > 0.01) ? smoothstep(0.76, 0.98, h_norm) * 0.62 : 0.0;

    // Micro-ondas animadas de superficie para dar vida incluso con vista cenital
    vec2 flow_dir = current_flow;
    float flow_spd = length(flow_dir);
    vec2 uv_p = v_world_xz;
    if (flow_spd > 0.05) {
        vec2 fd = flow_dir / flow_spd;
        vec2 fp = vec2(-fd.y, fd.x);
        float along = dot(uv_p, fd) - wave_time * max(flow_spd, 0.8) * 1.4;
        float across = dot(uv_p, fp);
        // Franjas de espuma / vetas de corriente moviéndose en el sentido del flujo
        float streak = sin(along * 0.95 + sin(across * 0.6) * 1.2) * 0.5 + 0.5;
        float lanes = sin(across * 1.55) * 0.5 + 0.5;
        float flow_foam = smoothstep(0.68, 0.96, streak) * smoothstep(0.35, 0.90, lanes) * clamp(flow_spd / 2.5, 0.35, 0.85);
        crest_foam = max(crest_foam, flow_foam * 0.65);
    } else {
        float rip1 = sin(uv_p.x * 1.3 + wave_time * 1.4 + sin(uv_p.y * 0.9) * 0.8);
        float rip2 = sin(uv_p.y * 1.7 - wave_time * 1.1 + cos(uv_p.x * 0.8) * 0.8);
        float shimmer = smoothstep(0.65, 1.0, (rip1 + rip2) * 0.5) * 0.18;
        col = mix(col, crest_col, shimmer);
    }

    // Fresnel simple para que el agua refleje más en ángulo rasante
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
    col = mix(col, vec3(0.55, 0.85, 0.98), fresnel * 0.35);
    col = mix(col, foam_col, crest_foam);

    ALBEDO = col;
    ALPHA = clamp(mix(water_color.a, 0.88, crest_foam * 0.8 + fresnel * 0.35), 0.35, 0.92);
    ROUGHNESS = mix(water_roughness, 0.45, crest_foam);
    METALLIC = 0.08;
    SPECULAR = 0.65;
}
