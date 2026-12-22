# 🧩 Partición Paralela del Roadmap (Wave 0 + 5 Tracks)

> **Fecha:** 2026-12-21
> **Base:** `feature/arcade-a2-visual-polish` @ `16de686`
> **Estado:** **Wave 0 + Wave 1 (T1..T5) COMPLETADAS y verificadas.**
> **Objetivo:** repartir el trabajo de paridad Trailmakers entre varios agentes **sin que se pisen los archivos**.
> **Predecesor:** [`TRAILMAKERS_RECON_REPORT.md`](../reports/TRAILMAKERS_RECON_REPORT.md)

---

## 0. Por qué hace falta una Wave 0

Antes de repartir medí el acoplamiento real del repo. El problema no es dividir features, es que **casi todas necesitan tocar los mismos archivos**:

| Archivo | Consumidores | Rol |
| :--- | ---: | :--- |
| `core/part_enums.gd` | 27 | Declaración de `PartType` |
| `core/part_data.gd` | todos los spawners | Tabla de física por pieza |
| `driving/spawner/spawner_arcade_builder.gd` | modo Arcade | Ensamblaje del vehículo |
| `driving/drive_controller.gd` | ambos modos | Tick físico compartido |
| `core/part_mesh_factory.gd` | build + drive | Malla visual por pieza |

Si cinco agentes empiezan a la vez editando `part_enums.gd`, el merge es inviable. Por eso:

**Wave 0 congela el contrato una vez, en serie. Después los 5 tracks trabajan en carpetas disjuntas.**

---

## 1. Wave 0 — Congelación de contrato (✅ COMPLETADA)

Ejecutada en esta sesión. Entrega definitiva:

| Archivo | Estado | Contenido |
| :--- | :--- | :--- |
| `core/part_enums.gd` | modificado | 20 `PartType` nuevos, rango `380..399`, con dueño por track |
| `core/part_data.gd` | modificado | `PhysicsProps` + `force_output`, `curve_speed`, `effect_radius`; tabla `_build_force_blocks()` |
| `driving/blocks/force_provider.gd` | **nuevo** | Contrato base: `setup()`, `apply(delta, state)`, `get_telemetry()` + helpers |
| `driving/blocks/block_registry.gd` | **nuevo** | `register()`, `build_for()`, `setup_all()`, `tick_all()` |
| `driving/blocks/{propulsion,lift,aero,control,logic}/*_blocks.gd` | **nuevos** | 5 módulos con `register_blocks()` vacío y líneas comentadas |
| `driving/spawner/spawner_arcade_builder.gd` | modificado | Hook único al final de `build_arcade_vehicle()` |
| `driving/drive_controller.gd` | modificado | `block_providers` + `set_block_providers()` + tick en `_physics_process` |
| `tests/physical/test_blocks_wave0.gd` | **nuevo** | Test de contrato (6 verificaciones) |

### Propiedad de IDs

```
380 PART_JET_ENGINE      T1
381 PART_JET_GIMBAL      T1
382 PART_ROCKET_ENGINE   T1
383 PART_PROP_BLOCK      T1
384 PART_THRUSTER_SPACE  T1
385 PART_HOVER_BLOCK     T2
386 PART_AIR_BALLOON     T2
387 PART_BUOYANCY_FLOAT  T2
388 PART_AILERON         T3
389 PART_WING_FIN        T3
390 PART_SPOILER         T3
391 PART_GYRO_STABILIZER T4
392 PART_AIR_CONTROL     T4
393 PART_STEER_SQUEEZER  T4
394 PART_SENSOR_SPEED    T5
395 PART_SENSOR_ANGLE    T5
396 PART_SENSOR_ALTITUDE T5
397 PART_LOGIC_AND       T5
398 PART_LOGIC_OR        T5
399 PART_LOGIC_NOT       T5
```

**Contrato de uso:** un track solo descomenta sus líneas en su `*_blocks.gd` y crea archivos en **su** carpeta. Nunca edita `part_enums`, `part_data`, los spawners ni `drive_controller`.

### Estado verificado

```
=== Wave 0 Contract Test ===
  [OK] 20 PartTypes nuevos reservados (380..399)
  [OK] PartData devuelve props dedicadas para 380..399
  [OK] BlockRegistry arranca vacío (no-op seguro)
  [OK] Los 5 módulos de track existen y exponen register_blocks()
  [OK] ForceProvider aplica fuerza real (Δv_y = 8.306 m/s)
[PASS] Wave 0 contract OK
```

Regresión (sin cambios de comportamiento en vehículos actuales):

