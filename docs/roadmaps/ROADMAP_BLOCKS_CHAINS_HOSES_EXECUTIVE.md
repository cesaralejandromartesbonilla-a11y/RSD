# 📊 Resumen Ejecutivo: Bloques, Motores, Cadenas y Mangueras

> **Rama:** `feature/blocks-engines-chains-hoses`  
> **Detalle Técnico:** [ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/docs/roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md)

| Etapa | Fase | Estado | Progreso | Gate / Entregable Clave |
| :--- | :--- | :---: | :---: | :--- |
| **E1: Cimientos y Motores** | **F1.1** Desacoplamiento y Puertos | 🟢 Completada | `3/3` | `part_port_spec.gd`, `engine_mesh_builder.gd`, retrocompatibilidad `.rsd` |
| **E1: Cimientos y Motores** | **F1.2** Motores Diferenciados | 🟢 Completada | `4/4` | GLB Blender + procedurales, animación RPM, test físico rampas 14%–18% |
| **E2: Cadenas y Orugas** | **F2.1** Cadenas Mecánicas | 🟢 Completada | `5/5` | `chain_link_solver.gd`, eslabones animados, test físico de par |
| **E2: Cadenas y Orugas** | **F2.2** Orugas Todoterreno | 🟢 Completada | `4/4` | Compuesto `"track"` en `TIRE_SURFACE_MULT`, *skid steering*, test físico |
| **E3: Mangueras** | **F3.1** Trazado y Persistencia | 🟢 Completada | `3/3` | `Curve3D` tubular + acoples, `hose_tool.gd`, `.rsd` |
| **E3: Mangueras** | **F3.2** Fluidos y Ductos Ítems | 🟢 Completada | `3/3` | `hose_network_solver.gd`, flujo fluidos e ítems, test físico |
| **E4: Bloques y Cierre** | **F4.1** Suspensiones y Pulido | 🟢 Completada | `3/3` | Muelle helicoidal dinámico, frenos/pistones/cabina, auditoría final |
| **E5: Modular y Multi-Isla** | **FM1–M3** Motores Modulares | 🟢 Completada | `3/3` | Piezas `370..374`, alineación sin flotación, `EngineAudioSynth` |
| **E5: Modular y Multi-Isla** | **F5.1** Tanque y Herramientas | 🟢 Completada | `3/3` | `PART_FLUID_TANK (375)`, `⛓️ Cadena/Oruga`, panel `⚙️ Config [C]` |
| **E5: Modular y Multi-Isla** | **F5.2** Suspensión 4B y Frenos | 🟢 Completada | `3/3` | Suspensión 4 brazos + cardán, frenos cableados, limpieza catálogo |
| **E5: Modular y Multi-Isla** | **F5.3** Pistones y Bus de Datos | 🟢 Completada | `4/4` | Telescópico multietapa, `PART_DATA_BRIDGE (376)`, giro/tracción multi-isla |
| **E6: Combustible, Trophy y HUD** | **F6.1** Combustible Opcional | 🟢 Completada | `3/3` | Casilla consumo, selector fluido en `375`, `test_fuel_consumption_system.gd` |
| **E6: Combustible, Trophy y HUD** | **F6.2** Suspensión Trophy | 🟢 Completada | `3/3` | `PART_SUSPENSION_TROPHY (377)`, ajuste en `[C]`, `test_trophy_suspension.gd` |
| **E6: Combustible, Trophy y HUD** | **F6.3** HUD Contextual | 🟢 Completada | `4/4` | Barra centrada (4 herramientas), últimos 9 bloques, sub-barras y `F1` contextual |

**Progreso Global Primera Ronda:** `48 / 48` pasos (`100%`) | **Tests:** `45/46` unitarios (`test_voxel_brushes.gd` flake dummy headless) + `12/12` físicos empíricos (`100%`)

### Backlog Pendiente (Fuera de Primera Ronda / Ramas Futuras)
- **Refactorización y Modo Arcade (Nueva Semilla):** Reducir código espagueti/duplicado y abrir variante de conducción arcade coexistente con el modo simulación ([ROADMAP_SEED_ARCADE_MODE.md](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/docs/roadmaps/ROADMAP_SEED_ARCADE_MODE.md)).
- **Rama Física Dedicada:** Prototipo parcial en `drive_controller.gd:570-593` (mitiga vibración/hielo pero pierde potencia máxima); auditorías Ronda 6 confirman ventaja de Jolt en muelles y alta velocidad ([PHYSICS_TRACTION_JITTER_ISSUE.md](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/docs/reports/PHYSICS_TRACTION_JITTER_ISSUE.md)).
- **Mecánicas y Bloques (Ronda 2):** Variantes de combustible (gasolina/diésel) y consumidores de agua/vapor para `375`, nuevas suspensiones configurables desde `[C]`, conexión `ITEM_DUCT` con refinería fija del mapa y renovación visual de cabinas/vigas restantes.
- **Deuda Modular y CI:** Desacoplar scripts >300 líneas (`build_mode.gd`, `vehicle_spawner.gd`, `part_mesh_factory.gd`, `hud_build.gd`, `drive_controller.gd`, `vehicle_graph.gd`), eliminar duplicación e incluir `tests/physical/` en `run_all_tests.ps1`.
