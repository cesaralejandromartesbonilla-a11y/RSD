# 🌊 Semilla: Sistema de Agua y Flotabilidad (Referencia: *Trailmakers*)

> **Fecha:** 2026-12-21
> **Estado:** Documento semilla — **NO es un contrato cerrado**.
> **Resuelve:** Decisión D3 de [`ROADMAP_PARALLEL_PARTITION.md`](ROADMAP_PARALLEL_PARTITION.md) (detección de agua para `PART_BUOYANCY_FLOAT`, id 387).
> **Referencia:** [`TRAILMAKERS_RECON_REPORT.md`](../reports/TRAILMAKERS_RECON_REPORT.md) §2.1.
> **Bloque dependiente:** `driving/blocks/lift/buoyancy_provider.gd` (implementado en Wave 1, hoy inerte).

---

## 0. Problema

`buoyancy_provider.gd` estima la inmersión con tres sondas geométricas contra colisionadores marcados con:

- `meta is_water = true`, o
- `meta surface_type ∈ {water, sea, lake, river, ocean}`, o
- pertenencia al grupo `"water"`.

Ese contrato **no existe en el proyecto**. No hay agua en ningún mapa, ni una clase que la represente, ni documentación para quien cree mapas. La consecuencia es que el flotador está implementado y es inerte: parece roto.

Hay un problema adicional de diseño: las tres sondas son una **heurística**. Un `intersect_point` no puede distinguir "estoy a 2 cm de la superficie" de "estoy a 10 m de profundidad" cuando el rayo nace dentro del volumen. El provider lo compensa asumiendo inmersión plena, que es una aproximación, no una medición.

**Objetivo de este documento:** definir una fuente de verdad para el agua que el provider consulte en O(1), en vez de inferirla.

---

## 1. Qué hace la referencia (evidencia de Trailmakers)

Extraído de `global-metadata.dat` (221.379 nombres de tipo/miembro). No es decompilación; es inventario de API observable.

### 1.1 Volumen de agua

| Símbolo | Lectura |
| :--- | :--- |
| `WaterVolumeMesh` | El agua es una **malla de volumen**, no un plano infinito. |
| `WaterLevelData`, `WaterLevelType`, `WaterLevelTypeData` | El nivel tiene **tipos** (probablemente calma/oleaje/peligrosa), no un solo float. |
| `WaveArea`, `WaveAreaCollection_Fast`, `WaveArea_Server/_Client` | Zonas de oleaje con **colección optimizada** y **replicación por red**. |
| `WaterSurfacePos`, `WaterSurfaceOffset`, `CurrentFlatWaterHeight` | Hay una altura plana de referencia **y** un offset de superficie: el agua no es estática. |
| `DistanceToWaterSurface` | **API explícita** para consultar distancia a la superficie — exactamente lo que hoy estimamos con raycasts. |
| `CheckIsBoundsTouchingWater`, `CheckIsAllBoundsTouchingWater` | Consultas por **AABB**, no por punto. Distinguen “toca” de “está completamente dentro”. |
| `ComputeIsInWater`, `ComputeIsUnderWater`, `CheckWaterLevel` | Separación explícita entre **in-water** y **under-water**. Son estados distintos. |
| `DefaultWaterHeight`, `CanSetWaterLevel` | El nivel es configurable por escena. |

### 1.2 Flotabilidad

| Símbolo | Lectura |
| :--- | :--- |
| `Buoyancy`, `BuoyancyMap`, `BuoyancyBoxReduce` | Flotabilidad agregada por **mapa de cajas**, no por bloque individual. `BuoyancyBoxReduce` sugiere que **reducen** el número de cajas para el cálculo (LOD físico). |
| `Buoyancy_Block`, `Buoyancy_Block_Corner` | Cada bloque aporta **esquinas** de flotabilidad, no un centro. Esto es coherente con calcular un par y no solo una fuerza. |
| `CalculateOceanMagnitude`, `CalculateOceanMagnitudeJob` | Jobificado: la ola se evalúa en paralelo para muchos puntos. |
| `AllowUnderwaterSubmersion`, `CanBeUnderWater`, `AllowBuildingUnderWater` | Hay permisos explícitos: no todo puede sumergirse ni construirse bajo el agua. |
| `DangerousWater`, `BuildUnavailableInDangerousWaterMessage` | Existe agua que **mata** y bloquea la construcción. Es un tipo de nivel, no un booleano. |