| Suite | Resultado |
| :--- | :--- |
| `test_arcade_mode_trailmakers.gd` | PASS |
| `test_sim_vs_arcade_comparison.gd` | PASS |
| `test_core.gd` | PASS |
| `test_powertrain.gd` | PASS |
| `test_brakes_and_engine_brake.gd` | PASS |

---

## 2. Los 5 Tracks Paralelos

Cada track es **dueño exclusivo** de su carpeta y su test. Cero solape de archivos.

### T1 — Propulsión

| | |
| :--- | :--- |
| **Carpeta** | `driving/blocks/propulsion/` |
| **PartTypes** | 380, 381, 382, 383, 384 |
| **Test** | `tests/physical/test_blocks_propulsion.gd` |
| **Depende de** | Wave 0 (nada más) |

**Alcance:** empuje axial constante o con curva de caída por velocidad. `PART_JET_GIMBAL` añade vectorización por input. `PART_PROP_BLOCK` escala empuje con RPM del pool global.

**Aceptación:** un chasis con 1 jet + 4 ruedas acelera más rápido que sin jet; un chasis sin ruedas con 2 jets despega hacia arriba si apuntan abajo.

**Riesgo:** bajo. No necesita raycast ni estado compartido.

---

### T2 — Sustentación y Flotación

| | |
| :--- | :--- |
| **Carpeta** | `driving/blocks/lift/` |
| **PartTypes** | 385, 386, 387 |
| **Test** | `tests/physical/test_blocks_lift.gd` |
| **Depende de** | Wave 0 + `surface_material_detector` |

**Alcance:** `PART_HOVER_BLOCK` hace raycast hacia abajo y aplica `k·(altura_ideal − distancia)`. `PART_AIR_BALLOON` aplica empuje vertical constante. `PART_BUOYANCY_FLOAT` usa `BuoyancyValidator` (ya existe en `core/validators/`) para el volumen sumergido.

**Aceptación:** un chasis con 4 hover mantiene altura estable sobre suelo plano; al apagarse cae.

**Riesgo:** medio. El hover necesita raycast con exclusión del propio chasis y no debe oscilar. `buoyancy_validator.gd` ya existe: hay que decidir si se envuelve o se extiende — **decisión del dueño del track, documentada en su PR**.

---

### T3 — Superficies Aerodinámicas de Control

| | |
| :--- | :--- |
| **Carpeta** | `driving/blocks/aero/` |
| **PartTypes** | 388, 389, 390 |
| **Test** | `tests/physical/test_blocks_aero.gd` |
| **Depende de** | Wave 0 + `FluidStats` |

**Alcance:** `PART_AILERON` genera par de alabeo proporcional a input lateral y `v²`. `PART_WING_FIN` genera par de guiñada. `PART_SPOILER` añade downforce y drag.

**Aceptación:** un vehículo a 30 m/s con dos ailerons opuestos balancea hacia el lado del input.

**Riesgo:** medio-alto. Hoy `FluidStats` es **global**; este track trabaja por bloque sin romper el cálculo global existente.

---

### T4 — Control y Game Feel

| | |
| :--- | :--- |
| **Carpeta** | `driving/blocks/control/` |
| **PartTypes** | 391, 392, 393 |
| **Test** | `tests/physical/test_blocks_control.gd` |
| **Depende de** | Wave 0 |

**Alcance:** mueve comportamiento que hoy vive dentro de `ArcadeDriveBackend` a bloques instalables:
- `PART_GYRO_STABILIZER` → auto-enderezado (par hacia `up` con damping).
- `PART_AIR_CONTROL` → par aéreo en yaw/pitch.
- `PART_STEER_SQUEEZER` → recorte del ángulo de dirección a alta velocidad.

**Regla dura:** el backend **conserva** sus valores por defecto. Los bloques **suman**. Ningún vehículo existente cambia de comportamiento.

**Aceptación:** un plano sin estos bloques se comporta idéntico a hoy (regresión); con ellos, la respuesta mejora medible.

**Riesgo:** alto. Es el único track que roza lógica existente. Requiere que la regresión de `16de686` siga en verde.

---

### T5 — Lógica y Sensores

| | |
| :--- | :--- |
| **Carpeta** | `driving/blocks/logic/` |
| **PartTypes** | 394..399 |
| **Test** | `tests/physical/test_blocks_logic.gd` |
| **Depende de** | Wave 0 + `SignalBus` (a crear por este track) |

**Alcance:** sensores que escriben señales y compuertas que las combinan. **No aplican fuerzas.**

**Aceptación:** un `PART_SENSOR_SPEED` reporta la velocidad correcta en telemetría; una compuerta AND combina dos sensores.

