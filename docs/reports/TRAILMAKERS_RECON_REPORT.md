# 🔍 Informe de Reconocimiento: Trailmakers como Referencia (RSD)

> **Fecha:** 2026-12-20
> **Rama:** `feature/arcade-a2-visual-polish` @ `16de686`
> **Objetivo:** Determinar qué se puede extraer de la build local de *Trailmakers* como referencia técnica para el Modo Arcade de RSD, y qué no.

---

## 0. Resumen Ejecutivo

| Pregunta | Respuesta |
| :--- | :--- |
| ¿Se puede usar REA sobre `GameAssembly.dll` como assembly .NET? | **No.** Es IL2CPP: PE x86-64 sin directorio CLI. No contiene CIL ni assemblies gestionados. |
| ¿Se puede hacer ingeniería inversa de la lógica de física? | **Sí, pero por la vía nativa** (Ghidra sobre `GameAssembly.dll`). Requiere instalar Ghidra 12.1.x y fijar `GHIDRA_INSTALL_DIR`. Hoy no está configurado. |
| ¿Hay metadatos gratis y legibles? | **Sí, abundante.** `global-metadata.dat` (29 MB) da el inventario completo de tipos/métodos; las Unity AssetBundles dan el catálogo real de ~404 bloques; hay reportes de build y un API de modding documentado. |
| ¿Sirve el *contrato* de Trailmakers para RSD? | **Sí, y valida el enfoque actual.** Trailmakers usa *weld groups* → un solo `Rigidbody` por estructura, exactamente la arquitectura del Modo Arcade de RSD. |
| ¿Cuánto falta de contenido respecto a Trailmakers? | RSD declara **131 `PartType`** (19 ruedas, 30 motores, 19 engranajes, 14 suspensiones, 3 aero, 3 pistones, 6 combustible) y **0 de propulsión no-rodante**. Trailmakers tiene **404 bloques**, con **78 de lógica/sensores** y **21 de propulsión**. Ese es el gap real de "recreación". |

**Conclusión:** Trailmakers es una referencia **válida y utilizable**, pero no por decompilación de código. Se usa como *especificación de comportamiento y taxonomía de bloques*. El coste alto está en el contenido (jet/thruster/hover/balloon/alas/lógica), no en el backend de conducción, que ya está resuelto.

---

## 1. Análisis Técnico de la Build

**Ruta:** `C:\GOG Games\Trailmakers-SteamRIP.com\Trailmakers`
**Unity:** `2022.3.62f2` · **Empresa:** `Flashbulb` · **Producto:** `Trailmakers`
**Scripting backend:** **IL2CPP** (`GameAssembly.dll` + `global-metadata.dat`)

### 1.1 Verificación con REA

`inspect_managed_artifact` sobre `GameAssembly.dll`:

```text
classification.status = "not-managed"
evidence: cli-directory-absent
sha256:  81153abc3b5c4c28c3f835a58559a382e5c4c8e4cae7c15ac2dcd4df6ae229ed
```

Diagnóstico del proveedor nativo (Ghidra):

```text
status      = unavailable
code        = not_configured
reason      = "Set GHIDRA_INSTALL_DIR to an extracted Ghidra 12.1.x release directory."
java        = 25.0.4 (JDK, x64) — OK, cumple el mínimo >= 21
plataforma  = win32 / x64 — OK
```

**Lectura:** el único bloqueador de REA es la ausencia de Ghidra. Java, plataforma y arquitectura ya cumplen. Instalar Ghidra habilita `analyze_function`, `procedure_pseudo_code`, `search_procedures`, `xrefs`, etc. sobre `GameAssembly.dll`.

**Coste/beneficio real:** `GameAssembly.dll` pesa **130 MB** y el análisis de Ghidra sobre un binario IL2CPP de ese tamaño es lento (auto-análisis de decenas de minutos, sin garantía de completar en una sesión). Solo tiene sentido para **funciones concretas**, localizadas antes por nombre.

---

## 2. La Mina de Oro: `global-metadata.dat`