### 1.3 Arrastre y respuesta

| Símbolo | Lectura |
| :--- | :--- |
| `GlobalWaterDragPow`, `WaterDragModHack`, `WaterDragModHack_JobSystem_Linear` | El drag acuático tiene un **exponente global** y variantes lineal/jobificada. Confirma que Trailmakers también tiene hacks de ajuste empírico documentados por nombre. |
| `CalculateFloatDragSensitivity` | Hay un criterio de sensibilidad al drag de flotación, no un coeficiente fijo. |
| `DoImpactOnWaterSurface`, `DoAboveWaterImpact`, `WaveCollisionSplashPoint` | **Impacto** al entrar al agua: splash, no solo fuerzas. |
| `AddWaveHeightAndHorizontalVelocity`, `AddWaveHorizontalDisplacement` | La ola aporta **velocidad horizontal**, no solo altura vertical. |
| `Swim*` (grupo propio), `CharacterJetpackSettings` | El agua afecta también al personaje a pie. |

### 1.4 Oleaje

| Símbolo | Lectura |
| :--- | :--- |
| `CircularWaveCount/Height/MagnitudeCurve/AngularVelocity/RotationOffset/Shape` | Las olas son **circulares superpuestas**, parametrizadas por forma y curva de magnitud. |
| `WaveNoise`, `WaveLength`, `WaveEvaluations` | Hay una fuente de ruido evaluada (probablemente Perlin) para la irregularidad. |
| `OnWaveSettingsChanged`, `AllowChangingWaves` | Las olas son **dinámicas en runtime** (`WaveDLC`, `WaveSettingsRequiringDLC`). |
| `OceanSplashiness`, `OceanFoaminess`, `OceanSurfaceColor`, `OceanDeepColor` | Parámetros visuales separados de la física. |

---

## 2. Principio de diseño para RSD

Trailmakers resuelve esto con un volumen que **responde consultas**. Nuestra versión debe hacer lo mismo, en la escala de RSD.

### 2.1 Regla rectora

> **Un solo `WaterVolume` por escena responde todas las consultas de agua. Ningún bloque, vehículo ni efecto infiere el agua por raycast.**

La razón es doble:
1. **Correctitud.** Un raycast no puede medir profundidad cuando el origen está dentro del volumen.
2. **Coste.** N bloques × M sondas por frame es O(N·M) raycasts. Un `WaterVolume` evalúa la superficie una vez por frame y responde en O(1).

### 2.2 Qué NO copiar

- **Olas circulares superpuestas con DLC.** El sistema de Trailmakers es su capa de contenido vendible. RSD necesita agua jugable, no un océano.
- **`BuoyancyMap` por vehículo.** Optimización para cientos de estructuras en pantalla. RSD tiene uno o dos vehículos.
- **Permisos separados para cada acción** (`AllowBuildingUnderWater`, `AllowUnderwaterSubmersion`, `CanBeUnderWater`). Una bandera por `WaterVolume` basta.

---

## 3. Arquitectura propuesta

### 3.1 Piezas nuevas

```
water/
├── water_volume.gd          # Nodo principal. Autoridad única.
├── water_profile.gd         # Recurso: parámetros (nivel, olas, peligro)
└── water_query.gd           # Resultado tipado de una consulta (RefCounted)
```

### 3.2 `WaterVolume` — contrato

`WaterVolume extends Area3D` (o `Node3D` con un `Area3D` hijo para detección de entrada).

