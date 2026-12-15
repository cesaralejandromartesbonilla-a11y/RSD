# 📋 Informe de Rama: `feature/blocks-engines-chains-hoses`

> **Proyecto:** RSD (Robotic Sandbox Driving)  
> **Rama base:** `main`  
> **Hoja de ruta:** [ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md) | [Resumen Ejecutivo](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_EXECUTIVE.md)  
> **Estado:** Lista para cierre de Primera Ronda (`48 / 48` pasos completados)

---

## 1. Resumen de Implementación (Etapas 1–6)

### Etapa 1 — Cimientos Modulares y Motores Trabajados
- **Contrato de puertos (`core/part_port_spec.gd`):** Definición de tipos de puerto (`AXIS`, `FLUID_FUEL`, `FLUID_AIR`, `FLUID_HYDRAULIC`, `ITEM_DUCT`, `FLUID_WATER`, `DATA_BUS`) con colores estándar y offsets locales.
- **Motores diferenciados (`core/meshes/engine_mesh_builder.gd`):** Carcasas cúbicas con hueco pasante para eje motriz en motores Eléctricos, Combustión, V-Engine, Duke, Rotativo y Neumáticos, con curvas de par/RPM en `PartData` y `DriveController`.

### Etapa 2 — Cadenas y Orugas Todoterreno
- **Cadenas (`core/chain_link_solver.gd`, `core/meshes/chain_mesh_builder.gd`, `building/chain_tool.gd`):** Transmisión por cadena entre piñones coplanares distantes (`PART_GEAR_CHAIN = 305`) y eslabones animados.
- **Orugas (`PART_TANK_TRACKS = 310` / `PART_TANK_TRACK_WHEEL = 152`):** Compuesto `"track"` en `SurfaceMaterialDetector`, cintas envolventes y *skid steering* diferencial.

### Etapa 3 — Mangueras, Conductos e Interconexión
- **Trazado flexible (`core/meshes/hose_mesh_builder.gd`, `building/hose_tool.gd`):** Catenarias `Curve3D` con acoples metálicos y persistencia en `.rsd`.
- **Simulación de red (`core/hose_network_solver.gd`):** Flujo de fluidos y ductos logísticos de ítems entre máquinas de factoría (`360..365`).

### Etapa 4–5 — Motores Modulares, Tanques, Frenos, Suspensiones, Pistones y Multi-Isla
- **Motores de combustión modulares (`370..374`, `core/engine_assembly_solver.gd`, `audio/engine_audio_synth.gd`):** Ensamblaje por piezas (cárter, cilindro, culata/tapadera, escape, volante), pistones animados por RPM y síntesis matemática de audio en tiempo real.
- **Tanque de fluidos modular (`PART_FLUID_TANK = 375`, `core/fluid_tank_solver.gd`):** Capacidad compartida entre bloques vecinos (`100 L/bloque`).
- **Suspensión de 4 brazos con cardán (`core/meshes/suspension_mesh_builder.gd`):** Geometría simétrica de 1 bloque con cardán central articulado y `SuspHub` + `Generic6DOFJoint3D`.
- **Frenos cableados y limpieza de catálogo (`235..237`):** Discos de freno conectados por `🔌 Cablear` y freno motor dependiente de RPM; depuración de placeholders en `PartRegistry`.
- **Pistones físicos telescópicos y sub-cuerpos (`core/piston_subbody_solver.gd`):** Actuación PD (`Generic6DOFJoint3D`), juntas configurables en base/punta (`Hinge` X/Z, `ConeTwist`), vástago telescópico multietapa sin huecos y separación física de sub-cuerpos.
- **Bus de Datos Multi-Isla (`PART_DATA_BRIDGE = 376`, `core/data_bridge_solver.gd`):** Retransmisión de tracción y dirección (`Knuckle` + `SteerJoint`) hacia islas secundarias y sub-cuerpos de pistón mediante mangueras `DATA_BUS` dinámicas.

### Etapa 6 — Combustible Opcional, Suspensión Trophy y HUD Contextual
- **Consumo opcional de combustible (`ui/mode_switch_menu.gd`, `ui/part_config_panel.gd`, `driving/drive_controller.gd`):**
  - Casilla `"⛽ Consumo de combustible"` en barra superior (desactivada por defecto).
  - Selector de fluido (`💧 Agua` / `⛽ Combustible`) para `PART_FLUID_TANK (375)` con actualización automática de mangueras y puertos `FLUID_FUEL` en `370`, `371` y `372`.
- **Suspensión Trophy (`PART_SUSPENSION_TROPHY = 377`):** Brazo de arrastre (*Trailing Arm*) + amortiguador azul vertical con recorrido largo (`±0.24m`), más ajuste de `Recorrido`, `Rigidez` y `Amortiguación` desde `⚙️ Config [C]`.
- **HUD Contextual (`ui/hud_build.gd`, `ui/shortcuts_dialog.gd`, `building/build_mode.gd`):**
  - Barra inferior centrada reducida a **4 herramientas principales** (`🔨 Construir`, `📐 Moldear`, `🔗 Enlazar / Config`, `🔬 Inspección`) + `Deshacer`/`Rehacer`.
  - Sub-barras centradas: selector de últimos **9** bloques (y doble clic en `Construir` para abrir catálogo), `Moldear` (`Extensor`, `Cincel`, `Espejo`, `Rotar [R]`), `Enlazar / Config` (`Cablear`, `Cadena/Oruga`, `Config [C]`) e `Inspección` (`Viento [V]`, `Centrar [F]`, `Chequeos [X]`).
  - Ayuda `[F1]` contextual según herramienta activa + checkbox `F1 completo`.

---

## 2. Resultados de la Suite de Tests (`Godot 4.6 --headless`)

Ejecución completa sobre `tests/test_*.gd` y `tests/physical/test_*.gd`:
- **Resultado:** **`58 / 58` PASSED (`FAIL=0`)** en `1m48s`.
  - **46** tests unitarios/integración en `tests/test_*.gd`: **46 PASS**.
  - **12** tests físicos empíricos en `tests/physical/test_*.gd`: **12 PASS** (`test_brakes_and_engine_brake`, `test_chain_drivetrain`, `test_engine_torque_ramps`, `test_fuel_consumption_system`, `test_hoses_fluid_and_items`, `test_modular_combustion_engine`, `test_piston_actuator`, `test_piston_subbody`, `test_piston_telescopic_and_databridge`, `test_suspension_cardan`, `test_tank_tracks_terrain`, `test_trophy_suspension`).
- **Exclusión conocida (preexistente en `main`):** `tests/test_voxel_brushes.gd` excluido en modo `--headless` por crash de limpieza C++ de `zylann.voxel` bajo renderer dummy.

---

## 3. Pendiente para Segunda Ronda / Ramas Futuras
- Ampliar variantes de combustible (gasolina, diésel, etc.) y añadir consumidores de agua/vapor para `PART_FLUID_TANK (375)`.
- Añadir más variantes de suspensión configurables desde `⚙️ Config [C]`.
- **Rama dedicada de físicas:** Resolver baja tracción ("efecto hielo") y vibración a los ~3s documentada en [PHYSICS_TRACTION_JITTER_ISSUE.md](PHYSICS_TRACTION_JITTER_ISSUE.md).