> `Trailmakers_Data\il2cpp_data\Metadata\global-metadata.dat` — 29,267,168 bytes
> Header: `magic=0xFAB11BAF`, `version=31` (Unity 2022.3+)

Contiene el **string heap de tipos y miembros** (offset `1538948`, tamaño `4593604`), con **221.379 nombres**. Se lee sin Ghidra y sin unnesting del binario.

### 2.1 Arquitectura de física confirmada

Nombres encontrados en el metadata que **validan directamente el contrato del Modo Arcade**:

| Concepto | Nombres en Trailmakers | Implicación para RSD |
| :--- | :--- | :--- |
| Estructura = 1 solo cuerpo | `WeldGroup`, `WeldGroupRigidbodySynchronizer`, `WeldGroups`, `WeldGroupJoint`, `GetRootRigidbody` | **Confirma** `SpawnerArcadeBuilder` (RigidBody3D único). Trailmakers *suelda* todos los bloques en un cuerpo; no hay joints por pieza. |
| Masa / centro de masa | `WeldGroupMass`, `WeldGroupMassMax`, `StructureCenterOfMassJob`, `RigidbodyWorldCenterOfMass`, `WeldGroupInertiaHeuristicMultiplier` | Calculan CoM e inercia **por weld group**, con heurística propia de inercia. Es justo lo que hoy hace `SpawnerArcadeBuilder` de forma aproximada. |
| Solver tuning | `WeldgroupSolverIterations`, `WeldgroupSolverVelocityIterations`, `WeldGroup_MaxAngularVelocity_RevolutionsPerSecond`, `WeldGroup_MaxDepenetrationVelocity` | Trailmakers tunea explícitamente iteraciones y clamp de velocidad angular. |
| Ruedas | `JobifiedWheelBlockBehaviour`, `CalculatedWheelForces`, `SuspensionForcesPerWheelDirection`, `CombinedForcesPerWheel`, `ApplyWheelForcesCenterWheel` | Ruedas = raycast + fuerzas combinadas por rueda. **Idéntico** a `ArcadeDriveBackend`. |
| Fricción | `CalculateFrictionForces` (única función) | La fricción está concentrada en **una** función. Buen punto de entrada si se instala Ghidra. |
| Aero | `AerodynamicsJobManager`, `AerodynamicsJobOrchestrator`, `BlockAerodynamics`, `AeroDynamicsBoxRelativeToVelocityCalcPoint`, `AerodynamicBoxTransforms` | Aero por **caja por bloque**, jobificado. RSD usa `FluidStats` global; aquí se ve que ellos lo resuelven por bloque. |
| Estabilidad | `AppliedSuspensionAcceleration`, `ApplySuspensionReactionToGround`, `WheelSuspensionGravityVelChangeHACK` | Hay hacks documentados por nombre sobre el cambio de velocidad gravitacional — señal de que el ajuste fino de suspensión es empírico también para ellos. |
| Ayudas de conducción | `SteeringInputSqueezer`, `SteeringHelpToSqueezeFraction`, `SteeringHelpToSqueezeSpeed`, `SteeringHelpSliderHeader`, `m_defaultSteeringHelp` | **Nuevo para RSD**: existe un *squeezer* de dirección (reduce ángulo a alta velocidad). Hoy RSD no lo tiene. |
| Control aéreo | `AirControlTorqueProviderBlockBehaviour` | En Trailmakers el control aéreo **es un bloque**, no una asistencia global. |
| Estabilizador | `GyroStabilizerBlockBehaviour` | El auto-enderezado existe como **bloque Gyro**, no como fuerza pasiva. |

### 2.2 Taxonomía completa de bloques (61 behaviours)

Reconstruida cruzando `*_BlockBehaviour_Server` del metadata:

