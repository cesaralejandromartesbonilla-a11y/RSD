# 🗺️ Hoja de Ruta Detallada: Bloques, Motores Trabajados, Cadenas y Mangueras

> **Rama:** `feature/blocks-engines-chains-hoses` (desde `main`)  
> **Documento Semilla:** [ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/docs/roadmaps/ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md)  
> **Decisiones de Arranque:**
> - **Cadenas:** Ambas (primero transmisión mecánica `PART_GEAR_CHAIN`, luego orugas `PART_TANK_TRACKS`).
> - **Mangueras:** Ambos tipos de puerto con código de color (fluidos/potencia + ductos logísticos de ítems).
> - **Pipeline Visual:** Híbrido (procedural paramétrico en GDScript para bloques/cadenas/mangueras + GLB desde Blender via `tools/pipeline_3d_repair_export.py` para motores complejos).
> - **Restricción Modular:** Nuevos módulos $\le 300$ líneas, sin inflar `part_mesh_factory.gd` (1170 líneas) ni `build_mode.gd` (1544 líneas).

---

## Etapa 1: Cimientos Modulares y Motores Trabajados

### Fase 1.1 — Desacoplamiento de Fábrica Visual y Contrato de Puertos
**Objetivo:** Preparar sub-fábricas limpias ($\le 300$ líneas) y definir el contrato de puertos explícitos (eje motriz, fluido/aire, logística) en `PartData` sin romper planos `.rsd` existentes.
- [x] `[E1-F1-P01]` Crear `core/part_port_spec.gd` para definir tipos de puerto (`AXIS`, `FLUID_FUEL`, `FLUID_AIR`, `FLUID_HYDRAULIC`, `ITEM_DUCT`) con colores estándar y offsets locales por `PartType`.
- [x] `[E1-F1-P02]` Extraer un despachador o sub-fábrica modular `core/meshes/engine_mesh_builder.gd` invocable desde `PartMeshFactory` para aislar la geometría de motores nuevos.
- [x] `[E1-F1-P03]` Añadir metadatos de familia de motor y puertos auxiliares en `PartData` conservando compatibilidad total con v1/v2 `.rsd`.
- **Gate de Fase 1.1:** `tests/test_blueprints.gd` y `tests/test_axle_snapping_and_gap_placement.gd` pasan al 100%, y cada archivo nuevo mide $\le 300$ líneas. ✅ **SUPERADO**

### Fase 1.2 — Motores Diferenciados (Anatomía 3D + Curvas de Par)
**Objetivo:** Implementar familias diferenciadas de motores (Eléctricos, Combustión/V-Engine/Rotativo, Neumáticos) con anatomía 3D real **dentro de un armazón cúbico con hueco pasante de lado a lado para el eje**, partes móviles vinculadas a `current_rpm` y curvas de par calibradas para rampas `0.14`–`0.18`.
- [x] `[E1-F2-P01]` Modelar/exportar vía Blender (`pipeline_3d_repair_export.py`, pivote $Y=0$, `Ctrl+A`, PBR/ORM) los motores complejos (`PART_MOTOR_V_ENGINE`, `PART_MOTOR_DUKE_ENGINE`, `PART_MOTOR_ROTARY_V1`) respetando gálibo `8.5m × 4.6m`.
- [x] `[E1-F2-P02]` Implementar variantes procedurales detalladas en `engine_mesh_builder.gd` para Eléctricos (carcasa aletada, bobinado cobre, rotor giratorio) y Neumáticos (acumulador, manómetro, puertos).
- [x] `[E1-F2-P03]` Conectar animación de pistones/poleas/rotores a `current_rpm` y definir curvas de par/inercia por familia en `PartData` / `DriveController`.
- [x] `[E1-F2-P04]` Crear test físico empírico `tests/physical/test_engine_torque_ramps.gd` comprobando par entregado y ascenso real en rampa `14%–18%` con telemetría estructurada.
- **Gate de Fase 1.2:** Test físico de rampas y par pasa con evidencia empírica y cero errores de consola en `godot-ai`. ✅ **SUPERADO**

---

## Etapa 2: Sistema de Cadenas y Orugas Todoterreno

