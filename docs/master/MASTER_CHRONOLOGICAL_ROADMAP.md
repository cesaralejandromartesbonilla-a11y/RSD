# 📚 Hoja de Ruta Maestra Estática (Cronología Completa de Documentos — RSD)

> **Proyecto:** RSD — *Road Screw Drivers* (Godot `4.6.stable.mono` · Jolt Physics)  
> **Punto de corte:** `main` @ `1ea60bc` (`2026-12-21`)  
> **Propósito:** Reunir, indexar y resumir en **orden cronológico** los **24 documentos** históricos y vigentes del proyecto, junto con la serie consolidada de **4 volúmenes de explicación en profundidad**.

---

## 🧭 Serie Consolidada de Profundización (`docs/master/`)

| Volumen | Documento | Alcance |
| :---: | :--- | :--- |
| **Vol. 1** | [`01_FOUNDATIONS_ARCHITECTURE_AND_HARNESS.md`](01_FOUNDATIONS_ARCHITECTURE_AND_HARNESS.md) | Visión original, entradas/reacciones, micro-vóxeles $3\times3\times3$, `.rsd` v2, chasis canónico y arnés físico *headless* a 60 Hz. |
| **Vol. 2** | [`02_TERRAIN_ROADS_AND_WATER_SYSTEM.md`](02_TERRAIN_ROADS_AND_WATER_SYSTEM.md) | Terreno Voxel SDF, pintura de biomas, Road Tool V3/2.0, estructuras/metas, streaming LOD 3 anillos, Agua F1 y Agua Ola 2 (cuencas horneadas + bloques náuticos). |
| **Vol. 3** | [`03_VEHICLES_BLOCKS_AND_PHYSICS_EVOLUTION.md`](03_VEHICLES_BLOCKS_AND_PHYSICS_EVOLUTION.md) | Motores modulares (`370..374`), cadenas/orugas, mangueras, tanque (`375`), `DataBridge` (`376`), Trophy (`377`), auditorías Ronda 6 (Jolt vs GodotPhysics) y fix de dirección `A/D`. |
| **Vol. 4** | [`04_ARCADE_TRAILMAKERS_AND_FORWARD_PLAN.md`](04_ARCADE_TRAILMAKERS_AND_FORWARD_PLAN.md) | Menú Principal Opción A, refactor modular (`DriveBackend`), Modo Arcade (*Trailmakers* A1–A3), 20 bloques de fuerza (`380..399`), cierres `D2/D5/Deuda 8–9` y backlog abierto. |

---

## 🗓️ Índice Cronológico Ejecutivo (24 Documentos Originales)