**Propulsión:** `Motor`, `Propeller`, `Jet`, `JetGimbal`, `Hover`, `AirBalloon`, `SmallAirBalloon`, `Bouyancy`, `Sail`
**Rodante:** `Wheel`, `JobifiedWheel`, `Suspension`, `Ski`, `TankSteering`
**Estructura:** `SimpleBlock`, `Hinge`, `HingeCameraAiming`, `Swivel`, `Spinning`, `VanitySpinning`, `TrailerHinge`, `Detachable`, `PowerConduit`, `Anchor`, `Piston`
**Control/estabilidad:** `AirControlTorqueProvider`, `GyroStabilizer`, `InertialRedirector`
**Sensores:** `AltitudeSensor`, `AngleSensor`, `CameraAimingSensor`, `CompassSensor`, `GravitySensor`, `RayCastSensor`, `SpeedSensor`
**Lógica:** `Logic`, `AccumulatorLogic`, `AggregateLogic`, `ArithmeticsLogic`, `ComparisonLogic`, `DisplayLogic`, `FunctionsLogic`, `RNGLogic`
**Otros:** `Aim`, `AimingCannon`, `SimpleCannon`, `Bomb`, `Explosive`, `Mine?`, `MiningLaser`, `EnergyShield`, `Dispenser`, `Cloth`, `Camera`, `Light`, `RGBLight`, `AnimatedLight`, `AudioPlayer`, `Tone`, `Horn`, `Exhausts`, `TrailMachine`

---

## 3. Contenido Real (AssetBundles)

`StreamingAssets/AssetBundles/blockdatabase` contiene **404 recursos `RSC_*`** — es el catálogo canónico de bloques del juego.

| Familia | Cantidad | Ejemplos de nombre real |
| :--- | ---: | :--- |
| Estructura / conectores | 118 | — |
| Lógica / sensores | 78 | `AccumulatorLogicBlock`, `XORLogicBlock`, `SpeedSensorBlock` |
| Aero / alas / superficies | 51 | `Aileron`, `AileronSmall`, `Spoiler`, `WingFin`, `WindshieldBlock`, 37 variantes `AeroDynamic_*` |
| Sustentación / flotación | 23 | `HoveringBlock`, `AirBalloon`, `SmallBalloon`, `SailModular*`, `UnderWaterPropeller` |
| Armas / explosivos | 22 | `SimpleCannon`, `Bomb`, `TankCannon` |
| Motor / propulsión | 21 | `JetEngine`, `JetEngineLarge`, `JetEngineMini`, `JetTiny`, `RocketEngine`, `SpaceThruster`, `LargePropeller`, `PropellerBlock`, `HelicopterTailPropeller`, `EngineBasic`, `EngineNinja`, `EngineOlSchool` |
| Ruedas / llantas / esquís | 20 | `WheelStandard`, `WheelSlick`, `TruckWheel`, `SpikedWheel`, `WaterSki`, `WideSki` |
| Asientos / cabina | 18 | `UnderwaterSeat`, `SpaceShipSeat` |
| Mecánica / transmisión | 6 | `SpinningJoint` |
| Suspensión | 3 | `Suspension`, `SuspensionStraight` |
| Sin clasificar | 128 | vanity, trofeos, decorativos |

### 3.1 Gap entre RSD y Trailmakers

| Sistema | RSD hoy | Trailmakers | Brecha |
| :--- | :--- | :--- | :--- |
| Chasis + ruedas + suspensión | ✅ (131 `PartType` declarados) | ✅ | Cerrado |
| Motores (pool global Arcade) | ✅ | ✅ | Cerrado |
| Engranajes/cadenas | ✅ (Sim) + visual (Arcade) | ✅ | Cerrado |
| Freno / combustible / aero global | ✅ | ✅ | Cerrado |
| **Jet / Thruster / Rocket** | ❌ **ausente** | ✅ 21 bloques | **Abierto** |
| **Hélice / Propeller** | ❌ **ausente** | ✅ | **Abierto** |
| **Hover** | ❌ **ausente** | ✅ | **Abierto** |
| **Globo / flotación** | ❌ **ausente** | ✅ | **Abierto** |
| **Alas / superficies de control** | ❌ **ausente** (solo placas aero 1x1/1x2/2x2) | ✅ 51 variantes | **Abierto** |
| **Lógica / sensores** | ❌ **ausente** | ✅ 78 bloques | **Abierto** |
| Dirección asistida a alta velocidad | ❌ | ✅ `SteeringInputSqueezer` | **Abierto** |
| Bloque Gyro (auto-enderezado) | ❌ (fuerza pasiva) | ✅ bloque | **Abierto** |
| Control aéreo como bloque | ❌ (global) | ✅ `AirControlTorqueProvider` | **Abierto** |

