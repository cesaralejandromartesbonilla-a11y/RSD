# 🌱 Hoja de Ruta Semilla: Agua F2–F4 y Pulido Arcade A4

> **Estado:** Semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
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
- Consumir los campos **ya serializados** en `WaterProfile` (`drag_linear`, `drag_quadratic`, `current_velocity`).
- Reemplazar el arrastre lineal fijo de `DriveController` por una fórmula parametrizada desde `WaterProfile` (resistencia longitudinal vs lateral para que los botes giren limpio).
- Exponer controles de corriente/arrastre opcionales en el editor (`WaterTool` / panel flotante de agua).
- **Test físico:** embarcación sin empuje derivada por `current_velocity` y frenada de forma predecible al entrar a `30 m/s`.

### 🔹 Bloque B — Agua F3: Oleaje Dinámico Opcional
- Activar `_wave_offset(world_pos)` y `_surface_normal_at(world_pos)` cuando `profile.waves_enabled = true` (seno direccional + ruido suave).
- Sincronizar visualmente el vértice de `WaterSurfaceMesh` (shader o malla subdividida en modo `AREA`/`BASIN`) con la misma fórmula matemática que consulta `query_at()`.
- Mantener `waves_enabled = false` por defecto para no romper mapas ni tests existentes.

### 🔹 Bloque C — Agua F4: Presentación, Estelas y Peligro
- Splash de entrada al agua (`CPUParticles3D` + audio procedural) cuando el vehículo cruza `depth: <=0 → >0`.
- Estela de espuma trasera vinculada a `PART_WATER_TURBINE (401)` y `PART_OUTBOARD_MOTOR (402)` cuando `submerged == true`.
- Respetar `profile.is_dangerous` (aviso en HUD / daño o reinicio al spawn en zonas peligrosas).
- Opcional: animación visual de giro de las 3 aspas de `401` y `402` proporcional a `throttle`.

### 🔹 Bloque D — Arcade A4: *Game Feel*, Derrape y Coherencia Aero
- Audio de derrape/neumático vinculado a `ArcadeDriveBackend.is_drifting` y tipo de superficie (`asphalt`, `dirt`, `mud`, `gravel`).
- Marcas de goma/tierra persistentes breves (`decals` o cinta de `SurfaceTool`).
- Panel de ajustes rápidos de *game feel* en menú (sensibilidad de dirección, control aéreo, rigidez de suspensión).
- Bonus suave de engranajes conectados en Arcade (aceleración vs velocidad punta) **sin volver a desconectar ruedas**.
- Revisar coherencia entre aerodinámica por bloque (`388..390`) y aerodinámica global (`FluidStats`).

---

## 3. Preguntas Abiertas antes de Implementar
1. ¿Priorizamos **Agua F2+F4 (corriente + estela + hélice giratoria)** antes del oleaje F3?
2. En Arcade A4, ¿los ajustes de *game feel* van en `user://settings.cfg` junto a `physics.mode`?
3. ¿Queremos que el motor fuera de borda (`402`) gire también cuando el usuario cablea un puerto `steer` personalizado o siempre responda a `A/D`?

---

## 4. Arranque Rápido

```powershell
git checkout main
git pull origin main
git checkout -b feature/water-f2-f4-and-arcade-a4
powershell -ExecutionPolicy Bypass -File tests/run_all_tests.ps1
```