### Fase 2.1 — Transmisión por Cadena entre Ejes Distantes (`PART_GEAR_CHAIN = 305`)
**Objetivo:** Permitir enlazar piñones coplanares separados en el chasis con relación de transmisión real, eslabones animados y límite de tensión.
- [x] `[E2-F1-P01]` Crear `core/chain_link_solver.gd` ($\le 300$ líneas) para detectar pares de piñones `PART_GEAR_CHAIN` coplanares enlazados y calcular relación de transmisión y tensión.
- [x] `[E2-F1-P02]` Integrar la resolución de cadenas en `PowertrainSolver` sin romper ejes coaxiales ni engranajes coplanares existentes.
- [x] `[E2-F1-P03]` Crear `core/meshes/chain_mesh_builder.gd` para generar malla procedural de eslabones cerrados sobre ambos piñones con animación sincronizada a la velocidad angular.
- [x] `[E2-F1-P04]` Crear `building/chain_tool.gd` (subherramienta desacoplada) y persistencia de enlaces de cadena en `BlueprintManager` (`.rsd`).
- [x] `[E2-F1-P05]` Crear test físico empírico `tests/physical/test_chain_drivetrain.gd` validando transmisión de par entre ejes separados en vehículo real.
- **Gate de Fase 2.1:** Vehículo con transmisión por cadena acelera y transmite relación de torque esperada en test físico; `.rsd` guarda y recarga enlaces. ✅ **SUPERADO**

### Fase 2.2 — Orugas Todoterreno (`PART_TANK_TRACKS = 310` / `PART_TANK_TRACK_WHEEL = 152`)
**Objetivo:** Implementar tren de rodaje por orugas con dirección diferencial (*skid steering*) e integración con `SurfaceMaterialDetector`.
- [x] `[E2-F2-P01]` Registrar compuesto `"track"` en `PartData.get_wheel_compound()` y `SurfaceMaterialDetector.TIRE_SURFACE_MULT` (alta tracción en `mud`/`dirt`/`grass`, penalización realista en `asphalt`), cubriendo también `PART_WHEEL_TRACTOR = 193`.
- [x] `[E2-F2-P02]` Implementar malla envolvente continua de oruga en `chain_mesh_builder.gd` sobre ruedas `PART_TANK_TRACK_WHEEL`.
- [x] `[E2-F2-P03]` Implementar lógica de *skid steering* diferencial en `DriveController` / módulo auxiliar para orugas y `PART_TANK_STEERING_MODULE = 349`.
- [x] `[E2-F2-P04]` Crear test físico empírico `tests/physical/test_tank_tracks_terrain.gd` comparando tracción de oruga vs rueda `street` en `mud` y `asphalt`.
- **Gate de Fase 2.2:** Tracción diferenciada validada empíricamente sobre superficies reales; cero regresiones en vehículos con ruedas. ✅ **SUPERADO**

---

## Etapa 3: Sistema de Mangueras y Conductos Flexibles ("Hoses")

### Fase 3.1 — Trazado Flexible, Herramienta de Taller y Persistencia `.rsd`
**Objetivo:** Conectar dos puertos compatibles mediante catenaria `Curve3D` con malla tubular extruida, acoples metálicos y código de color por tipo.
- [x] `[E3-F1-P01]` Crear `core/meshes/hose_mesh_builder.gd` para extruir manguera tubular sobre `Curve3D` con caída gravitatoria y acoples metálicos en extremos (sin primitivas planas/rígidas).
- [x] `[E3-F1-P02]` Crear `building/hose_tool.gd` para conectar/desconectar puertos compatibles en modo taller con previsualización en vivo y código de color (combustible/aire/hidráulica vs ítems).
- [x] `[E3-F1-P03]` Extender `BlueprintManager` para serializar y restaurar conexiones de mangueras en `.rsd` manteniendo retrocompatibilidad con planos previos.
- **Gate de Fase 3.1:** Colocación, borrado, guardado y recarga `.rsd` de mangueras validados sin errores. ✅ **SUPERADO**

### Fase 3.2 — Simulación de Fluidos/Potencia y Ductos Logísticos de Ítems
**Objetivo:** Dar funcionalidad real a ambos tipos de manguera: alimentación de motores/pistones y transporte curvo de menas/ítems.
- [x] `[E3-F2-P01]` Crear `core/hose_network_solver.gd` para flujo de fluidos/presión (tanque $\to$ motor combustión, compresor $\to$ neumático, bomba $\to$ pistón).
- [x] `[E3-F2-P02]` Integrar ductos logísticos flexibles compatibles con máquinas de factoría (`360..365`) y puertos preparados para futura estación/refinería fija del mapa.
- [x] `[E3-F2-P03]` Crear test físico empírico `tests/physical/test_hoses_fluid_and_items.gd` verificando arranque/paro por suministro de fluido y transporte real de ítems entre máquinas no alineadas.
- **Gate de Fase 3.2:** Flujo físico de fluidos y transporte de ítems verificados empíricamente en escena de test. ✅ **SUPERADO**

---

