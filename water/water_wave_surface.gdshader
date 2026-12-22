// water_wave_surface.gdshader — Superficie ondulada del agua (Agua F3).
//
// Réplica EXACTA de `water/water_waves.gd`:
//   h(p,t) = A · [0.72·sin(k₁·d₁·p − ω₁·t) + 0.28·sin(k₂·d₂·p − ω₂·t + 1.7)]
// con d₂ perpendicular a d₁, k₂ = k₁/0.62 y ω₂ = k₂·speed·1.35.
//
// El uniform `wave_time` lo escribe `WaterVolume` cada frame con el MISMO
// contador que alimenta `query_at()`, para que la física y lo que se ve no se
// desincronicen. Si `wave_height` es 0 el shader degenera en superficie plana.

shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

uniform float wave_height = 0.35;
uniform float wave_length = 12.0;
uniform float wave_speed = 1.2;
uniform float wave_time = 0.0;
uniform vec2 wave_direction = vec2(1.0, 0.0);
uniform vec4 water_color : source_color = vec4(0.10, 0.46, 0.80, 0.50);
uniform float water_roughness = 0.10;

const float TAU_W = 6.28318530718;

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
    VERTEX.y += wave_h(world.xz);

    // Normal por diferencias finitas de la MISMA h (coincide con water_waves.gd).
    float eps = max(wave_length * 0.02, 0.05);
    float hx = wave_h(world.xz + vec2(eps, 0.0)) - wave_h(world.xz - vec2(eps, 0.0));
    float hz = wave_h(world.xz + vec2(0.0, eps)) - wave_h(world.xz - vec2(0.0, eps));
    vec3 n_world = normalize(vec3(-hx / (2.0 * eps), 1.0, -hz / (2.0 * eps)));
    // NORMAL llega en espacio de modelo; la matriz de modelo es ortonormal
    // (sin escala), así que la inversa es la traspuesta.
    NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * n_world);
}

void fragment() {
    ALBEDO = water_color.rgb;
    ALPHA = water_color.a;
    ROUGHNESS = water_roughness;
    METALLIC = 0.08;
}