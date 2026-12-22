# 🗺️ Mapa de Estado del Proyecto RSD

> **Fecha:** 2026-12-21
> **Rama:** `feature/arcade-a2-visual-polish` @ `16de686`
> **Referencia de diseño:** *Trailmakers* (sustituye a *Screw Drivers*)
> **Motor:** Godot `4.6.stable.mono.official.89cea1439` · Jolt Physics

Este documento es el mapa único de todos los frentes activos del proyecto: qué está
cerrado, qué está en curso, qué está pendiente y qué decisiones siguen abiertas.

**Cómo leer los estados:**

| Marca | Significado |
| :---: | :--- |
| ✅ | Cerrado y **verificado empíricamente** en esta sesión (exit code propio) |
| 🟢 | Implementado, verificado en sesiones anteriores, **no re-verificado ahora** |
| 🟡 | Implementado parcialmente / con limitaciones documentadas |
| 🔴 | Pendiente, no empezado o bloqueado por decisión |
| 🔒 | Congelado por contrato: no se toca sin reabrir la wave |

---

## 1. Inventario del Código

| Directorio | Archivos `.gd` | Rol |
| :--- | ---: | :--- |
| `core/` | 34 | Enums, datos de piezas, mallas, powertrain, validadores |
| `driving/` | 49 | Conducción, backends sim/arcade, bloques de fuerza, spawners |
| `map_editor/` | 32 | Editor de terreno, carreteras, agua, HUD |
| `ui/` | 12 | HUD, menús, paletas |
| `building/` | 11 | Construcción de piezas, historial, materiales |
| `water/` | 3 | `water_query`, `water_profile`, `water_volume` |
| `scenes/` | 5 | Setup de escena |
| `tests/` | 85 | 36 físicos + ~49 de lógica/UI/editor |

**Bloques de fuerza implementados:** 21 providers en `driving/blocks/`.

| Track | Carpeta | Archivos | PartTypes |
| :--- | :--- | ---: | :--- |
| T1 Propulsión | `propulsion/` | 7 | 380–384 |
| T2 Sustentación | `lift/` | 4 | 385–387 |
| T3 Aero | `aero/` | 5 | 388–390 |
| T4 Control | `control/` | 4 | 391–393 |
| T5 Lógica | `logic/` | 9 | 394–399 |

---

## 2. Frente: Arquitectura de Conducción (Sim vs Arcade)

**Objetivo:** dos modos de física conviviendo sobre el mismo vehículo, con un
contrato explícito y comparable.

| Elemento | Estado | Nota |
| :--- | :---: | :--- |
| `drive_backend.gd` (base) | 🔒 | Contrato abstracto |
| `sim_drive_backend.gd` | 🟢 | Física por ruedas, raycast real |
| `arcade_drive_backend.gd` | 🟢 | Un rigidbody, estilo Trailmakers |
| `arcade_drift_fx.gd` | 🟢 | Efectos de deriva |
| `SIM_VS_ARCADE_CONTRACT.md` | ✅ | Documentado y con test comparativo |
| `test_sim_vs_arcade_comparison` | ✅ | `EXIT=0` verificado |

**Decisión de arquitectura validada:** Trailmakers usa un `WeldGroup` por estructura
(un solo rigidbody). RSD ya hacía lo mismo en Arcade, así que la premisa se sostiene
y **no** se añadirán chasis flexibles.

**Objetivos vigentes:**
- Congelar los valores por defecto del backend (los bloques *suman*, nunca restan).
- Mantener la regresión de `16de686` en verde ante cada cambio.

---

## 3. Frente: Bloques de Fuerza (Wave 0 + T1–T5)

**Objetivo:** 20 bloques instalables con comportamiento físico real, no decorativo.

### Estado por track

| Track | PartTypes | Provider | Test | Estado |
| :--- | :--- | :--- | :--- | :---: |
| T1 Propulsión | 380–384 | jet, gimbal, cohete, hélice, thruster | `test_blocks_propulsion` | ✅ |
| T2 Sustentación | 385–387 | hover, globo, flotador | `test_blocks_lift` | ✅ |
| T3 Aero | 388–390 | alerón, deriva, spoiler | `test_blocks_aero` (20 checks) | ✅ |
| T4 Control | 391–393 | giroscopio, control aéreo, squeezer | `test_blocks_control` (25 checks) | ✅ |
| T5 Lógica | 394–399 | 3 sensores + AND/OR/NOT | `test_blocks_logic` (13 checks) | ✅ |
| Contrato | — | `force_provider` + `block_registry` | `test_blocks_wave0` | ✅ |