## Etapa 4: Renovación de Bloques Estructurales, Suspensiones y Cierre

### Fase 4.1 — Piezas Mecánicas Articuladas y Bloques Trabajados
**Objetivo:** Mejorar fidelidad anatómica de suspensiones, frenos/pistones y bloques estructurales/cabinas.
- [x] `[E4-F1-P01]` Actualizar suspensiones (`PART_SUSPENSION_*`) con muelle helicoidal dinámico comprimible y vástago telescópico en `core/meshes/suspension_mesh_builder.gd`.
- [x] `[E4-F1-P02]` Añadir detalle anatómico a frenos/pistones y vigas/cabinas (disco+pinza, vástago cromado, respaldo y volante).
- [x] `[E4-F1-P03]` Auditoría final y ejecución completa de suites unitarias y físicas de la rama.
- **Gate de Fase 4.1:** Suite completa de tests físicos y unitarios en verde antes de fusionar a `main`. ✅ **SUPERADO**

---

## Etapa 5: Sistemas Modulares, Actuación y Conectividad Multi-Isla

### Fase M1–M3 — Motores de Combustión Modulares y Sintetizador de Audio
**Objetivo:** Construir motores por piezas (`370..374`) ensamblables para calcular cilindrada/par y sintetizar audio proceduralmente.
- [x] `[E5-FM-P01]` Definir módulos de motor (`370..374`: base/cárter, bloque de cilindro, culata/tapa, cigüeñal, escape), `core/engine_assembly_solver.gd` y añadirlos al catálogo.
- [x] `[E5-FM-P02]` Ajustar alineación vertical de bloques modulares (sin flotación entre base, cilindro y tapa) y vincular pistones animados a `current_rpm`.
- [x] `[E5-FM-P03]` Integrar síntesis matemática de audio en tiempo real (`EngineAudioSynth`) gobernada por RPM y configuración modular.
- **Gate de Fase M1–M3:** Ensamblaje modular, alineación visual y síntesis de audio verificados en editor y pruebas. ✅ **SUPERADO**

### Fase 5.1 — Tanque de Fluidos Modular (`375`), Herramientas de Taller y Configuración `[C]`
**Objetivo:** Añadir almacenamiento modular de agua compartido entre vecinos y herramientas dedicadas de enlace y configuración por bloque.
- [x] `[E5-F1-P01]` Implementar `PART_FLUID_TANK (375)` con capacidad compartida entre bloques vecinos y conexión por tuberías con `🔌 Cablear`. *(Pendiente en futura fase: conectar consumidor como motor de vapor/combustión).*
- [x] `[E5-F1-P02]` Añadir herramienta `⛓️ Cadena/Oruga` en la barra de construcción para enlazar piñones en línea recta y generar cintas de oruga sobre ruedas existentes.
- [x] `[E5-F1-P03]` Implementar herramienta `⚙️ Config [C]` con panel dinámico para configurar teclas, carrera y parámetros de bloques compatibles (pistones).
- **Gate de Fase 5.1:** Tanque modular, enlaces de cadena/oruga y panel `[C]` operativos en taller. ✅ **SUPERADO**

### Fase 5.2 — Suspensión 4 Brazos con Cardán, Frenos Cableados y Limpieza de Catálogo
**Objetivo:** Renovar la suspensión a geometría simétrica articulada de 1 bloque, cablear frenos dedicados y depurar placeholders.
- [x] `[E5-F2-P01]` Implementar suspensión simétrica de 4 brazos (2 adelante, 2 atrás) de 1 bloque con cardán central articulado y recorrido vertical físico (`SuspHub` + `Generic6DOFJoint3D`). *(Pendiente: más variantes y configuración a medida).*
- [x] `[E5-F2-P02]` Añadir discos de freno al catálogo conectados por `🔌 Cablear`, reducir el freno motor por defecto (dependiente de RPM) y limpiar placeholders del catálogo.
- [x] `[E5-F2-P03]` Documentar anomalía física de baja tracción ("efecto hielo") y vibración a los ~3s en `docs/reports/PHYSICS_TRACTION_JITTER_ISSUE.md` para su resolución en rama dedicada.
- **Gate de Fase 5.2:** Suspensión simétrica, frenos cableados y catálogo limpio verificados. ✅ **SUPERADO**

