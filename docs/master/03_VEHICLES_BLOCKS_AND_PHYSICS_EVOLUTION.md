# Vol. 3 — Bloques Mecánicos, Motores Modulares y Evolución Física

> **Parte de:** [`MASTER_CHRONOLOGICAL_ROADMAP.md`](MASTER_CHRONOLOGICAL_ROADMAP.md)  
> **Fuentes consolidadas:** `ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md`, `PLAN_MODULAR_COMBUSTION_ENGINES.md`, `ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md`, `ROADMAP_BLOCKS_CHAINS_HOSES_EXECUTIVE.md`, `BRANCH_REPORT_blocks-engines-chains-hoses.md`, `ROUND6_H2B_SPRING_AUDIT.md`, `ROUND6_SPRING_JOLT_VS_GODOT.md`, `ROUND6_VELOCITY_SWEEP.md`, `PHYSICS_TRACTION_JITTER_ISSUE.md`, `CURRENT_STATE_AND_ROUND2_HANDOFF.md`.

---

## 1. Primera Ronda de Bloques, Motores, Cadenas y Mangueras (`f2a4f6e`)

Cerrada al **100% (48/48 pasos)** en `feature/blocks-engines-chains-hoses`:
- **Puertos tipados (`core/part_port_spec.gd`):** `AXIS`, `FLUID_FUEL`, `FLUID_AIR`, `FLUID_HYDRAULIC`, `ITEM_DUCT`, `FLUID_WATER`, `DATA_BUS`.
- **Motores modulares (`370..374`):** `CRANKCASE` (con hueco pasante Z), `CYLINDER` (pistón animado), `HEAD` (obligatoria para sellar compresión), `EXHAUST` (modula filtro de escape) y `FLYWHEEL` (inercia). Ensamblados por `ModularEngineSolver` (`SINGLE`, `INLINE`, `BOXER`, `V_ANGLE`).
- **Audio procedural (`EngineAudioSynth`):** Síntesis PCM en tiempo real con `AudioStreamGenerator` a partir de RPM, `throttle`, cilindros y orden de encendido (cero WAV comerciales).
- **Cadenas y Orugas:** `PART_GEAR_CHAIN (305)` con eslabones animados (`chain_link_solver.gd`) y orugas `310`/`152` con compuesto `"track"` y *skid steering*.
- **Mangueras y Tanque:** Curvas tubulares `Curve3D` (`hose_tool.gd`, `hose_network_solver.gd`) y `PART_FLUID_TANK (375)` con selector `Agua / Combustible` + consumo opcional en el menú superior.
- **Suspensiones y Multi-Isla:** Suspensión 4 brazos con cardán, `PART_SUSPENSION_TROPHY (377)` ajustable en `[C]`, pistones telescópicos multietapa (`Generic6DOFJoint3D` + PD) y `PART_DATA_BRIDGE (376)` para retransmitir tracción/dirección entre islas.
- **HUD Contextual:** Barra inferior centrada con 4 herramientas (`Construir`, `Moldear`, `Enlazar/Config`, `Inspección`), últimos 9 bloques y ayuda `[F1]` contextual.

---

## 2. Hallazgos Críticos de Física (Ronda 6)

| Auditoría | Hallazgo Medido | Impacto en Arquitectura |
| :--- | :--- | :--- |
| **`ROUND6_H2B_SPRING_AUDIT`** | La compresión de `~120 mm` en reposo estaba clavada en el tope (`travel = 0.14 m`). | Detectó que el montaje original carecía de suelo en el banco aislado (corregido en el informe siguiente). |
| **`ROUND6_SPRING_JOLT_VS_GODOT`** | **Con suelo:** en **GodotPhysics**, variar `k` de `2200` a `40000 N/m` mantiene `rel_y = 120.4 mm` (plano, sin fuerza elástica). En **Jolt**, escala correctamente `1/k` (`44.1 → 1.9 mm`). | Decisión empírica de fijar **Jolt Physics** como motor oficial (`project.godot`). |
| **`ROUND6_VELOCITY_SWEEP`** | A `20–83 m/s`, **GodotPhysics** entra en guiñada severa (`3.9–7.6 rad/s`) y colapsa velocidad; **Jolt** es estable (`0.02–0.11 rad/s`) pero se satura en `max_angular_velocity = 47.12 rad/s` (~16.5 m/s con `r=0.35 m`). | Justifica un backend **Arcade** sin cadenas rígidas multi-joint para alta velocidad. |

### Estado de `PHYSICS_TRACTION_JITTER_ISSUE`
- El prototipo `use_slip_control` (objetivo relativo al suelo con radios reales) mitiga gran parte del "efecto hielo" y la vibración a los ~3s, **a costa de perder potencia máxima**.
- Las banderas experimentales (`steer_deadzone`, `wheel_radius`, `slip_limit_ms`, `scale_steer_impulse_by_tick`, `freeze_friction`, H2-a/H2-b) permanecen resguardadas fuera de `main` en `stash@{0}` (`round6-experimental-driving-flags`).
- **Fix de dirección `A/D` en Simulación (`1ea60bc`):** Un probe empírico demostró que `SimDriveBackend` invertía el signo de `PARAM_MOTOR_TARGET_VELOCITY` en el `HingeJoint3D` de dirección (`D` giraba a izquierda `-0.73`). Corregido a `vel = steer_speed * joint_steer_val` y verificado junto con `Arcade`.

---

## 3. Deuda de Segunda Ronda (Bloques y Simulación)
- Más variantes de combustible (gasolina, diésel, biocombustible) y consumidores de agua/vapor para `375`.
- Nuevas geometrías de suspensión configurables desde `[C]` (doble horquilla, eje rígido).
- Renovación PBR/ORM de cabinas y vigas MVP restantes + conexión `ITEM_DUCT` con refinería fija del mapa.
- Recalibrar potencia máxima sobre `use_slip_control` en modo Simulación.

---

## 4. Documentos Fuente de Este Volumen
- [`ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md`](../roadmaps/ROADMAP_SEED_BLOCKS_CHAINS_HOSES.md)
- [`PLAN_MODULAR_COMBUSTION_ENGINES.md`](../roadmaps/PLAN_MODULAR_COMBUSTION_ENGINES.md)
- [`ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md`](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md)
- [`ROADMAP_BLOCKS_CHAINS_HOSES_EXECUTIVE.md`](../roadmaps/ROADMAP_BLOCKS_CHAINS_HOSES_EXECUTIVE.md)
- [`BRANCH_REPORT_blocks-engines-chains-hoses.md`](../reports/BRANCH_REPORT_blocks-engines-chains-hoses.md)
- [`ROUND6_H2B_SPRING_AUDIT.md`](../reports/ROUND6_H2B_SPRING_AUDIT.md)
- [`ROUND6_SPRING_JOLT_VS_GODOT.md`](../reports/ROUND6_SPRING_JOLT_VS_GODOT.md)
- [`ROUND6_VELOCITY_SWEEP.md`](../reports/ROUND6_VELOCITY_SWEEP.md)
- [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md)
- [`CURRENT_STATE_AND_ROUND2_HANDOFF.md`](../reports/CURRENT_STATE_AND_ROUND2_HANDOFF.md)