| Era | Fecha | Documento | Tipo | Estado | Resumen Ejecutivo |
| :--- | :---: | :--- | :--- | :---: | :--- |
| **E0: Origen y Base** | `2026-11-14` | [`2026-11-14-microvoxeles.md`](../superpowers/plans/2026-11-14-microvoxeles.md) | Plan | 🟢 Cerrado | Subdivide la cuadrícula $K=3$ ($0.1667\text{ m}$), define huellas `get_occupied_voxels()`, túnel coaxial en bloques y migración de planos v1→v2. |
| **E0: Origen y Base** | `2026-11-16` | [`screw.txt`](../screw.txt) | Notas | 🔒 Histórico | Notas crudas fundacionales: fluidos, raycasts estáticos/runtime, validadores, factorías como vehículos, entradas/reacciones, ejes y mapas procedurales. |
| **E0: Origen y Base** | `2026-11-16` | [`screwdriver-mvp-diseno.md`](../screwdriver-mvp-diseno.md) | Diseño | 🟢 Vigente (base) | Formaliza las notas en visión **Trailmakers + Screwdriver + GearBlocks**: modelo `Fuente -> Cable -> Puerto`, fluidos, precálculo y factorías modulares. |
| **E0: Origen y Base** | `2026-11-27` | [`manual_arnes_headless.md`](../manual_arnes_headless.md) | Manual | 🟢 Vigente | Arquitecta y documenta CLI del arnés físico *headless* 60 Hz (`HarnessRunner`, `Dispatcher`, `Collector`, `Validator`, pista 120m + banco Dyno). |
| **E0: Origen y Base** | `2026-11-30` | [`informe_completo_aprendizaje_rsd_headless.md`](../informe_completo_aprendizaje_rsd_headless.md) | Informe | 🔒 Histórico | Lecciones críticas: pérdida de `length_in_voxels` en `.rsd` v1, antipatrón "test suavizado", chasis *Ladder Frame* canónico y vuelco/Dyno del Supercar. |
| **E1: Terreno y Vías** | `2026-12-13` | [`ROADMAP_SEED_TERRAIN_MODE.md`](../roadmaps/ROADMAP_SEED_TERRAIN_MODE.md) | Semilla | 🟢 Cumplida (R1) | Semilla de `feature/terrain-build-expansion`: pinceles Voxel, pintura de biomas, Road Tool 2.0, estructuras/metas y streaming por chunks horneados. |
| **E1: Terreno y Vías** | `2026-12-13` | [`BRANCH_REPORT_terrain-build-expansion.md`](../reports/BRANCH_REPORT_terrain-build-expansion.md) | Informe | 🟢 Fusionada (`303f5f2`) | Cierre de la rama de terreno: `BiomeSplatMap`, puentes/túneles/rampas, `RaceGateBuilder`, `VoxelBakedChunkLoader` (LOD 3 anillos) y pendientes R2. |
| **E2: Bloques y Mecánica** | `2026-12-13` | [`ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md`](../roadmaps/ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md) | Semilla | 🟢 Cumplida (R1) | Semilla de `feature/blocks-engines-chains-hoses`: motores diferenciados, cadenas/orugas (`"track"`), mangueras flexibles y renovación visual. |
| **E2: Bloques y Mecánica** | `2026-12-14` | [`PLAN_MODULAR_COMBUSTION_ENGINES.md`](../roadmaps/PLAN_MODULAR_COMBUSTION_ENGINES.md) | Plan | 🟢 Implementado | Diseño de motores modulares `370..374` (`Crankcase`, `Cylinder`, `Head`, `Exhaust`, `Flywheel`), `ModularEngineSolver` y audio PCM `EngineAudioSynth`. |
| **E2: Bloques y Mecánica** | `2026-12-14` | [`ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md`](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md) | Detalle | 🟢 Fusionada (`f2a4f6e`) | Desglose por etapas E1–E6 (48/48 pasos) de puertos, motores, cadenas/orugas, mangueras, tanque `375`, `DataBridge` `376`, Trophy `377` y HUD contextual. |
| **E2: Bloques y Mecánica** | `2026-12-14` | [`ROADMAP_BLOCKS_CHAINS_HOSES_EXECUTIVE.md`](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_EXECUTIVE.md) | Ejecutivo | 🟢 Fusionada (`f2a4f6e`) | Tabla ejecutiva de cierre R1 de Bloques/Cadenas/Mangueras y backlog hacia Ronda 2, rama física y refactor modular. |
| **E2: Bloques y Mecánica** | `2026-12-14` | [`BRANCH_REPORT_blocks-engines-chains-hoses.md`](../reports/BRANCH_REPORT_blocks-engines-chains-hoses.md) | Informe | 🟢 Fusionada (`f2a4f6e`) | Resumen de merge de `feature/blocks-engines-chains-hoses`: logros R1, deuda modular (`>300` líneas) y tareas diferidas. |
| **E3: Diagnóstico Física** | `2026-12-19` | [`ROUND6_H2B_SPRING_AUDIT.md`](../reports/ROUND6_H2B_SPRING_AUDIT.md) | Auditoría | 🔒 Corregida | Detecta que el vehículo apoya en el tope de recorrido (`travel = 0.14m`); su conclusión de "muelle inerte" se corrige luego al añadir suelo. |
| **E3: Diagnóstico Física** | `2026-12-19` | [`ROUND6_SPRING_JOLT_VS_GODOT.md`](../reports/ROUND6_SPRING_JOLT_VS_GODOT.md) | Auditoría | ✅ Verificada | Demuestra con suelo que el muelle `Generic6DOFJoint3D` funciona en **Jolt** (escala `1/k`: `44.1→1.9 mm`) y **no** produce fuerza en GodotPhysics. |
| **E3: Diagnóstico Física** | `2026-12-19` | [`ROUND6_VELOCITY_SWEEP.md`](../reports/ROUND6_VELOCITY_SWEEP.md) | Auditoría | ✅ Verificada | Barrido `20–83 m/s`: **GodotPhysics** inestable ≥40 m/s (guiñada `3.9–7.6 rad/s`); **Jolt** estable pero topado en `47.12 rad/s` (~16.5 m/s). |
| **E3: Diagnóstico Física** | `2026-12-20` | [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md) | Reporte | 🟡 En seguimiento | Documenta "efecto hielo", vibración a ~3s, prototipo `use_slip_control` (pierde potencia máx.) y flags experimentales guardados en stash. |
| **E3: Diagnóstico Física** | `2026-12-20` | [`CURRENT_STATE_AND_ROUND2_HANDOFF.md`](../reports/CURRENT_STATE_AND_ROUND2_HANDOFF.md) | Traspaso | 🔒 Superado por MAP | Foto de `main` tras E1+E2 y puente hacia la rama de física/saneamiento y el backlog de Ronda 2. |
| **E4: Refactor y Arcade** | `2026-12-20` | [`SIM_VS_ARCADE_CONTRACT.md`](../roadmaps/SIM_VS_ARCADE_CONTRACT.md) | Contrato | ✅ Activo | Matriz que rige cómo un mismo `.rsd` es interpretado por `SimDriveBackend` (joints) vs `ArcadeDriveBackend` (cuerpo único + raycast). |
| **E4: Refactor y Arcade** | `2026-12-20` | [`ARCADE_MODE_HANDOFF.md`](../reports/ARCADE_MODE_HANDOFF.md) | Traspaso | 🟢 Vigente | Guía en 30 s del Modo Arcade (A1–A3), `arcade_force_scale = 28.0`, pool global, anti-rebote, evidencia en planos reales y comparativa `20–83 m/s`. |
| **E4: Refactor y Arcade** | `2026-12-21` | [`ROADMAP_SEED_ARCADE_MODE.md`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md) | Semilla | 🟢 A1–A3 Cerrados | Evolucionó desde borrador de refactor + Arcade (*Trailmakers*) a seguimiento del MVP fusionado (`bebe9b6` / `0c4c1d8`) y futuras mejoras A4+. |
| **E5: Paridad y Agua** | `2026-12-21` | [`TRAILMAKERS_RECON_REPORT.md`](../reports/TRAILMAKERS_RECON_REPORT.md) | Recon | ✅ Activo | Analiza *Trailmakers* (IL2CPP `global-metadata.dat` + `blockdatabase`, ~404 bloques). Confirma arquitectura `WeldGroup` = cuerpo único. |
| **E5: Paridad y Agua** | `2026-12-21` | [`ROADMAP_PARALLEL_PARTITION.md`](../roadmaps/ROADMAP_PARALLEL_PARTITION.md) | Plan | ✅ Wave 0+1 cerradas | Congela contrato Wave 0 (`ForceProvider`, `BlockRegistry`) y particiona T1–T5 (`380..399`) en carpetas disjuntas sin conflictos de merge. |
| **E5: Paridad y Agua** | `2026-12-21` | [`ROADMAP_SEED_WATER_SYSTEM.md`](../roadmaps/ROADMAP_SEED_WATER_SYSTEM.md) | Semilla | 🟢 F1+Ola 2+F2+F3+F4 hechos | Define arquitectura `WaterVolume` (`query_at` O(1), contención XZ, `depth` con signo). F2 (arrastre/corriente), F3 (oleaje CPU+shader) y F4 (splash/estela/peligro) cerrados. |
| **E5: Paridad y Agua** | `2026-12-21` | [`PROJECT_STATE_MAP.md`](../reports/PROJECT_STATE_MAP.md) | Mapa | ✅ Vigente | Mapa maestro operativo: inventario `.gd`, tracks T1–T5, Agua F1, decisiones D1–D5 (D2/D5 ya cerradas en `946f706`), deuda y regla de oro de verificación. |
| **E6: Siguientes Ramas** | `2026-12-21` | [`ROADMAP_SEED_WATER_POLISH_AND_ARCADE_A4.md`](../roadmaps/ROADMAP_SEED_WATER_POLISH_AND_ARCADE_A4.md) | Semilla | 🟢 A–D hechos | Semilla para `feature/water-f2-f4-and-arcade-a4`: corriente/arrastre, oleaje, splash/estelas, hélices giratorias y pulido Arcade A4. Bloques A (F2), B (F3), C (F4) y D (Arcade A4) implementados. |
| **E6: Siguientes Ramas** | `2026-12-21` | [`ROADMAP_SEED_MAIN_MENU_B_AND_ROUND2.md`](../roadmaps/ROADMAP_SEED_MAIN_MENU_B_AND_ROUND2.md) | Semilla | 🔴 Por iniciar | Semilla para `feature/menu-b-and-round2-world`: Menú Principal Opción B (escenas separadas), props/checkpoints/refinería fija y Ronda 2 de bloques. |