**Riesgo:** alto y **el más grande en volumen**. Trailmakers tiene 78 bloques de lógica. Se recomienda empezar con los 6 reservados y **no** prometer paridad completa en esta wave.

---

## 3. Matriz de Propiedad de Archivos

| Archivo | T1 | T2 | T3 | T4 | T5 |
| :--- | :-: | :-: | :-: | :-: | :-: |
| `driving/blocks/propulsion/` | ✅ | | | | |
| `driving/blocks/lift/` | | ✅ | | | |
| `driving/blocks/aero/` | | | ✅ | | |
| `driving/blocks/control/` | | | | ✅ | |
| `driving/blocks/logic/` | | | | | ✅ |
| `tests/physical/test_blocks_propulsion.gd` | ✅ | | | | |
| `tests/physical/test_blocks_lift.gd` | | ✅ | | | |
| `tests/physical/test_blocks_aero.gd` | | | ✅ | | |
| `tests/physical/test_blocks_control.gd` | | | | ✅ | |
| `tests/physical/test_blocks_logic.gd` | | | | | ✅ |
| `driving/blocks/force_provider.gd` | 🔒 | 🔒 | 🔒 | 🔒 | 🔒 |
| `driving/blocks/block_registry.gd` | 🔒 | 🔒 | 🔒 | 🔒 | 🔒 |
| `core/part_enums.gd` | 🔒 | 🔒 | 🔒 | 🔒 | 🔒 |
| `core/part_data.gd` | 🔒 | 🔒 | 🔒 | 🔒 | 🔒 |
| spawners / `drive_controller.gd` | 🔒 | 🔒 | 🔒 | 🔒 | 🔒 |

🔒 = congelado por Wave 0. Si un track cree que necesita tocarlo, **para y avisa**: significa que el contrato tiene un hueco.

---

## 4. Cómo lanzar a los agentes

Cada agente recibe un prompt con esta forma:

```
Trabajas en el track <TN> del proyecto RSD en
C:\Users\cesar\Desktop\games\demos - copia\GodotProjects\01_Prototypes\proyecto-derivados\RSD

Lee docs/roadmaps/ROADMAP_PARALLEL_PARTITION.md, sección <TN>, y
docs/reports/TRAILMAKERS_RECON_REPORT.md.

Wave 0 ya está hecho. Eres dueño EXCLUSIVO de:
  - driving/blocks/<track>/
  - tests/physical/test_blocks_<track>.gd

NO toques: core/part_enums.gd, core/part_data.gd,
driving/spawner/*, driving/drive_controller.gd, ni las carpetas
de otros tracks. Si crees que necesitas tocarlos, PARA y explica por qué.

Implementa los PartTypes <ids> siguiendo el contrato de
driving/blocks/force_provider.gd. Añade tu línea a <track>_blocks.gd.

Verifica con:
  & "$godot" --headless --script tests/physical/test_blocks_<track>.gd
  & "$godot" --headless --script tests/physical/test_blocks_wave0.gd
  & "$godot" --headless --script tests/physical/test_arcade_mode_trailmakers.gd
```

**Binario de Godot (ruta verificada):**
```
C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe
```

---

## 5. Orden de Aterrizaje Recomendado

Los 5 tracks pueden ir en paralelo, pero el **merge** conviene en este orden porque reduce conflictos de verificación:

1. **T1 Propulsión** — más simple, valida el contrato en condiciones reales.
2. **T4 Control** — valida que la regresión no se rompe.
3. **T2 Sustentación** — independiente.
4. **T3 Aero** — requiere `FluidStats`, más delicado.
5. **T5 Lógica** — el más voluminoso, último.

---

## 6. Criterio de Cierre de la Wave

La wave se considera cerrada cuando:

- [x] Los 5 `test_blocks_<track>.gd` pasan en verde.
- [x] `test_blocks_wave0.gd` sigue pasando (el contrato no se degradó).
- [x] `test_arcade_mode_trailmakers.gd` y `test_sim_vs_arcade_comparison.gd` siguen pasando (sin regresión).
- [x] Ningún track editó los archivos 🔒 (verificado: 218 líneas añadidas, 0 eliminadas en total).
- [x] Los 20 bloques están en el catálogo (`PartRegistry`), accesibles desde el UI.

### Resultado verificado (2026-12-21)