```gdscript
class_name WaterVolume
extends Area3D

## Perfil de agua: nivel, olas, peligro, arrastre.
@export var profile: WaterProfile

## Altura de la superficie en un punto del mundo, en metros.
## HOY: nivel plano + desplazamiento de ola si `profile.waves_enabled`.
func surface_height_at(world_pos: Vector3) -> float

## Consulta completa: profundidad, estado y velocidad del fluido.
## Una sola llamada resuelve todo lo que un bloque necesita en un tick.
func query_at(world_pos: Vector3) -> WaterQuery

## ¿Este punto está bajo la superficie?
func is_submerged(world_pos: Vector3) -> bool

## Velocidad horizontal del agua en ese punto (corriente / ola).
func current_at(world_pos: Vector3) -> Vector3

## Fracción sumergida de un AABB (0..1). Necesaria para flotación por caja.
func submerged_fraction(aabb_world: AABB) -> float
```

### 3.3 `WaterQuery` — resultado

```gdscript
class_name WaterQuery
extends RefCounted

var valid: bool = false         # ¿Hay agua en este punto?
var depth: float = 0.0          # Metros bajo la superficie (negativo = sobre ella)
var is_underwater: bool = false # depth > 0
var surface_y: float = 0.0      # Altura absoluta de la superficie
var surface_normal: Vector3 = Vector3.UP  # Útil para olas inclinadas
var current: Vector3 = Vector3.ZERO       # Velocidad horizontal del agua
var is_dangerous: bool = false  # Agua que daña / bloquea construcción
```

**Decisión clave:** `depth` es **negativo cuando se está por encima**. Eso permite que hover y flotador compartan el mismo dato sin ramas.

### 3.4 `WaterProfile` — recurso

```gdscript
class_name WaterProfile
extends Resource

@export var level_y: float = 0.0
@export var is_dangerous: bool = false

@export_group("Oleaje")
@export var waves_enabled: bool = false
@export var wave_height: float = 0.35      # Amplitud (m)
@export var wave_length: float = 12.0      # Longitud de onda (m)
@export var wave_speed: float = 1.2        # Desplazamiento de fase (m/s)
@export var wave_noise: FastNoiseLite      # Irregularidad (ref. WaveNoise)

@export_group("Respuesta")
@export var drag_linear: float = 1.6       # Coef. de arrastre sumergido
@export var drag_quadratic: float = 0.05   # Término v² (calibrado para no volar la sim)
@export var current_velocity: Vector3 = Vector3.ZERO
```

---

## 4. Cómo se conecta con lo que ya existe

### 4.1 `buoyancy_provider.gd` (387)

**Cambio quirúrgico:** sustituir `_estimate_submersion()` por una consulta al volumen. El resto del provider (fuerza proporcional a la fracción sumergida, damping vertical) se conserva.

```gdscript
func _estimate_submersion() -> float:
    var vol := WaterVolume.find_in_scene(chassis)
    if vol == null:
        return 0.0                      # Sin agua: comportamiento actual (inerte)
    var world_pos: Vector3 = chassis.global_transform * local_pos
    var q := vol.query_at(world_pos)
    if not q.valid or not q.is_underwater:
        return 0.0
    return clampf(q.depth, 0.0, _radius)
```

**Contrato de compatibilidad:** si no hay `WaterVolume`, el provider sigue siendo inerte y **no rompe nada**. Cero regresión.

**Mejora opcional (fase posterior):** usar `submerged_fraction(aabb)` en vez de `depth` puntual, para que un bloque grande a medio sumergir reciba empuje proporcional al volumen real sumergido — exactamente lo que hace `CheckIsBoundsTouchingWater` en la referencia.

### 4.2 Detección desde cualquier bloque

`WaterVolume.find_in_scene(node)` debe usar el grupo `"water"` (convención que ya usa el provider) para localizar el volumen activo. Si hay varios, gana el más cercano que contenga el punto.

### 4.3 Vehículo

