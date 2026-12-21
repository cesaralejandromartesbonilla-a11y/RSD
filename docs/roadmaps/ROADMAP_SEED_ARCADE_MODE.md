# 🌱 Hoja de Ruta Semilla: Saneamiento Arquitectónico y Modo Arcade (Referencia: *Trailmakers*)

> **Estado:** Documento semilla / Punto de partida vivo (**NO es un contrato cerrado**).  
> **Punto de partida en `main`:** Commit `7df176f` (Menú Principal Opción A + auditorías Ronda 6 + ramas de Terreno y Bloques fusionadas).  
> **Ramas sugeridas (en orden):**
> 1. `refactor/project-sanitization` *(Objetivo 1 — Prioridad #1)*
> 2. `feature/arcade-mode-trailmakers` *(Objetivo 2 — después del saneamiento)*
>
> **Referencia de diseño:** ***Trailmakers*** (extracción de principios físicos, ergonomía y *game feel* arcade — **sin copiar assets comerciales**).  
> **Contrato de diferencias entre modos:** [`SIM_VS_ARCADE_CONTRACT.md`](SIM_VS_ARCADE_CONTRACT.md) *(mismos bloques y mismo plano `.rsd`, distinto intérprete físico)*.

---

## 1. Punto de Partida Exacto (`main` @ `7df176f`)

### Qué ya funciona y está en `main`
- **Menú Principal (Opción A):** `ui/main_menu.gd` + `GameState.MAIN_MENU` en `scenes/scene_setup.gd` + botón `⬅ Menú` en `ui/mode_switch_menu.gd`. Separa **🚗 Taller de Vehículos** y **🗺️ Editor de Terreno y Vías**, con acceso rápido a **🏁 Conducir** y toggle de `⛽ Consumo de combustible`.
- **Ramas previas fusionadas:**
  - `feature/terrain-build-expansion` (`303f5f2`): Terreno Voxel SDF, `BiomeSplatMap`, `RoadV3Builder`, `StructureBuilderTool`, `RaceGateBuilder`, `VoxelBakedChunkLoader`.
  - `feature/blocks-engines-chains-hoses` (`f2a4f6e`): Puertos tipados, motores modulares (`370..374`), cadenas/orugas (`305`/`310`/`152`), mangueras (`360..365`), tanque (`375`), Trophy (`377`), pistones telescópicos y `PART_DATA_BRIDGE (376)`.
- **Evidencia empírica de Ronda 6 en `docs/reports/`:**
  - [`ROUND6_SPRING_JOLT_VS_GODOT.md`](../reports/ROUND6_SPRING_JOLT_VS_GODOT.md): El muelle `Generic6DOFJoint3D` funciona en **Jolt** (`1/k`) y **no** en GodotPhysics.
  - [`ROUND6_VELOCITY_SWEEP.md`](../reports/ROUND6_VELOCITY_SWEEP.md): **Jolt** es estable a `20–83 m/s` (tope global `47.12 rad/s` ≈ `16.5 m/s` con `r=0.35 m`); **GodotPhysics** colapsa a `≥40 m/s`.
  - [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md): El prototipo `use_slip_control` en `driving/drive_controller.gd:570-593` mitiga hielo/vibración pero **pierde potencia máxima**.

### Qué se dejó deliberadamente fuera de `main`
- Cambios experimentales/diagnósticos en *working tree* (`drive_controller.gd` flags/logs, `vehicle_spawner.gd` H2-a/H2-b, `surface_material_detector.gd` `freeze_friction`) — documentados en [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md).
- Ruido de plugin/editor (`addons/godot_ai/*`, `.zcode/`).

---

## 2. Objetivo 1 (Prioridad #1): Refactorización y Saneamiento del Proyecto

> **Regla de oro:** Antes de añadir un segundo modo de conducción, el proyecto debe ser legible, modular y sin duplicación. No hacer refactor *big-bang*: avanzar por módulos con tests y arranque headless en verde tras cada paso.

### 🔹 Fase S1 — Higiene de Repositorio, Tests y Duplicación
- [ ] Separar/limpiar ruido de `addons/godot_ai/*` y decidir el estado final de los cambios experimentales de `driving/` (conservar solo lo útil en rama aparte).
- [ ] Integrar `tests/physical/test_*.gd` en `tests/run_all_tests.ps1` y aislar/corregir el flake `tests/test_voxel_brushes.gd:208` bajo renderizador `dummy`.
- [ ] **Auditoría de funciones duplicadas:** consolidar utilidades repetidas (radios reales de rueda, consultas de superficie/agarre, cálculo de masa/centro de masa, helpers de transformación/malla y estilos UI repetidos).

### 🔹 Fase S2 — Contratos Compartidos y Despiece Modular ($\le 300$ líneas por archivo)
Extraer módulos pequeños con una única responsabilidad (Input, FSM, Kinematics, Rendering, UI), empezando por el camino crítico:
1. **`driving/` (prioridad alta — habilita Modo Arcade sin duplicar lógica):**
   - `driving/drive_controller.gd` (722+ líneas) → separar `input/telemetry`, `powertrain_runtime`, `surface_drag` y el backend de movimiento (`drive_backend_sim.gd`).
   - `driving/vehicle_spawner.gd` (1,389+ líneas) → separar construcción de chasis, montaje de suspensión/ruedas, enlace de juntas/cadenas/mangueras y configuración de sub-cuerpos.
2. **Núcleo y UI compartida:**
   - `scenes/scene_setup.gd` (828 líneas) → extraer cámara orbital/conducción y preparación de menús (camino natural hacia la **Opción B**: escenas separadas `scenes/main_menu.tscn`, taller, terreno y pista).
   - `building/build_mode.gd` (1,646 líneas), `core/part_mesh_factory.gd` (1,235 líneas), `ui/hud_build.gd` (783 líneas), `core/vehicle_graph.gd` (765 líneas).
3. **Editor de terreno (segunda oleada de saneamiento):**
   - `map_editor/terrain_build_mode.gd` (1,032), `map_editor/hud_terrain_build.gd` (929), `map_editor/road_v3_builder.gd` (708), `map_editor/road_network_tool.gd` (674), `map_editor/road_bridge_builder.gd` (481), `map_editor/voxel_terrain_manager.gd` (478).

### Gate de Salida del Objetivo 1
- Contratos de conducción (`DriveBackendInterface` + snapshot de `VehicleGraph`/`PowertrainSolver`/`SurfaceMaterialDetector`) definidos y usados por el modo actual.
- Cero duplicación crítica en `driving/` y reducción verificada de los scripts prioritarios.
- Suites de `tests/run_all_tests.ps1` + `tests/physical/` y arranque de `scenes/main.tscn` en verde.

---

## 3. Objetivo 2: Modo Arcade (Referencia: *Trailmakers*)

### Principios Tomados de *Trailmakers* (solo lógica y *game feel*)
| Aspecto | Enfoque *Trailmakers* (Arcade) | Qué resolvemos en RSD |
| :--- | :--- | :--- |
| **Física del chasis** | Cuerpo rígido único (`RigidBody3D`) robusto con centro de masa/peso calculado desde los bloques construidos. | Elimina cadenas frágiles `Chassis -> SuspHub -> Knuckle -> Wheel` y la resonancia de joints a los ~3 s. |
| **Suspensión y ruedas** | Ruedas/suspensiones por *raycast* o *shapecast* (`F = k·x - c·v`) con compresión visual suave y tope predecible. | Funciona igual de bien en **Jolt** y **GodotPhysics**; cero divergencia de `Generic6DOFJoint3D`. |
| **Tracción y dirección** | Agarre longitudinal/lateral directo, sensible a potencia de motores, engranajes, masa y superficie; asistencia ligera de estabilidad anti-volteo/anti-trompo. | Fin del "efecto hielo" sin sacrificar potencia máxima ni velocidad punta. |
| **Sensación arcade** | Respuesta inmediata, saltos limpios, aterrizajes amortiguados, derrape divertido y control aéreo opcional suave. | Conducción gratificante en circuitos V3, rampas, barro y obstáculos. |
| **Paridad de construcción** | Todo bloque sigue importando: más motores = más empuje; más ruedas = más apoyo; más masa = más inercia; tipo de neumático/bioma = agarre real. | Reutiliza al 100% `VehicleGraph`, `PowertrainSolver`, `SurfaceMaterialDetector`, `EngineAudioSynth`, cadenas/mangueras y el tanque opcional (`375`). |

### 🔹 Fase A1 — Backend `ArcadeDriveBackend` (Cuerpo Único + RayCast)
- Implementar `driving/backends/arcade_drive_backend.gd` (≤300 líneas) cumpliendo el contrato extraído en el Objetivo 1.
- Calcular fuerza de resorte/amortiguador por rueda con raycast vertical en el marco del chasis, normal de contacto y `SurfaceMaterialDetector`.
- Modelo de fuerzas lateral/longitudinal directo (con curva de agarre/drift calibrable y sin `PARAM_MOTOR_MAX_IMPULSE` en joints).
- Límite de velocidad punta derivado de motor + relación de transmisión + arrastre aerodinámico (sin el tope `47.12 rad/s` de Jolt).

### 🔹 Fase A2 — Paridad Visual y *Game Feel*
- Sincronizar visualmente el giro de ruedas, ángulo de dirección, recorrido de suspensión (4 brazos y Trophy `377`), cadenas y mangueras usando el estado del backend Arcade.
- Añadir telemetría al HUD, audio de motor (`EngineAudioSynth`) y opcionalmente inclinación visual sutil (*body roll/pitch*) + partículas de derrape.

### 🔹 Fase A3 — Selector de Modo y Validación Comparativa
- Activar el selector **`Física: Simulación / Arcade`** en `ui/main_menu.gd` (hoy marcado como `(Arcade próx.)`) y persistir la preferencia.
- Reutilizar `tests/physical/test_velocity_envelope.gd` para comparar **Simulación** vs **Arcade** en `20 / 40 / 60 / 83 m/s`, curvas peraltadas, barro/grava y rampas.

---

## 4. Preguntas Abiertas para Definir al Abrir la Nueva Rama

1. **Motor físico base del proyecto:** ¿Fijamos **Jolt Physics** como estándar (subiendo `max_angular_velocity` para Sim-Física) mientras el modo Arcade permanece independiente del solver de joints?
2. **Estilo *Trailmakers* exacto:** ¿Qué tan permisivo quieres el modo Arcade (con control aéreo/auto-enderezado ligero o puramente terrestre más directo)?
3. **Sub-cuerpos y mecánicas avanzadas en Arcade:** ¿La rotura de engranajes (`gear_fatigue`) y los pistones/puentes de datos (`376`) quedan como opcionales en Arcade o exclusivos de Simulación?
4. **Migración a Opción B del Menú Principal:** ¿Aprovechamos la Fase S2 del saneamiento para separar `scenes/main_menu.tscn` de los editores, o dejamos la Opción A hasta terminar el MVP Arcade?

---

## 5. Guía Rápida de Arranque para el Nuevo Chat

```powershell
# 1. Partir desde main actualizado (7df176f+)
git checkout main
git pull origin main

# 2. Objetivo 1: Saneamiento y refactorización modular
git checkout -b refactor/project-sanitization
```

**Prompt sugerido para el siguiente chat:**
> *"Lee `docs/roadmaps/ROADMAP_SEED_ARCADE_MODE.md`. Empezamos con el Objetivo 1 (`refactor/project-sanitization`) desde `main`: auditemos duplicación en `driving/` y definamos los contratos compartidos (`DriveBackend`) antes de pasar al Modo Arcade estilo Trailmakers."*
