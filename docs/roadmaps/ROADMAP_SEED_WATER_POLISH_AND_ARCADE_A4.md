# 🌱 Hoja de Ruta Semilla: Agua F2–F4 y Pulido Arcade A4

> **Estado:** Semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Avance:** Bloques A (Agua F2), B (Agua F3), C (Agua F4) y D (Arcade A4) implementados en la rama; ver tests dedicados.  
> **Punto de partida:** `main` @ `0b21e88` (`2026-12-21`).  
> **Rama sugerida:** `feature/water-f2-f4-and-arcade-a4` (creada desde `main`).  
> **Referencias:**
> - [`MASTER_CHRONOLOGICAL_ROADMAP.md`](../master/MASTER_CHRONOLOGICAL_ROADMAP.md)
> - [`02_TERRAIN_ROADS_AND_WATER_SYSTEM.md`](../master/02_TERRAIN_ROADS_AND_WATER_SYSTEM.md)
> - [`04_ARCADE_TRAILMAKERS_AND_FORWARD_PLAN.md`](../master/04_ARCADE_TRAILMAKERS_AND_FORWARD_PLAN.md)
> - [`ROADMAP_SEED_WATER_SYSTEM.md`](ROADMAP_SEED_WATER_SYSTEM.md)

---

## 1. Objetivo de la Rama

Evolucionar los dos sistemas más recientes y jugables del proyecto:
1. **Sistema de Agua (F2–F4):** Pasar del volumen jugable con flotabilidad base y bloques náuticos (`400..402`) a agua con **corriente/arrastre calibrado**, **oleaje opcional** y **retroalimentación visual/sonora (splash y estela)**.
2. **Modo Arcade (Fase A4):** Elevar el *game feel* de conducción en `ArcadeDriveBackend` sin romper la paridad con `SimDriveBackend` ni el contrato [`SIM_VS_ARCADE_CONTRACT.md`](SIM_VS_ARCADE_CONTRACT.md).

---

## 2. Bloques Propuestos

### 🔹 Bloque A — Agua F2: Arrastre y Corriente (`water_volume.gd` + `drive_controller.gd`)
- ✅ Consumir los campos **ya serializados** en `WaterProfile` (`drag_linear`, `drag_quadratic`, `current_velocity`).
- ✅ Reemplazar el arrastre lineal fijo de `DriveController` por una fórmula parametrizada desde `WaterProfile` (resistencia longitudinal vs lateral para que los botes giren limpio). Implementado en `water/water_forces.gd`.
- ✅ Exponer controles de corriente/arrastre opcionales en el editor (`WaterTool`): `[C]` cicla corriente, `[V]` cicla viscosidad.
- ✅ **Test físico:** `tests/physical/test_water_f2_drag.gd` — deriva a `current_velocity`, frenada monótona desde `30 m/s`, lateral > longitudinal y roundtrip de perfiles.

### 🔹 Bloque B — Agua F3: Oleaje Dinámico Opcional
- ✅ Activar `_wave_offset(world_pos)` y `_surface_normal_at(world_pos)` cuando `profile.waves_enabled = true` (dos senos direccionales en `water/water_waves.gd`).
- ✅ Sincronizar visualmente la superficie de `WaterSurfaceMesh` con `water/water_wave_surface.gdshader` usando el MISMO `wave_time` que consulta `query_at()` (AREA subdividida; BASIN con su rejilla horneada).
- ✅ Mantener `waves_enabled = false` por defecto para no romper mapas ni tests existentes.
- ✅ Editor: `[O]` alterna el oleaje del volumen bajo el cursor.
- ✅ Test: `tests/physical/test_water_f3_waves.gd`.
- ⏳ Opcional pendiente: corriente orbital horizontal de la ola.

### 🔹 Bloque C — Agua F4: Presentación, Estelas y Peligro
- ✅ Splash de entrada al agua (`WaterSplashFx`: `CPUParticles3D` + audio PCM procedural) cuando el vehículo cruza `depth: <=0 → >0`.
- ✅ Estela de espuma trasera (`WaterWakeFx`) vinculada a `PART_WATER_TURBINE (401)` y `PART_OUTBOARD_MOTOR (402)` cuando `submerged == true`.
- ✅ Respetar `profile.is_dangerous`: aviso `⚠️ PELIGRO` en el HUD y reinicio al spawn tras 1.5 s sumergido.
- ✅ Animación visual de giro de las 3 aspas de `401` y `402` proporcional a `throttle`.
- ✅ Test: `tests/physical/test_water_f4_presentation.gd`.

### 🔹 Bloque D — Arcade A4: *Game Feel*, Derrape y Coherencia Aero
- ✅ Audio de derrape/neumático (`ArcadeSkidAudio`, PCM procedural en bucle) vinculado a `is_drifting` y al tipo de superficie (`asphalt`, `dirt`, `mud`, `gravel`...).
- ✅ Marcas de goma/tierra breves (`ArcadeSkidMarks`, pool MultiMesh de 240 quads) con color por superficie y espaciado por rueda.
- ✅ Panel de ajustes rápidos de *game feel* en el menú principal (dirección, control aéreo, suspensión) persistido en `user://settings.cfg` bajo `[game_feel]`.
- ✅ Bonus suave de engranajes conectados en Arcade (`apply_power_bonus`: punta ×ratio^0.35, par ×ratio^-0.25) sin volver a desconectar ruedas.
- ✅ Coherencia aero: el spoiler (`390`) aplica su downforce/drag sólo en su provider (autoridad única); el validador lo cuenta con Cd/Cl 0. `388/389` son placas delgadas de control.
- ✅ Test: `tests/physical/test_arcade_a4_game_feel.gd` (45 comprobaciones).

---

## 3. Preguntas Abiertas antes de Implementar
1. ✅ **Resuelto:** se prioriza Agua F2 (arrastre/corriente) antes de F3/F4 y de Arcade A4; F2 ya está implementado en esta rama.
2. ✅ **Resuelto:** los ajustes de *game feel* van en `user://settings.cfg` bajo la sección `[game_feel]`, junto a `[physics]`. La UI vive en el menú principal.
3. ⏳ **Pendiente:** el motor fuera de borda (`402`) sigue respondiendo a `A/D`; no se ha añadido un puerto `steer` personalizado.

---

## 4. Arranque Rápido

```powershell
git checkout main
git pull origin main
git checkout -b feature/water-f2-f4-and-arcade-a4
powershell -ExecutionPolicy Bypass -File tests/run_all_tests.ps1
```