### Catálogo

Los 20 bloques están en `core/part_registry.gd` (ENGINES para 380–384,
SPECIALS para 385–399), accesibles desde el UI.

### Mallas y huella

| Aspecto | Estado | Detalle |
| :--- | :---: | :--- |
| Mallas procedurales | ✅ | `core/meshes/force_blocks_meshes.gd`, 20 formas |
| Footprint por pieza | ✅ | jet `1×1×3`, gimbal `2×2×2`, hover `2×1×2`, globo `2×2×2`, alerón `2×1×3`, deriva `1×3×2` |
| Retrocompatibilidad | ✅ | 48 pares (tipo × longitud) idénticos en contenido y orden contra la implementación previa |

**Bloques de 1×1×1 intencionales:** thruster (384), control aéreo (392), squeezer
(393) y los seis de lógica son bloques estándar por diseño.

### Defectos encontrados y corregidos en esta wave

| # | Defecto | Impacto | Corrección |
| :---: | :--- | :--- | :--- |
| 1 | Bloques renderizaban como bloque azul básico | Sin identidad visual | Rama de malla propia + fallback explícito |
| 2 | Bloques inertes en modo `sim` | No aplicaban fuerzas nunca | Hook añadido también en `vehicle_spawner` |
| 3 | Todos medían 1 bloque | Proporciones incorrectas | `footprint` por PartType |
| 4 | **Spoiler invertido aceleraba** 30 → 41.36 m/s | Exploit de propulsión infinita | El drag opone siempre el movimiento; test de regresión |
| 5 | `part_type if part_type != 0 else 391` | Enmascaraba fallos de registro como no-op silencioso | Guard `EXPECTED_PART_TYPE` + `configured` en telemetría |
| 6 | Aserción `types.is_empty()` del test de contrato | Estructuralmente incompatible con cualquier registro | Invariante de rango 380..399 |

---

## 4. Frente: Sistema de Agua

**Objetivo:** volúmenes de agua consultables, persistidos en el mapa y consumidos
por los bloques de flotación.

### Fases del roadmap (`ROADMAP_SEED_WATER_SYSTEM.md`)

| Fase | Contenido | Estado |
| :--- | :--- | :---: |
| **F1** | Núcleo de consulta (sin olas) | ✅ **Cerrado** |
| **F2** | Arrastre y corriente | ✅ **Cerrado** (`water/water_forces.gd`) |
| **F3** | Oleaje | ✅ **Cerrado** (`water/water_waves.gd` + shader) |
| **F4** | Presentación y peligro | ✅ **Cerrado** (splash, estela, hélices, aviso/reinicio) |

### Lo entregado en F1

| Componente | Archivo | Estado |
| :--- | :--- | :---: |
| Query | `water/water_query.gd` | ✅ |
| Perfil | `water/water_profile.gd` | ✅ |
| Volumen | `water/water_volume.gd` | ✅ |
| Herramienta de editor | `map_editor/water_tool.gd` | ✅ |
| Enum + wiring | `TerrainTool.WATER = 5` | ✅ |
| Botón HUD | "🌊 Agua" (6ª herramienta) | ✅ |
| Persistencia | clave `"water"` en `save_map`/`load_map` | ✅ |
| Migración del flotador | `buoyancy_provider._estimate_submersion()` | ✅ |
| Test | `test_water_volume` (35 aserciones) | ✅ |

### Contrato de contención (decisión fijada)

- La contención de `query_at()` es **sólo horizontal**: válido si la XZ cae en la
  huella, con independencia de la Y.
- `depth = level_y - y` en las tres regiones: positivo sumergido, `0` en la
  superficie, **negativo sobre ella**.
- `size.y` **no** acota la validez; sólo acota `submerged_fraction`.
- La contención se resuelve invirtiendo el transform del colisionador real, no con
  un AABB alineado a ejes — correcto para cualquier rotación, O(1).