---

## 📌 Hitos de Git Clave (`main` — `2026-12-03` → `2026-12-21`)

| Fecha | Commit | Hito |
| :---: | :---: | :--- |
| `2026-12-03` | `63fa02c` | Commit inicial RSD + semillas de terreno y bloques (`4b7e822`). |
| `2026-12-13` | `303f5f2` | Merge `feature/terrain-build-expansion` → `main`. |
| `2026-12-14` | `f2a4f6e` | Merge `feature/blocks-engines-chains-hoses` → `main`. |
| `2026-12-20` | `289f132` | Auditorías Ronda 6 + semillas de Arcade. |
| `2026-12-20` | `7df176f` | Menú Principal Opción A (`ui/main_menu.gd`). |
| `2026-12-20` | `bebe9b6` | Merge `refactor/project-sanitization` + `feature/arcade-mode-trailmakers` → `main`. |
| `2026-12-20` | `0c4c1d8` | Merge Arcade Fase A2 & A3 → `main`. |
| `2026-12-21` | `a49f2bc` | Merge 20 bloques de fuerza (`T1–T5`), Agua F1 y `PROJECT_STATE_MAP` → `main`. |
| `2026-12-21` | `946f706` | Cierres cortos: **D2** (`steer_scale`), **D5** (`4.6`), **Deuda 8** (`Array[Dictionary]`), **Deuda 9** (preview agua). |
| `2026-12-21` | `1ea60bc` | Agua con paredes, cuenca horneada (`WaterBasinBaker`), flotabilidad base, `Pontón 1×1 (400)`, `Turbina de Agua (401)`, `Motor Fuera de Borda (402)` y fix de dirección `A/D` en Sim. |

---

## 🔒 Regla de Oro del Proyecto

> **Ningún estado se declara cerrado sin un `exit code 0` propio y ausencia de `SCRIPT ERROR` / `Parse Error` en la salida completa.** (Guard incorporado en `tests/run_all_tests.ps1` desde `946f706`.)
