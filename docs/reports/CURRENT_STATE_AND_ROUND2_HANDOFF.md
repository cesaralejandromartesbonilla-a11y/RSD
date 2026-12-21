# 🧭 Estado Actual del Proyecto y Guía de Traspaso (Ronda 2 & Rama Física)

> **Proyecto:** RSD — *Road Screw Drivers* (Godot 4.6 Mono)  
> **Rama principal estable:** `main` (commit `f2a4f6e`)  
> **Repositorio:** https://github.com/cesaralejandromartesbonilla-a11y/RSD  
> **Documentos complementarios:**
> - Problema físico prioritario: [`PHYSICS_TRACTION_JITTER_ISSUE.md`](PHYSICS_TRACTION_JITTER_ISSUE.md)
> - Informe de Terreno: [`BRANCH_REPORT_terrain-build-expansion.md`](BRANCH_REPORT_terrain-build-expansion.md) | Semilla: [`ROADMAP_SEED_TERRAIN_MODE.md`](../roadmaps/ROADMAP_SEED_TERRAIN_MODE.md)
> - Informe de Bloques: [`BRANCH_REPORT_blocks-engines-chains-hoses.md`](BRANCH_REPORT_blocks-engines-chains-hoses.md) | Detalle: [`ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md`](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md)

---

## 1. Foto Exacta del Estado Actual en `main`

Ambas ramas principales de Primera Ronda ya fueron desarrolladas, revisadas y fusionadas en **`main`**:
1. **`feature/terrain-build-expansion` $\rightarrow$ `main` (`303f5f2`):**
   - Terreno Voxel SDF (`zylann.voxel`, `VoxelTerrainManager`) + `VoxelBakedChunkLoader` (streaming en 3 anillos, LOD $2\times$ lejano, descarga de colisionadores).
   - Pintura de biomas/superficies (`BiomeSplatMap` `512×512`) conectada a `SurfaceMaterialDetector` (`TIRE_SURFACE_MULT`) para 6 superficies (`asphalt`, `wet_asphalt`, `dirt`, `gravel`, `grass`, `mud`).
   - `RoadV3Builder` + `RoadNetworkTool` (Catmull-Rom, PCHIP, peralte, puentes Viga/Celosía/Arco/Colgante, rampas/serpentinas, túneles con excavación Voxel, modo editar 2.0 `RoadNodeEditor`).
   - `StructureBuilderTool` (incluye `Spawn` único y `RaceGateBuilder` con `RaceTimerHud` + Top 3 en `user://race_records.json`).
2. **`feature/blocks-engines-chains-hoses` $\rightarrow$ `main` (`f2a4f6e`):**
   - Puertos tipados (`core/part_port_spec.gd`: `AXIS`, `FLUID_FUEL`, `FLUID_AIR`, `FLUID_HYDRAULIC`, `ITEM_DUCT`, `FLUID_WATER`, `DATA_BUS`).
   - Motores diferenciados (`engine_mesh_builder.gd`) + motores modulares ensamblables (`370..374`, `modular_engine_solver.gd`, `engine_audio_synth.gd`).
   - Cadenas (`PART_GEAR_CHAIN = 305`, `chain_link_solver.gd`, `chain_tool.gd`) y Orugas (`PART_TANK_TRACKS = 310` / `PART_TANK_TRACK_WHEEL = 152` con compuesto `"track"` y *skid steering*).
   - Mangueras flexibles (`hose_mesh_builder.gd`, `hose_tool.gd`, `hose_network_solver.gd`) para fluidos y ductos logísticos (`360..365`).
   - Tanque modular (`PART_FLUID_TANK = 375`, `fluid_tank_solver.gd`) con selector `Agua / Combustible` y consumo opcional desde el menú superior.
   - Suspensiones articuladas: 4 brazos con cardán + `PART_SUSPENSION_TROPHY = 377` configurables desde `⚙️ Config [C]` (`part_config_panel.gd`).
   - Pistones telescópicos multietapa (`Generic6DOFJoint3D` + PD, `piston_subbody_solver.gd`) y `PART_DATA_BRIDGE = 376` (`data_bridge_solver.gd`) para retransmitir tracción y dirección entre islas/sub-cuerpos.
   - HUD de construcción contextual (`ui/hud_build.gd`, 4 herramientas centradas + últimos 9 bloques + `[F1]` contextual).

### Línea Base de Tests Verificada en `main`
- **Tests físicos empíricos (`tests/physical/test_*.gd`):** **`12 / 12` PASSED** (`100%`).
- **Suites unitarias/integración (`tests/run_all_tests.ps1`):** **`45 / 46` PASSED**.
  - *Fallo conocido preexistente:* `tests/test_voxel_brushes.gd:208` bajo renderizador `dummy` `--headless` (timing/RID de `zylann.voxel`).
- **Arranque principal (`scenes/main.tscn` `--headless --quit-after 2`):** Limpio (`[SceneSetup] ✅ Listo — estado: BUILD`).