---

## 4. Estrategia Recomendada: 4 Capas

Ordenado por **coste/beneficio** para el objetivo declarado (recreación jugable de Trailmakers).

### Capa 1 — Referencia documental (coste ~0, sin binarios)

- **API de modding** ya documentada en `mods/trailmakers_docs.lua` (54 KB) con firmas de `tm.*`: `tm.physics.Raycast`, `tm.physics.SetGravityMultiplier`, `tm.players.SpawnStructure`, `tm.playerUI.*`, etc.
- Útil para entender el **modelo de dominio** (Structure, Block, Seat, Player) sin tocar INEI.
- `trailmakers_audio.txt` (49 KB) y `trailmakers_spawnables.txt` (12 KB) dan inventario de assets.
- **Acción:** extraer a `docs/reference/trailmakers/` como material de diseño.

### Capa 2 — Inventario de bloques (coste bajo, ya hecho)

- El script de reconstrucción de `RSC_*` desde `blockdatabase` es reproducible.
- **Acción:** guardar el script en `tools/` y generar `docs/reference/trailmakers_block_catalog.md` como **contra-checklist** de paridad de bloques para RSD.

### Capa 3 — Ghidra sobre `GameAssembly.dll` (coste alto, selectivo)

Solo vale la pena para **4 funciones concretas**, todas localizables por nombre en el metadata:

| Objetivo | Función a buscar | Qué aprender |
| :--- | :--- | :--- |
| Modelo de fricción | `CalculateFrictionForces` | Curva real rueda–superficie |
| Masa e inercia | `StructureCenterOfMassJob` + `WeldGroupMass` | Heurística de inercia por weld group |
| Aero por bloque | `AerodynamicsJobOrchestrator` | Cómo reparten drag/lift por caja |
| Dirección a alta velocidad | `SteeringInputSqueezer` | La fórmula de *squeeze* |

**Requisito:** instalar Ghidra 12.1.x y definir `GHIDRA_INSTALL_DIR`. Expectativa realista: **1 análisis = 20–60 min de auto-análisis** sobre 130 MB, por lo que se hace una vez y se documentan los hallazgos.

**Riesgo:** nombres de método en metadata ≠ símbolos en el binario (IL2CPP ofusca con hashes tipo `PWXMdgEAROOOKhVzynFjSFYIknc`; hay ~decenas de esos). Sin la tabla de reverse-PInvoke ni el `il2cpp-metadata` de tipos, **mapear método → dirección no es trivial**. Esto reduce mucho el ROI de la Capa 3.

### Capa 4 — Implementación en RSD (el trabajo real)

Prioridad sugerida, alineada con el gap de §3.1:

1. **`JetBlock` / `Thruster`** — el bloque más característico de Trailmakers y el más fácil: una fuerza constante en `-Z` del bloque, con `thrust` escalar y curva opcional. No requiere raycast.
2. **`GyroStabilizerBlock`** — convertir el auto-enderezado pasivo de `ArcadeDriveBackend` en un bloque con parámetros (fuerza/damping), para que el jugador lo instale.
3. **`AirControlTorqueProviderBlock`** — mover el control aéreo de `ArcadeDriveBackend` a un bloque.
4. **`SteeringInputSqueezer`** — asistencia de dirección a alta velocidad; mejora directa de *game feel*, coste bajísimo.
5. **`Propeller` / `Hover` / `Balloon`** — ya son variantes de fuerza con dirección/distancia al suelo.
6. **Alas / `AeroFoil`** — requiere `FluidStats` por bloque; hoy es global.
7. **Lógica / sensores** — el sistema más grande (78 bloques). Dejar para una fase propia; es casi un juego dentro del juego.

---

## 5. Riesgos y Correcciones Detectadas en el Proyecto