- **Arrastre:** `DriveController` ya aplica `fluid_stats` (aire). El agua añade un término separado en el mismo tick cuando el chasis está sumergido.
- **Empuje de flotación agregado:** si el vehículo lleva N flotadores, cada provider aporta su fuerza. No hace falta un `BuoyancyMap` a esta escala.
- **Entrada al agua:** un `area_entered` en el `WaterVolume` puede disparar splash (fase 4).

---

## 5. Fases

### F1 — Núcleo de consulta (sin olas)

**Entrega:**
- `water_volume.gd`, `water_profile.gd`, `water_query.gd`.
- `surface_height_at()` con nivel plano.
- `query_at()`, `is_submerged()`, `submerged_fraction()`.
- `buoyancy_provider.gd` migrado a `query_at()`.

**Aceptación:**
- Un `WaterVolume` con `level_y = 0` y un cuerpo con 4 flotadores flota en equilibrio a profundidad estable.
- Sin `WaterVolume` en escena, el flotador no aplica fuerza (regresión intacta).
- `test_blocks_lift.gd` sigue en verde.

**Riesgo:** bajo. No toca física existente fuera del provider.

### F2 — Arrastre y corriente

> **Estado (rama `feature/water-f2-f4-and-arcade-a4`):** implementado el núcleo
> físico en `water/water_forces.gd` (arrastre relativo a la corriente,
> descompuesto en longitudinal/lateral/vertical) y expuesto en el editor con
> `[C]` corriente y `[V]` viscosidad. Cubierto por
> `tests/physical/test_water_f2_drag.gd`.

**Entrega:**
- `current_at()` con `current_velocity` del perfil.
- Arrastre lineal + cuadrático dentro del agua, relativo a la corriente.
- `drag_lateral_multiplier` / `drag_vertical_multiplier` en `WaterProfile`.
- El vehículo pierde velocidad al entrar, la recupera al salir.

**Aceptación:**
- Cruzar un volumen con corriente desplaza lateralmente el vehículo de forma medible.
- La velocidad máxima sumergida es sensiblemente menor que en seco.
- Un bote sin empuje converge a `current_velocity` (~2 m/s en el test).

**Riesgo:** medio. El arrastre es fácil de dejar demasiado fuerte y hacer que conducir en agua sea desagradable.

### F3 — Oleaje

> **Estado (rama `feature/water-f2-f4-and-arcade-a4`):** implementado con dos
> senos direccionales (`water/water_waves.gd`) y su réplica exacta en
> `water/water_wave_surface.gdshader`. `WaterVolume` comparte `wave_time`
> entre física y shader. Editor: `[O]` alterna olas en el volumen bajo el
> cursor. Cubierto por `tests/physical/test_water_f3_waves.gd`.

**Entrega:**
- `waves_enabled` con seno direccional doble + `wave_direction`.
- `surface_normal` calculada por diferencias finitas de la MISMA `h`.
- Superficie visual desplazada por shader con el mismo reloj (AREA subdividida;
  BASIN usa su rejilla horneada).
- `wave_noise` queda reservado: el ruido no serializable rompería la sincronía.
- **Pendiente opcional:** corriente orbital horizontal de la ola; hoy
  `current_at()` sólo devuelve `current_velocity`.

**Aceptación:**
- Un barco parado oscila verticalmente con amplitud cercana a `wave_height`.
- La normal de superficie se desvía de +Y de forma medible en el seno de la ola.
- Con `waves_enabled = false` todo se comporta como F1 (offset 0, normal UP).

**Riesgo:** medio-alto. Aquí es donde Trailmakers tiene más sistema (`CircularWaveCount`, `WaveShape`, `WaveRotationOffset`). Recomiendo empezar con **una** onda direccional + ruido, no con ondas circulares superpuestas.

### F4 — Presentación y peligro