---

## 2. Foco Crítico #1: Problema Físico de Tracción y Vibración (`PHYSICS_TRACTION_JITTER_ISSUE`)

> **Actualización Post-Ronda 6:** Ya se identificó la causa principal y existe un **prototipo de mitigación** en el *working tree* en [`driving/drive_controller.gd`](../../driving/drive_controller.gd) (`L570–L593`), además de dos auditorías empíricas de motor físico ([`ROUND6_SPRING_JOLT_VS_GODOT.md`](ROUND6_SPRING_JOLT_VS_GODOT.md) y [`ROUND6_VELOCITY_SWEEP.md`](ROUND6_VELOCITY_SWEEP.md)).

### Hallazgos Clave Confirmados
1. **Prototipo en `driving/drive_controller.gd:570-593`:**
   - El control de patinaje relativo al suelo (`use_slip_control`, radios reales `_wheel_real_radii`) mitiga en gran parte el "efecto hielo" y la vibración, **a costa de perder gran parte de la potencia máxima posible** (pendiente recalibrar entrega de potencia/velocidad).
2. **Motor de física (`ROUND6_SPRING_JOLT_VS_GODOT.md` y `ROUND6_VELOCITY_SWEEP.md`):**
   - **GodotPhysics:** el muelle `Generic6DOFJoint3D` no aplica fuerza elástica apreciable y a `≥ 40 m/s` colapsa (guiñada `3.9–7.6 rad/s`).
   - **Jolt Physics:** el muelle escala correctamente con `1/k` y es estable a `20–83 m/s`, pero queda saturado por `physics/jolt_physics_3d/limits/max_angular_velocity = 47.12 rad/s` (~16.5 m/s con `r=0.35 m`).
3. **Dos Conclusiones Estratégicas:**
   - **Sostenibilidad / Refactorización:** Hace falta desacoplar módulos monolíticos y eliminar duplicación de funciones/código antes de seguir creciendo.
   - **Variante Arcade:** Gran parte de la fragilidad proviene de intentar simular *todo* con físicas multi-joint rígidas; por ello se abre la hoja de ruta semilla [`ROADMAP_SEED_ARCADE_MODE.md`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md) para un modo de conducción Arcade coexistiendo con el modo Simulación.

### Síntomas Reportados (Histórico)
1. **"Efecto hielo" al acelerar:** El vehículo patina con exceso de potencia y muy poca tracción real contra el suelo.
2. **Vibración/oscilación severa tras ~3 segundos:** Después de ~3s de aceleración continua, toda la estructura del vehículo empieza a vibrar fuertemente.

### Puntos Clave Observados en el Código Actual (`main`)
Al investigar [`driving/drive_controller.gd`](../../driving/drive_controller.gd) y [`driving/vehicle_spawner.gd`](../../driving/vehicle_spawner.gd) conviene revisar de inmediato:
1. **Acoplamiento Torque $\leftrightarrow$ Fricción Estática ($\mu \cdot N$):**
   - En `DriveController._physics_process()` (alrededor de `L469–L550`), `HingeJoint3D` recibe `PARAM_MOTOR_MAX_IMPULSE = surface_wheel_force` derivado directamente de `total_torque`, sin escalar por el **radio real de cada rueda** ni limitar la fuerza tangencial al agarre físico real $\mu \cdot N$ por rueda.
   - Además, `slip_ratio` (`L469`) usa un radio fijo hardcodeado (`avg_wheel_spd * 0.5 - absf(fwd_speed)`) en lugar del radio real de cada rueda (`PartData.get_wheel_radius(...)`), distorsionando `traction_curve` en ruedas S/M/L/XL.
2. **Cadena de Joints y Razón de Masas (`Chassis -> SuspHub -> Knuckle -> Wheel`):**
   - `Wheel` (`25.0 kg`), `SuspHub` (`10.0 kg`), `Knuckle` (`12.0 kg`) y `Chassis` forman una cadena multi-cuerpo con `Generic6DOFJoint3D` + `HingeJoint3D` de dirección + `HingeJoint3D` de tracción. A velocidades angulares altas (`max_wheel_speed` $\ge 35\text{ rad/s}$), el solver de joints a 60 Hz puede entrar en resonancia/oscilación tras ~3s.
3. **Mutación de `PhysicsMaterial` en cada tick:**
   - `SurfaceMaterialDetector.aggregate_vehicle_surface()` (`driving/surface_material_detector.gd:124`) reescribe `wb.physics_material_override.friction` en cada frame físico. Conviene verificar si mutar el `PhysicsMaterial` en vivo cada tick despierta/reinicia restricciones de contacto en Jolt/GodotPhysics o induce vibración.
4. **Fuerzas externas al chasis (`rolling_force`, `aero`, `piston_actuators`):**
   - Revisar la combinación de `apply_central_force` sobre `chassis` frente al empuje angular aplicado en los `HingeJoint3D` de las ruedas.