| Suite | Resultado |
| :--- | :--- |
| `test_blocks_wave0` | EXIT=0 |
| `test_blocks_propulsion` (T1) | EXIT=0 |
| `test_blocks_lift` (T2) | EXIT=0 |
| `test_blocks_aero` (T3) | EXIT=0 — 20 comprobaciones |
| `test_blocks_control` (T4) | EXIT=0 |
| `test_blocks_logic` (T5) | EXIT=0 — 13 comprobaciones |
| `test_arcade_mode_trailmakers` | EXIT=0 |
| `test_sim_vs_arcade_comparison` | EXIT=0 |
| `test_powertrain` | EXIT=0 |
| `test_core` | EXIT=0 |
| `test_brakes_and_engine_brake` | EXIT=0 |

**Inventario:** 20 providers (21 archivos `*_provider.gd`, uno de ellos base compartido de lógica).

### Bug encontrado en auditoría (corregido)

Un spoiler montado invertido **aceleraba** el vehículo de 30 a 41.36 m/s: el provider aplicaba el signo de montaje también al drag, convirtiendo un elemento de frenado en propulsor. Corregido en `spoiler_provider.gd` — el drag ahora opone siempre el movimiento. Añadido test de regresión (`_test_spoiler_inverted_drag_is_opposing`) que verifica `speed_after <= speed_before`.

### Catálogo

Los 20 bloques se registraron en `core/part_registry.gd`:
- **ENGINES (3):** 380..384 — jet, gimbal, cohete, hélice, thruster.
- **SPECIALS (4):** 385..399 — hover, globo, flotador, alerón, deriva, spoiler, giroscopio, control aéreo, asistencia de dirección, 3 sensores, 3 compuertas lógicas.

---

## 7. Decisiones de Diseño Pendientes (requieren visto bueno)

### D1 — Drag del spoiler y el signo de montaje

**Situación:** un spoiler montado al revés genera *sustentación* en vez de downforce (correcto, es una superficie aerodinámica). La pregunta es si el **drag** también debe invertirse con el montaje.

**Estado actual:** el drag NO se invierte. Oponerse al movimiento es la única lectura físicamente coherente, y evitar el exploit de propulsión infinita.

**A decidir:** si se quiere que un spoiler invertido *propulse* (como un ala en configuración de empuje), habría que introducir un bloque separado en vez de reutilizar el spoiler. Recomendación: mantener el comportamiento actual.

### D2 — `PART_STEER_SQUEEZER` (393) está desconectado del steering real

**Situación:** el provider calcula el factor de recorte (`steer_scale`) y lo publica por telemetría, pero **no modifica el ángulo de dirección**. Cablearlo requiere tocar `drive_controller.apply_steering()` o `arcade_drive_backend.gd`, que estaban congelados durante la wave.

**Estado actual:** la pieza existe, se instala y reporta valores correctos (1.0 a baja velocidad → 0.55 a alta), pero no tiene efecto en la conducción.

**A decidir:** (a) abrir un mini-track de integración que añada un canal `steer_scale` al contrato y lo aplique en `apply_steering`; (b) dejarlo como bloque decorativo/telemetría hasta la próxima wave.

### D3 — Detección de agua para `PART_BUOYANCY_FLOAT` (387)

**Situación:** el proyecto no tiene un detector de agua de runtime. El provider estima inmersión con tres sondas (`raycast` abajo, `raycast` arriba, `intersect_point`) contra colisionadores que lleven `meta is_water = true`, `meta surface_type ∈ {water, sea, lake, river, ocean}`, o estén en el grupo `"water"`.

**Estado actual:** funciona si el contenido de agua se marca así. No hay agua en el proyecto todavía, así que el bloque está inerte hasta que exista.

**A decidir:** (a) crear un `WaterVolume` con API de profundidad explícita y que el provider la consuma; (b) mantener la convención de metadatos y documentarla para quien cree los mapas.

---

## 8. Deuda Conocida Fuera de Alcance

Estos puntos **no** son parte de la wave y deben quedar registrados:

| # | Tema | Motivo |
| :--- | :--- | :--- |
| 1 | Metas de rendimiento a alta velocidad (`MPH/100 yd`, `MPH/200 yd`) | Sin baseline medido todavía |
| 2 | HUD de telemetría de bloques | Depende de T5 (señales) |
| 3 | Aero por bloque vs aero global | T3 decide; documentar la decisión |
| 4 | Paridad completa de lógica (78 bloques) | Fuera de alcance: solo 6 reservados |
| 5 | Vasos comunicantes hidráulicos entre depósitos | Sin marca de paridad; requiere diseño propio |
| 6 | Componentes de montacargas / pallet | Sin caso de uso en RSD |
| 7 | Deflexión torsional (chasis flexibles) | Va contra la premisa de cuerpo rígido único del Arcade |