### Fase 5.3 — Pistones Físicos Telescópicos y Bus de Datos Multi-Isla (`376`)
**Objetivo:** Dotar a los pistones de actuación física real con juntas configurables, separación de sub-cuerpos, cilindros telescópicos y comunicación entre islas separadas.
- [x] `[E5-F3-P01]` Implementar pistones físicos (`Generic6DOFJoint3D` + PD), juntas configurables en base/punta (`Hinge` X/Z, `ConeTwist`, ángulo límite) y separación de sub-cuerpos en `core/piston_subbody_solver.gd`.
- [x] `[E5-F3-P02]` Actualizar visuales de pistón a cilindros telescópicos multietapa (`PistonStage_0`, `PistonStage_1`, `PistonRod`) sin huecos al extenderse.
- [x] `[E5-F3-P03]` Implementar `PART_DATA_BRIDGE (376)` (`PortType.DATA_BUS = 6`), `core/data_bridge_solver.gd`, mangueras `DATA_BUS` dinámicas y retransmisión de tracción/dirección (`Knuckle` + `SteerJoint`) para islas secundarias y sub-cuerpos de pistón.
- [x] `[E5-F3-P04]` Validar empíricamente en `tests/physical/test_piston_telescopic_and_databridge.gd` (telescópico sin huecos, avance `ΔZ=3.33m`, giro `46.0°` y seguimiento dinámico de manguera).
- **Gate de Fase 5.3:** Test físico `test_piston_telescopic_and_databridge.gd` y comprobaciones estáticas en verde. ✅ **SUPERADO**

---

## Etapa 6: Combustible Opcional, Suspensión Trophy y HUD Contextual

### Fase 6.1 — Consumidor de Combustible Opcional y Tanque Configurable (`375`)
**Objetivo:** Conectar el tanque modular (`375`) a motores de combustión mediante consumo opcional y selector de fluido en `⚙️ Config [C]`.
- [x] `[E6-F1-P01]` Añadir casilla `"⛽ Consumo de combustible"` en `ui/mode_switch_menu.gd` y propiedad `fuel_consumption_enabled` en `core/vehicle_graph.gd` y `driving/drive_controller.gd` (`engine_stalled` si falta combustible).
- [x] `[E6-F1-P02]` Añadir selector de fluido (`💧 Agua` / `⛽ Combustible`) en `ui/part_config_panel.gd` para `PART_FLUID_TANK (375)` con actualización automática de mangueras y soporte bidireccional en `core/part_port_spec.gd` (`370`, `371`, `372`) y `building/hose_tool.gd`.
- [x] `[E6-F1-P03]` Validar empíricamente en `tests/physical/test_fuel_consumption_system.gd` (consumo real `2.63 L`, avance `ΔZ=6.60m` y parada sin tanque).
- **Gate de Fase 6.1:** Test físico `test_fuel_consumption_system.gd` en verde. ✅ **SUPERADO**

### Fase 6.2 — Suspensión Trophy (`377`) y Ajuste de Suspensiones en `[C]`
**Objetivo:** Añadir nueva variante de suspensión trasera tipo *Trophy Truck* (Trailing Arm) con recorrido largo y ajuste paramétrico.
- [x] `[E6-F2-P01]` Implementar `PART_SUSPENSION_TROPHY = 377` (`TopRail`, `TrailingArm`, `ShockBody`, `ShockRod`) en `core/meshes/suspension_mesh_builder.gd`, `core/part_data.gd` (`±0.24m`) y catálogo (`core/part_registry.gd`).
- [x] `[E6-F2-P02]` Exponer `Recorrido (m)`, `Rigidez (N/m)` y `Amortiguación` para suspensiones en `ui/part_config_panel.gd` y aplicarlos en `driving/vehicle_spawner.gd`.
- [x] `[E6-F2-P03]` Validar empíricamente en `tests/physical/test_trophy_suspension.gd` (articulación dinámica y recorrido físico `±0.24m`).
- **Gate de Fase 6.2:** Test físico `test_trophy_suspension.gd` en verde. ✅ **SUPERADO**

### Fase 6.3 — Limpieza del HUD y Agrupaciones Contextuales
**Objetivo:** Despejar el HUD de construcción siguiendo el patrón del editor de terreno, agrupando herramientas relacionadas en sub-barras centradas.
- [x] `[E6-F3-P01]` Limpiar barra superior derecha (`📚 Catálogo [Tab]`, `⌨️ [F1] Atajos`) y añadir vista simple por defecto + checkbox `F1 completo` en `ui/shortcuts_dialog.gd`.
- [x] `[E6-F3-P02]` Centrar la barra inferior con 4 herramientas principales (`🔨 Construir`, `📐 Moldear`, `🔗 Enlazar / Config`, `🔬 Inspección`) + `Deshacer`/`Rehacer`, y añadir doble clic en `Construir` para abrir catálogo.
- [x] `[E6-F3-P03]` Implementar sub-barras contextuales centradas: selector de últimos **9** bloques en `Construir`, `MoldToolsSubBar` (`Extensor`, `Cincel`, `Espejo`, `Rotar [R]`), `LinkToolsSubBar` (`Cablear`, `Cadena/Oruga`, `Config [C]`) e `InspectToolsSubBar` (`Viento [V]`, `Centrar [F]`, `Chequeos [X]`).
- [x] `[E6-F3-P04]` Implementar ayuda `[F1]` contextual en `ui/shortcuts_dialog.gd` (`set_context()`) adaptada a la herramienta activa (`Construir`, `Moldear`, `Enlazar / Config`, `Inspección`, `Conducir`).
- **Gate de Fase 6.3:** Validación sintáctica (`--check-only`) en `ui/hud_build.gd`, `ui/shortcuts_dialog.gd` y `building/build_mode.gd` en verde. ✅ **SUPERADO**