### Entregable Esperado para esa Rama Física
- Abrir rama dedicada desde `main`: `git checkout -b fix/traction-and-joint-stability`
- Construir escena/test empírico reproducible (`tests/physical/test_traction_and_stability.gd`) que reproduzca los 3–5 segundos de aceleración y mida `slip_ratio`, $\omega \cdot r$ vs $v_{lineal}$ y amplitud de vibración vertical/angular.
- Verificar que todas las 12 suites físicas existentes + `tests/run_all_tests.ps1` sigan en verde tras la calibración.

---

## 3. Inventario Consolidado de Temas Dejados para Segunda Ronda

### A. Segunda Ronda — Bloques, Motores, Cadenas y Mangueras
1. **Combustibles y Consumidores de Agua/Vapor (`PART_FLUID_TANK = 375`):**
   - Ampliar variantes de combustible (gasolina, diésel, biocombustible) con densidades energéticas distintas.
   - Añadir consumidores reales de agua/vapor (p. ej. motor de vapor o sistema de refrigeración para motores de combustión).
2. **Más Variantes de Suspensión (`⚙️ Config [C]`):**
   - Ampliar geometrías más allá de la 4-brazos con cardán y Trophy (`377`) (doble horquilla, eje rígido, amortiguación progresiva).
3. **Renovación Visual PBR/ORM Restante:**
   - Elevar cabinas/asientos y vigas estructurales que aún conservan geometría MVP en `PartMeshFactory`.
4. **Conexión Vehículo $\leftrightarrow$ Estación Fija del Mapa (`ITEM_DUCT`):**
   - Conectar los ductos flexibles de factoría con la estación de descarga / refinería fija pendiente en el editor de mapas.

### B. Segunda Ronda — Editor de Terreno y Carreteras
1. **Props y Puntos de Interés (Bloque C Ronda 2):**
   - Obstáculos físicos (rocas, troncos), banderas de *Checkpoint* intermedias cronometradas y **estación de descarga / refinería minera fija** en el mapa.
2. **Casos Límite de Road Tool 2.0 (Bloque B):**
   - Ajuste fino de puentes en zonas muy bajas, serpentinas en laderas extremas y transición involuntaria túnel $\to$ puente cuando la excavación Voxel perfora techos delgados.

### C. Deuda Técnica, Refactorización y Nuevo Modo Arcade (Transversal / Prioridad Alta)
1. **Refactorización Modular y Anti-Duplicación ($\le 300$ líneas por responsabilidad, Regla Global 4):**
   - Consolidar funciones duplicadas y extraer contratos compartidos antes de ampliar mecánicas (especialmente en `driving/` para soportar ambos modos de conducción sin duplicar lógica).
   - Scripts de vehículo/núcleo que superaron el umbral: `building/build_mode.gd` (1,646), `driving/vehicle_spawner.gd` (1,389+), `core/part_mesh_factory.gd` (1,235), `ui/hud_build.gd` (783), `core/vehicle_graph.gd` (765), `scenes/scene_setup.gd` (755), `driving/drive_controller.gd` (722+), `core/part_data.gd` (487), `core/meshes/suspension_mesh_builder.gd` (466).
   - Scripts de editor de terreno que superaron el umbral: `map_editor/terrain_build_mode.gd` (1,032), `map_editor/hud_terrain_build.gd` (929), `map_editor/road_v3_builder.gd` (708), `map_editor/road_network_tool.gd` (674), `map_editor/road_bridge_builder.gd` (481), `map_editor/voxel_terrain_manager.gd` (478).
2. **Variante de Modo de Conducción Arcade (Nueva Semilla):**
   - Borrador creado en [`docs/roadmaps/ROADMAP_SEED_ARCADE_MODE.md`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md) para implementar un backend de conducción simplificado (sin cadenas multi-joint frágiles) que reutilice `VehicleGraph`, `PowertrainSolver` y `SurfaceMaterialDetector`.
3. **Cobertura de CI / Tests:**
   - Integrar `tests/physical/test_*.gd` en `tests/run_all_tests.ps1` para que corran juntos por defecto.
   - Estabilizar o añadir guard headless para `tests/test_voxel_brushes.gd:208` bajo renderizador `dummy`.

---

## 4. Cómo Arrancar con el Otro Agente

```powershell
git checkout main
git pull origin main
git checkout -b fix/traction-and-joint-stability
```

**Prompt sugerido para el nuevo chat:**
> *"Lee `docs/reports/CURRENT_STATE_AND_ROUND2_HANDOFF.md` y `docs/reports/PHYSICS_TRACTION_JITTER_ISSUE.md`. Crea la rama `fix/traction-and-joint-stability` desde `main` y diagnostiquemos de raíz el efecto hielo y la vibración a los ~3s en `DriveController` y `VehicleSpawner` antes de tocar valores."*