| # | Hallazgo | Severidad | Acción |
| :--- | :--- | :--- | :--- |
| 1 | `ARCADE_MODE_HANDOFF.md` y `ROADMAP_SEED_ARCADE_MODE.md` citan `main @ 0c4c1d8`, pero el commit real de A1–A3 es `16de686` en la rama actual. | Baja | Documentación desactualizada; conviene fijar el hash real o fusionar la rama. |
| 2 | La ruta de Godot del handoff (`...\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\...console.exe`) es un anidamiento accidental. | Media | Comandos de test fallan al copiar/pegar. Usar `C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe` (verificado) o el de `Godot_v4.6-stable_mono_win64`. |
| 3 | `project.godot` declara `config/features=PackedStringArray("4.7", ...)` mientras el binario disponible es 4.6. | Media | Puede provocar warnings de compatibilidad o fallos de carga de features. Verificar con qué versión se generó el proyecto. |
| 4 | El backend Arcade **no tiene ninguna propulsión no-rodante**. Un plano con jet/hélice no puede traducirse. | Alta (para la meta) | Ver Capa 4, pasos 1 y 5. |
| 5 | `ArcadeDriveBackend` resuelve auto-enderezado y control aéreo como asistencias **globales**, no como bloques. | Media | Divergencia de diseño con Trailmakers; explicar en `SIM_VS_ARCADE_CONTRACT.md` o migrar a bloques. |
| 6 | El auto-análisis de Ghidra sobre `GameAssembly.dll` no está garantizado por tamaño. | Media | Snapshot: si se compra el riesgo, hacerlo en una sesión dedicada y exportar el evidence bundle. |
| 7 | Los archivos del `addons/godot_ai/*` aparecen modificados sin commit. | Baja | Mantener fuera de los commits de feature (ya documentado en el handoff). |

---

## 6. Recomendación

**No invertir en decompilación de `GameAssembly.dll` en esta fase.** El retorno es bajo comparado con la incertidumbre de mapear métodos IL2CPP ofuscados a direcciones, y el proyecto ya tiene la arquitectura correcta (weld group = cuerpo único) validada por los nombres del metadata.

**El cuello de botella real es el catálogo de bloques.** RSD tiene 68 tipos, casi todos de chasis; Trailmakers tiene 404, con 78 de lógica y 21 de propulsión no-rodante. La "recreación de Trailmakers" se gana añadiendo capacidad, no leyendo su binario.

**Plan inmediato propuesto:**
1. Extraer y guardar el catálogo `RSC_*` (404 bloques) como contra-checklist en `docs/reference/`.
2. Implementar `JetBlock` + `GyroStabilizerBlock` + `AirControlTorqueProviderBlock` en Arcade — 3 bloques que convierten el juego de "coche" en "vehículo construible".
3. Añadir `SteeringInputSqueezer` al backend (mejora de *game feel* sin contenido nuevo).
4. Solo si se quiere afinar el manejo: instalar Ghidra y atacar **únicamente** `CalculateFrictionForces` y `SteeringInputSqueezer`.

---

## Anexo: Comandos Verificados

```powershell
# Godot (ruta que SÍ existe, verificada)
$godot = "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe"
& $godot --headless --script tests/physical/test_arcade_mode_trailmakers.gd

# Suite completa
powershell -ExecutionPolicy Bypass -File tests/run_all_tests.ps1
```

```python
# Lectura del string heap de IL2CPP (verificado)
import struct
b = open(r"...\global-metadata.dat", "rb").read()
str_off, str_sz = struct.unpack_from("<II", b, 24)
names = [n.decode("utf-8", "replace") for n in b[str_off:str_off+str_sz].split(b"\x00")]
```

```python
# Catálogo de bloques (verificado, UnityPy 1.25.4 instalado)
import UnityPy, re
env = UnityPy.load(r"...\AssetBundles\blockdatabase")
names = {m.decode() for o in env.objects if o.type.name == "MonoBehaviour"
         for m in re.findall(rb"RSC_[A-Za-z0-9_.-]+", o.get_raw_data())}
```