- **Gate crítico:** los consumidores deben usar `is_submerged` / `depth > 0`, **no**
  `valid`. Un vehículo en el aire sobre el lago tiene `valid = true` con `depth`
  negativo y no debe recibir flotación.

### Limitaciones documentadas de F1

| Limitación | Consecuencia |
| :--- | :--- |
| El agua es invisible en el editor | Sólo telemetría en el HUD; falta preview translúcido |
| `_enter_tree()` dispara en el primer frame, no en `add_child()` | `find_for()` no resuelve hasta procesar un frame |
| `waves_enabled = false` por defecto | `_wave_offset()` es un hook que devuelve plano |
| `drag_linear`/`drag_quadratic`/`current_velocity` serializados sin consumidor | Reservados para F2 |

---

## 5. Frente: Editor de Terreno

**Objetivo:** edición de mundo con herramientas de esculpido, carreteras, vetas,
generación procedural, biomas y (nuevo) agua.

| Herramienta | Estado | Test |
| :--- | :---: | :--- |
| Esculpido (Sculpt) | 🟢 | `test_voxel_brushes` |
| Carreteras (Road) | 🟢 | `test_terrain_tools_and_road_network` |
| Vetas minerales | 🟢 | `test_surface_physics_and_mineral_extraction` |
| Generación procedural | 🟢 | — |
| Bioma / suelo | 🟢 | `test_surface_physics_and_mineral_extraction` |
| **Agua** | ✅ | `test_water_volume` |

### Defectos encontrados

| # | Defecto | Estado |
| :---: | :--- | :---: |
| 1 | Agente sustituyó `_road_editor_elevate()` por `elevate_selected()` directo | ✅ **Revertido**: se saltaba `_apply_road_edit_with_undo`, perdiendo el undo de Shift+rueda |
| 2 | `Array[Dictionary]` en `road_network_tool.gd:596` | 🔴 **Preexistente**, confirmado con stash sobre HEAD limpio. El test devuelve `EXIT=0` pese al `SCRIPT ERROR` |
| 3 | `project.godot` declara `4.7` con binario `4.6` | 🔴 Pendiente |

---

## 6. Frente: Powertrain y Mecánicas de Motor

| Componente | Estado | Test |
| :--- | :---: | :--- |
| `powertrain_solver` | 🟢 | `test_powertrain` |
| Motor modular de combustión | 🟢 | `test_modular_combustion_engine`, `test_engine_torque_ramps` |
| Transmisión / embrague | 🟢 | `test_chain_drivetrain` |
| Frenos y freno motor | ✅ | `test_brakes_and_engine_brake` |
| Consumo de combustible | 🟢 | `test_fuel_consumption_system` |
| Pistones (actuador, subcuerpo, telescópico) | 🟢 | 3 tests |
| Suspensión (cardan, trofeo) | 🟢 | 2 tests |
| Orugas / tank tracks | 🟢 | `test_tank_tracks_terrain` |

---

## 7. Frente: Fábrica y Logística

| Componente | Estado | Test |
| :--- | :---: | :--- |
| Bloques de fábrica | 🟢 | `test_factory_blocks` |
| Cinta transportadora | 🟢 | `test_factory_conveyor_in_out` |
| Pipeline MVP | 🟢 | `test_factory_pipeline_mvp` |
| Producción de placas | 🟢 | `test_factory_plate_production` |
| Venta y almacenamiento | 🟢 | `test_factory_sell_and_storage` |

---

## 8. Frente: Construcción y Blueprints

| Componente | Estado | Test |
| :--- | :---: | :--- |
| Micro-vóxeles (huella, grafo, mallas, powertrain) | 🟢 | 4 tests |
| Blueprints | 🟢 | `test_blueprints` |
| Sistema de espejo | 🟢 | `test_mirror_system` |
| Validación de vehículo | 🟢 | `test_vehicle_validator` |
| Chisel / extender / undo | 🟢 | `test_chisel_extender_and_undo` |
| Menú radial y HUD | 🟢 | `test_radial_menu_and_cleaned_hud` |
| Guardado de tamaño de rueda | 🟢 | `test_wheel_resize_save_load` |

---

## 9. Estado de Git