> **Estado (rama `feature/water-f2-f4-and-arcade-a4`):** implementado en
> `water/water_splash_fx.gd` (partículas + audio PCM procedural),
> `water/water_wake_fx.gd` (estela de los bloques 401/402), giro del `Rotor`
> de las hélices por throttle y aviso/reinicio al spawn para `is_dangerous`.
> Cubierto por `tests/physical/test_water_f4_presentation.gd`.

**Entrega:**
- Splash al cruzar la lámina (`depth <= 0 → > 0`) proporcional a la velocidad.
- Estela de espuma vinculada a `PART_WATER_TURBINE (401)` y
  `PART_OUTBOARD_MOTOR (402)` cuando `submerged == true`.
- `is_dangerous`: aviso en HUD y reinicio al spawn tras 1.5 s sumergido.
- Hélices de 401/402 giran proporcionalmente al throttle.

**Aceptación:**
- Entrar al agua a velocidad alta dispara splash proporcional a la velocidad.
- Agua peligrosa avisa en el HUD y devuelve el vehículo al spawn.
- Sin `waves_enabled` ni perfiles peligrosos, el comportamiento previo no cambia.

**Pendiente opcional:** drenaje de vida configurable (no existe sistema de
salud en el proyecto; el reinicio al spawn cubre el contrato actual).

---

## 6. Decisiones a tomar antes de F1

| # | Pregunta | Opciones | Recomendación |
| :--- | :--- | :--- | :--- |
| W1 | ¿`WaterVolume` es `Area3D` o `Node3D` con hijo `Area3D`? | — | `Area3D` directo: permite `area_entered` para splash sin nodo extra. |
| W2 | ¿Nivel plano global o varios volúmenes con niveles distintos? | Global / Por volumen | **Por volumen.** Trailmakers tiene `CanSetWaterLevel`; y permite lagos a distinta cota. |
| W3 | ¿`query_at()` devuelve `null` o `WaterQuery.valid=false` cuando no hay agua? | — | **`WaterQuery` con `valid=false`.** Evita null-checks en cada provider. |
| W4 | ¿El arrastre se aplica al chasis entero o por bloque sumergido? | Chasis / Por bloque | **Al chasis**, con fracción sumergida global. Por bloque es más correcto pero desestabiliza; la referencia lo hace por caja agregada. |
| W5 | ¿Olas en F3 con seno superpuesto o con `FastNoiseLite` puro? | — | **Seno direccional + ruido de baja amplitud.** El seno da ritmo predecible (jugable); el ruido quita la repetición. |
| W6 | ¿`is_dangerous` daña o solo bloquea? | Daño / Bloqueo / Ambos | **Ambos**, con umbral temporal (ref. `DangerousWater` + `BuildUnavailableInDangerousWaterMessage`). |

---

## 7. Lo que este documento NO resuelve

- **Agua en el editor de terreno.** El `map_editor` necesitará una herramienta para pintar/colocar volúmenes. Fuera de alcance de F1–F4.
- **Nadar (personaje a pie).** Trailmakers tiene un sistema `Swim*` completo. RSD no tiene personaje a pie fuera del vehículo; posponer indefinidamente.
- **Replicación por red.** `WaveArea_Client/_Server` existe en la referencia; RSD es single-player hoy.
- **Buoyancy LOD por cajas.** `BuoyancyBoxReduce` optimiza para muchas estructuras. Innecesario a nuestra escala.

---

## 8. Criterio de cierre de la semilla

Esta semilla se convierte en roadmap ejecutable cuando:

- [ ] Se responden W1..W6.
- [ ] Se decide si F1–F4 van en una rama o en cuatro.
- [ ] Se confirma que `buoyancy_provider.gd` es el único consumidor inicial (o se listan otros).

---

## Anexo: comandos de verificación

```powershell
$godot = "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe"

# El provider no debe romperse sin agua
& $godot --headless --script tests/physical/test_blocks_lift.gd

# Con la escena de prueba de agua (a crear en F1)
& $godot --headless --script tests/physical/test_water_volume.gd
```
