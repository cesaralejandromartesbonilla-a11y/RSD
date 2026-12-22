# Vol. 4 — Refactorización, Modo Arcade (*Trailmakers*), Bloques de Fuerza y Plan Futuro

> **Parte de:** [`MASTER_CHRONOLOGICAL_ROADMAP.md`](MASTER_CHRONOLOGICAL_ROADMAP.md)  
> **Fuentes consolidadas:** `ROADMAP_SEED_ARCADE_MODE.md`, `SIM_VS_ARCADE_CONTRACT.md`, `ARCADE_MODE_HANDOFF.md`, `TRAILMAKERS_RECON_REPORT.md`, `ROADMAP_PARALLEL_PARTITION.md`, `PROJECT_STATE_MAP.md`.

---

## 1. Menú Principal y Refactorización de Saneamiento (`7df176f`, `bebe9b6`)

- **Menú Principal — Opción A (`ui/main_menu.gd`):** Overlay modular con `GameState.MAIN_MENU` que separa **🚗 Taller de Vehículos** y **🗺️ Editor de Terreno y Vías**, añade acceso rápido **🏁 Probar en Pista**, selector **`Física: Simulación / Arcade`** (persistido en `user://settings.cfg` vía `core/user_preferences.gd`) y toggle de combustible. La **Opción B** (escenas independientes) queda documentada para una refactorización posterior.
- **Saneamiento modular:** Se extrajeron responsabilidades de `driving/`, `scenes/`, `building/`, `core/part_mesh_factory.gd`, `core/vehicle_graph.gd`, `ui/hud_build.gd` y `map_editor/`, introduciendo el contrato base `driving/backends/drive_backend.gd` (`32` líneas).

---

## 2. Modo Arcade Estilo *Trailmakers* (Fases A1–A3, `0c4c1d8`)

El jugador construye **un único plano `.rsd`**. Al conducir, `VehicleSpawner` elige backend:
- **`SimDriveBackend` (`155` líneas):** Cadenas `HingeJoint3D` / `Generic6DOFJoint3D`, requiere transmisión conectada, fatiga de engranajes (`gear_fatigue`), pistones y `DataBridge`.
- **`ArcadeDriveBackend` (`278` líneas) + `SpawnerArcadeBuilder`:** **Cuerpo rígido único (`RigidBody3D`, 0 joints)**, suspensión por *raycast* (`F = k·x - c·v`), anti-rebote (`_was_grounded`), vientre deslizante (`0.12`), pool global de potencia (`arcade_force_scale = 28.0`), control aéreo suave y partículas `ArcadeDriftFX`.
- **Resultados verificados:** En `20–83 m/s` mantiene estabilidad limpia (`min_y = +0.23 m`, `max_x ≤ 0.30 m`), en barro duplica avance frente a Sim (`6.68 m` vs `3.22 m`) y mueve planos reales (`01_Coche_Basico`, `mi_carrito_1`, `terreneitor`) y vehículos con motor aislado sin cadena mecánica.

---

## 3. Reconocimiento de *Trailmakers* y Bloques de Fuerza (Wave 0 + T1–T5)

- **Recon (`TRAILMAKERS_RECON_REPORT.md`):** `GameAssembly.dll` es IL2CPP nativo, pero `global-metadata.dat` y `blockdatabase` revelaron la arquitectura `WeldGroup` (cuerpo único — validando nuestro Arcade) y el catálogo de ~404 bloques. Se descartó invertir en decompilación Ghidra de bajo ROI y se priorizó **capacidad construible**.
- **Partición paralela (`ROADMAP_PARALLEL_PARTITION.md`):** Wave 0 congeló `ForceProvider` + `BlockRegistry` y reservó IDs `380..399` en 5 carpetas disjuntas:
  - **T1 Propulsión (`380..384`):** Jet, Gimbal, Cohete, Hélice, Thruster.
  - **T2 Sustentación (`385..387`):** Hover, Globo, Flotador (`WaterVolume`).
  - **T3 Aero (`388..390`):** Alerón, Deriva, Spoiler (corregido para que el drag siempre oponga el movimiento).
  - **T4 Control (`391..393`):** Giroscopio, Control aéreo, `PART_STEER_SQUEEZER`.
  - **T5 Lógica (`394..399`):** Sensores (Velocidad, Ángulo, Altitud) y puertas `AND`/`OR`/`NOT`.
- **Visuales y huellas:** 20 mallas procedurales (`core/meshes/force_blocks_meshes.gd`) y `footprint` real por bloque. Ampliado en `1ea60bc` con **Wave 2 Agua (`400..402`)**: Pontón `1×1`, Turbina y Motor Fuera de Borda (total **23** bloques de fuerza/lógica/náuticos).

---

## 4. Cierres Recientes (`946f706`) y Ruta por Delante

### Cerrado en `946f706` y `1ea60bc`
- **D2:** `get_steer_scale()` en `ForceProvider` cableado desde `DriveController` a ambos backends.
- **D5:** `project.godot` alineado a `"4.6"` (binario `4.6.stable.mono`).
- **Deuda 8:** `RoadNetworkIO.deserialize_roads()` tipado a `Array[Dictionary]` + guard `SCRIPT ERROR` / `Parse Error` en `tests/run_all_tests.ps1`.
- **Deuda 9:** Preview translúcido del agua convertido en volumen con paredes (`AREA`) + cuenca horneada (`BASIN`).
- **Fix Sim `A/D`:** Corregida inversión de dirección en `SimDriveBackend`.

### Backlog Abierto Priorizado
1. **Agua F2–F4:** Arrastre/corriente (`drag_linear`/`current_velocity`), oleaje dinámico, splash/espuma y peligro.
2. **Arcade A4+:** Audio de derrape vinculado a `is_drifting`, marcas de goma, ajustes de *game feel* y bonus suave de engranajes conectados.
3. **Menú Principal Opción B:** Escenas independientes (`main_menu.tscn`, taller, editor terreno, pista) para desacoplar aún más `SceneSetup`.
4. **Ronda 2 Terreno y Bloques:** Rocas/troncos, checkpoints, refinería fija (`ITEM_DUCT`), más variantes de combustible/agua/suspensiones y renovación PBR/ORM restante.
5. **Deuda abierta de `PROJECT_STATE_MAP`:** Coherencia aero por bloque vs global, ampliación de lógica/sensores más allá de `394..399` y baseline de rendimiento a alta velocidad.

---

## 5. Documentos Fuente de Este Volumen
- [`ROADMAP_SEED_ARCADE_MODE.md`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md)
- [`SIM_VS_ARCADE_CONTRACT.md`](../roadmaps/SIM_VS_ARCADE_CONTRACT.md)
- [`ARCADE_MODE_HANDOFF.md`](../reports/ARCADE_MODE_HANDOFF.md)
- [`TRAILMAKERS_RECON_REPORT.md`](../reports/TRAILMAKERS_RECON_REPORT.md)
- [`ROADMAP_PARALLEL_PARTITION.md`](../roadmaps/ROADMAP_PARALLEL_PARTITION.md)
- [`PROJECT_STATE_MAP.md`](../reports/PROJECT_STATE_MAP.md)