| Métrica | Valor |
| :--- | ---: |
| Archivos staged (bloques, auditados) | **89** |
| Archivos unstaged (agua, esta sesión) | 53 |
| Rama | `feature/arcade-a2-visual-polish` |
| Último commit | `16de686` |
| Commits realizados en esta sesión | **0** |

**Archivos ajenos que deben quedar fuera de cualquier commit de feature:**
`addons/godot_ai/*`, `addons/zylann.voxel/*`, `assets/props/*.glb.import`,
`project.godot`, `.gitignore`, `.zcode/`, y los tests de diagnóstico de Ronda 6
(`static_vehicle_audit.gd`, `test_traction_diagnosis.gd`,
`test_velocity_envelope.gd`, `traction_csv_logger.gd`).

---

## 10. Decisiones Abiertas

| ID | Decisión | Estado | Recomendación |
| :--- | :--- | :--- | :--- |
| **D1** | ¿El drag del spoiler se invierte con el montaje? | Abierta | **No.** Oponerse al movimiento es la única lectura coherente; ya evitó un exploit |
| **D2** | `PART_STEER_SQUEEZER` (393) calcula `steer_scale` pero no lo aplica al steering | ✅ **Resuelta** | Canal `get_steer_scale()` en `ForceProvider`, cableado en `DriveController` → `SimDriveBackend` y `ArcadeDriveBackend` |
| **D3** | Detección de agua | ✅ **Resuelta** por F1 | `WaterVolume.query_at` es la autoridad única |
| **D4** | Contención vertical del agua | ✅ **Resuelta** | Huella horizontal, Y ilimitada, `size.y` sólo para `submerged_fraction` |
| **D5** | `project.godot` declara `4.7`, binario es `4.6` | ✅ **Resuelta** | Actualizado a `4.6` en `project.godot:20` |

---

## 11. Deuda Técnica Conocida

| # | Tema | Motivo |
| :---: | :--- | :--- |
| 1 | Metas de rendimiento a alta velocidad (`MPH/100 yd`) | Sin baseline medido |
| 2 | HUD de telemetría de bloques | Depende de T5 (señales) |
| 3 | Aero por bloque vs aero global | T3 decidió por bloque; revisar coherencia |
| 4 | Paridad completa de lógica (78 bloques en Trailmakers) | Sólo 6 reservados |
| 5 | Vasos comunicantes hidráulicos | Sin marca de paridad |
| 6 | Componentes de montacargas / pallet | Sin caso de uso |
| 7 | Deflexión torsional (chasis flexibles) | Contradice el cuerpo rígido único |
| 8 | `Array[Dictionary]` en `deserialize_roads` | ✅ Resuelto (`road_network_io.gd:83` + guard en `run_all_tests.ps1`) |
| 9 | Preview visual del agua en el editor | ✅ Resuelto (`WaterSurfaceMesh` translúcido en `water_volume.gd`) |
| 10 | Agente de agua dejó `dbg_tmp.gd` en la raíz | ✅ Eliminado |

---

## 12. Ruta por Delante

### Corto plazo (cierra lo abierto)

1. **D2** — Cablear `steer_scale` al steering real.
2. **D5** — Resolver el desajuste 4.7/4.6.
3. **Deuda 8** — Corregir el `Array[Dictionary]` y endurecer el test para que no
   devuelva verde con errores de script.
4. **Deuda 9** — Preview translúcido del agua en el editor.

### Medio plazo (siguiente wave)

5. **Agua F2** — Arrastre y corriente. Los campos ya están serializados y sin
   consumidor; es el paso natural.
6. **Agua F3** — Oleaje.
7. **Agua F4** — Presentación y peligro.

### Largo plazo

8. Actualizar las métricas de rendimiento con un baseline real.
9. Evaluar paridad adicional de lógica si aparece un caso de uso.

---

## 13. Regla de Oro del Proyecto

> **Ningún estado se declara cerrado sin un exit code propio.**
>
> En esta sesión un test devolvió `EXIT=0` con un `SCRIPT ERROR` de tipos
> (defecto preexistente), y otro devolvió verde porque el script nunca cargó.
> Ambos casos se detectaron leyendo la salida completa, no el código de salida.
> La verificación incluye siempre: exit code **y** ausencia de `SCRIPT ERROR` /
> `Parse Error` en la salida.