---

## Backlog / Ramas Futuras Registradas (Fuera de Primera Ronda)

### 1. Mecánicas y Bloques Pendientes (Segunda Ronda)
- [ ] **Combustibles y Consumidores de Agua/Vapor (`PART_FLUID_TANK = 375`):** Ampliar variantes de combustible (gasolina, diésel, biocombustible) con densidades energéticas distintas y añadir consumidores reales de agua/vapor (p. ej. motor de vapor o sistema de refrigeración para motores de combustión).
- [ ] **Variantes Adicionales de Suspensión (`⚙️ Config [C]`):** Añadir más geometrías configurables más allá de la suspensión de 4 brazos con cardán y Trophy (`377`) (p. ej. doble horquilla *double wishbone*, barra rígida *solid axle*, amortiguación progresiva).
- [ ] **Integración Vehículo ↔ Estación/Refinería Fija del Mapa:** Conectar los ductos `ITEM_DUCT` y puertos de manguera con la estación fija de descarga/refinería pendiente en la Ronda 2 del Editor de Terreno.
- [ ] **Fidelidad Anatómica de Bloques Estructurales Restantes:** Completar la renovación visual PBR/ORM de cabinas, vigas de chasis y carenados que aún conservan geometría MVP en `PartMeshFactory`.

### 2. Estabilización Física y Nueva Variante Arcade
- [ ] **Rama dedicada de físicas (`PHYSICS_TRACTION_JITTER_ISSUE.md`):** Prototipo `use_slip_control` en `driving/drive_controller.gd:570-593` mitiga en gran parte el efecto hielo y la vibración, pero **pierde potencia máxima**. Auditorías Ronda 6 confirman que el muelle `Generic6DOFJoint3D` funciona en Jolt (`1/k`) y no en GodotPhysics (`ROUND6_SPRING_JOLT_VS_GODOT.md`), y que Jolt es estable a `20–83 m/s` aunque limitado por `max_angular_velocity = 47.12 rad/s` (`ROUND6_VELOCITY_SWEEP.md`).
- [ ] **Variante de Modo Arcade (`docs/roadmaps/ROADMAP_SEED_ARCADE_MODE.md`):** Borrador semilla para un modo de conducción simplificado (sin cadenas multi-joint frágiles) coexistiendo con el modo simulación física mediante contratos compartidos.

### 3. Deuda Técnica, Refactorización Sostenible y Calidad (Detectado en Revisión)
- [ ] **Auditoría de duplicación y Refactorización Modular (< 300 líneas, Regla Global 4):** Eliminar funciones duplicadas y extraer responsabilidades de los scripts monolíticos antes/durante la expansión del modo Arcade:
  - `building/build_mode.gd` (1,646 líneas)
  - `driving/vehicle_spawner.gd` (1,389 líneas)
  - `core/part_mesh_factory.gd` (1,235 líneas)
  - `ui/hud_build.gd` (783 líneas), `core/vehicle_graph.gd` (765), `scenes/scene_setup.gd` (755), `driving/drive_controller.gd` (722), `core/part_data.gd` (487) y `core/meshes/suspension_mesh_builder.gd` (466).
- [ ] **Higiene de Tests y Repositorio antes de Merge a `main`:**
  - Integrar `tests/physical/test_*.gd` dentro de `tests/run_all_tests.ps1` para ejecución unificada.
  - Estabilizar o aislar `tests/test_voxel_brushes.gd` bajo renderizador `dummy` en `--headless` (fallo intermitente en línea 208).
  - Limpiar `tmp_pipeline_export/` (añadir a `.gitignore` o eliminar) y restaurar los 15 `.svg.import` regenerados en `addons/zylann.voxel/editor/icons/` antes de commitear y fusionar la rama.
