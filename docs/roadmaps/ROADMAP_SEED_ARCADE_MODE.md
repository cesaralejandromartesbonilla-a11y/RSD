# 🌱 Hoja de Ruta: Saneamiento Arquitectónico y Modo Arcade (Referencia: *Trailmakers*)

> **Estado:** **MVP Arcade (Fases A1, A2 y A3) COMPLETADO y fusionado en `main` (`0c4c1d8`).**  
> **Punto de partida actual en `main`:** `0c4c1d8` *(Rama de trabajo activa: `feature/arcade-a2-visual-polish` @ `16de686`)*.  
> **Motor físico fijado en `project.godot`:** **Jolt Physics** (`3d/physics_engine="Jolt Physics"`).  
> **Documentos clave:**
> - Contrato de interpretación de bloques: [`SIM_VS_ARCADE_CONTRACT.md`](SIM_VS_ARCADE_CONTRACT.md)
> - Guía de comprensión y continuación: [`ARCADE_MODE_HANDOFF.md`](../reports/ARCADE_MODE_HANDOFF.md)
> - Problema físico de tracción/tick en Simulación: [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md)

---

## 1. Resumen de Estado Actual

| Bloque | Estado | Commit en `main` | Resultado principal |
| :--- | :--- | :--- | :--- |
| **Objetivo 1 — Fase S1** (Higiene, Jolt, tests) | ✅ Completado | `229780b` | Jolt fijado; `tests/physical/test_*.gd` integrados en `tests/run_all_tests.ps1`; Ronda 6 aislada en `stash@{0}`. |
| **Objetivo 1 — Fase S2** (`driving/`, `scenes/`, `building/`) | ✅ Completado | `229780b` | Contrato `DriveBackend` + despiece de `drive_controller.gd`, `vehicle_spawner.gd`, `scene_setup.gd` y `build_mode.gd`. |
| **Objetivo 1 — Fase S2** (`core/`, `ui/`) | ✅ Completado | `28e551d` | Despiece de `part_mesh_factory.gd`, `vehicle_graph.gd` y `hud_build.gd`. |
| **Objetivo 1 — Fase S2** (`map_editor/` ola 1) | ✅ Completado | `fc77b14` | Extracción de cola táctil, paneles flotantes, malla V3 y E/S vial. |
| **Objetivo 2 — Fase A1** (`ArcadeDriveBackend` + Pool Global) | ✅ Completado | `f4b8271` | Cuerpo único + raycast `k·x-c·v`, `arcade_force_scale = 28.0`, pool global de motores, soporte 4WS. |
| **Objetivo 2 — Fase A2** (Paridad Visual y *Game Feel*) | ✅ Completado | `16de686` / `0c4c1d8` | Partículas `CPUParticles3D` por superficie, giro de cardán, telemetría `is_drifting` / `is_airborne`. |
| **Objetivo 2 — Fase A3** (Persistencia y Comparativa) | ✅ Completado | `16de686` / `0c4c1d8` | `UserPreferences` (`user://settings.cfg`) + `test_sim_vs_arcade_comparison.gd` (20–83 m/s, barro, rampa). |

---

## 2. Objetivo 1 — Saneamiento (Pendientes Opcionales)

Lo prioritario ya está integrado y en verde. Quedan como deuda técnica no bloqueante:
- [ ] Segunda ola de despiece en `map_editor/` (`terrain_build_mode.gd` 993, `hud_terrain_build.gd` 867, `road_v3_builder.gd` 557, `road_network_tool.gd` 596, `road_bridge_builder.gd` 481, `voxel_terrain_manager.gd` 478).
- [ ] Reducir wrappers residuales en `core/part_mesh_factory.gd` (583), `core/vehicle_graph.gd` (697), `ui/hud_build.gd` (740) y `building/build_mode.gd` (551) cuando se refactoricen sus consumidores/tests.
- [ ] Separar escenas del Menú Principal (**Opción B**: `scenes/main_menu.tscn`) solo si se decide abandonar la Opción A actual.

---

## 3. Objetivo 2 — Modo Arcade (Completado MVP + Siguientes Fases)

### Completado (A1–A3)
- [x] `driving/backends/drive_backend.gd` (contrato base) y `sim_drive_backend.gd`.
- [x] `driving/backends/arcade_drive_backend.gd` (raycast `k·x-c·v`, agarre lateral/longitudinal, anti-rebote `_was_grounded`, control aéreo ligero y auto-enderezado).
- [x] `driving/backends/arcade_drift_fx.gd` (`CPUParticles3D` por rueda coloreadas por superficie).
- [x] `driving/spawner/spawner_arcade_builder.gd` (pool global de motores, despeje para ruedas S/M, fricción baja en vientre, audio/cadenas/combustible/aero).
- [x] `core/user_preferences.gd` + selector persistente en `ui/main_menu.gd` y `scenes/scene_setup.gd`.
- [x] Suites empíricas: `tests/physical/test_arcade_mode_trailmakers.gd` y `tests/physical/test_sim_vs_arcade_comparison.gd`.

### Próximas Fases Sugeridas (A4+)
- [ ] **Fase A4 — Pulido de *Game Feel* y Audio:**
  - Inclinación visual sutil de carrocería (*body roll/pitch*) adicional o calibración fina de suspensión/velocidad punta por tipo de motor y relación de engranajes.
  - Sonido de derrape/neumático al activar `is_drifting` y marcas de neumático (*decals* o cinta).
  - Ajuste opcional en `MainMenu` / pausa para cambiar sensibilidad de dirección o fuerza de control aéreo.
- [ ] **Fase A5 — Mecánicas Avanzadas en Arcade (Opcional):**
  - Evaluar si los **pistones lineales** (`92, 139, 140`) o el **puente de datos** (`376`) se habilitan en Arcade o siguen exclusivos de Simulación.
  - Soporte de **re-entrada de transmisión por relación** (bonus de aceleración vs velocidad punta según engranajes conectados, sin desconectar ruedas).
- [ ] **Fase A6 — Separación del Fix de Simulación (Rama aparte):**
  - Aislar y corregir el *tick* en ruedas direccionales de `SimDriveBackend.apply_steering()` y retomar las hipótesis de `stash@{0}` (`round6-experimental-driving-flags`).

---

## 4. Guía Rápida para Retomar en Otro Chat

Consulta [`ARCADE_MODE_HANDOFF.md`](../reports/ARCADE_MODE_HANDOFF.md) para el mapa de arquitectura, métricas verificadas y casos de prueba.

**Prompt sugerido para continuar:**
> *"Lee `docs/reports/ARCADE_MODE_HANDOFF.md` y `docs/roadmaps/ROADMAP_SEED_ARCADE_MODE.md`. Partimos desde `main` (`0c4c1d8`). Continuemos con la Fase A4 del Modo Arcade (pulido de game feel/audio de derrape) o con [tu objetivo]."*
