# Contrato de Diferencias: Modo Simulación vs Modo Arcade

> **Objetivo central:** El jugador construye **un único plano (`VehicleGraph` / `.rsd`) con los mismos bloques**. No existen "bloques Arcade" ni "bloques Simulación". Lo único que cambia al alternar el selector **`Física: Simulación / Arcade`** es **cómo `VehicleSpawner` genera el vehículo y cómo `DriveController` + su backend interpretan cada bloque**.

---

## 1. Principio Rector

- **Mismo plano, dos intérpretes:**
  - **Simulación (`SimDriveBackend`):** *"Lo que conectas mecánicamente es lo que transmite movimiento."* Ideal para ingeniería realista, fallos mecánicos, relaciones de transmisión y vehículos articulados complejos.
  - **Arcade (`ArcadeDriveBackend`, ref. *Trailmakers*):** *"Todo bloque útil instalado aporta su efecto directo al vehículo."* Ideal para diversión inmediata, estabilidad a alta velocidad y circuitos/rampas sin pelear con cadenas de joints ni con topes del solver.

---

## 2. Matriz de Interpretación por Bloque (Mismos Bloques, Distinto Backend)

| Bloque / Sistema | Modo **Simulación** (`SimDriveBackend`) | Modo **Arcade** (`ArcadeDriveBackend`) |
| :--- | :--- | :--- |
| **Chasis y Estructura** | `RigidBody3D` principal + sub-cuerpos articulados (`SuspHub`, `Knuckle`, `Wheel`, pistones). | **Cuerpo rígido único** (`RigidBody3D`). Masa y centro de masa calculados desde todos los bloques del plano (CoM ligeramente rebajado para estabilidad). |
| **Motores** (`23, 29, 30, 58..60, 78, 112, 260, 370..374`) | **Requieren cadena mecánica** (`PowertrainSolver`) conectada por ejes/engranajes/cadenas hasta las ruedas. Si no hay ruta física, la rueda recibe `0 Nm`. | **Potencia general:** todo motor montado en el vehículo (y cableado o por defecto) suma su par y velocidad máxima al **pool global** y lo reparte entre las ruedas motrices — **sin exigir cadena de engranajes ni ejes conectados**. |
| **Engranajes y Cadenas** (`21, 22, 83, 305..307`) | **Activos y obligatorios** para transmitir par, multiplicar relación (`ratio`), invertir giro y definir ruedas motrices. Pueden romperse por sobrepar (`gear_fatigue`). | **Visuales + bonus opcional de transmisión:** giran y animan cadenas para paridad visual, pero **no desconectan ruedas**. Opcional: modifican ligeramente la velocidad punta/aceleración si forman una relación válida. **Sin rotura** en el MVP. |
| **Ejes y Cardanes** (`15, 172, etc.`) | Transmiten físicamente la conexión estructural/mecánica entre motor, engranajes, frenos y ruedas. | Estructurales y visuales; no bloquean la transmisión de potencia del motor a las ruedas. |
| **Ruedas y Neumáticos** (`26, 31..33, 49, 134, 135, 313..316`) | `RigidBody3D` independientes unidos por `HingeJoint3D`. Fricción por `PhysicsMaterial` + `SurfaceMaterialDetector`. | **Raycast vertical** (`F = k·x - c·v`) desde el chasis único. Conservan su radio real, compuesto (`slick/street/all_terrain/mud_terrain/track`) y multiplicador de agarre por bioma. Más ruedas = más apoyo y reparto de carga. |
| **Dirección** | `Knuckle` (`RigidBody3D`) + `HingeJoint3D` motorizado con auto-centrado servo. Respeta cables `steer` (incluido 4WS invertido). | Giro lógico directo sobre el vector forward/right de cada rueda raycast marcada como direccional (cable `steer` o eje delantero por defecto). **Respeta 4WS** si el cable está invertido; cero holguras ni *ticks* de joint. |
| **Frenos** (`236, etc.`) | Solo frenan la rueda/eje donde están montados (y cableados a `brake`). Sin frenos dedicados actúa solo el freno motor suave. | Suman capacidad de frenado al sistema general (o a su eje/rueda si está especificado) y aplican desaceleración controlada sin bloquear ni volcar. |
| **Suspensiones** (4 brazos, Trophy `377`, etc.) | `SuspHub` + `Generic6DOFJoint3D` con muelle/amortiguador real en Jolt. | **Definen la carrera, rigidez y amortiguación** del raycast de esa rueda (y animan visualmente los 4 brazos / brazo Trophy). Cero divergencia entre solvers. |
| **Orugas** (`152, 310, 349`) | `skid_steering_enabled` aplicando velocidades opuestas en `HingeJoint3D` izq/der + compuesto `track`. | `skid_steering_enabled` aplicando fuerzas longitudinales opuestas por lado directamente en el chasis + compuesto `track` + animación visual de banda. |
| **Combustible y Tanque** (`375`) | Opcional desde el menú. Si está activo y no hay combustible en tanques conectados a combustión, el motor se apaga. | **Misma regla opcional** (si el toggle está activo en el menú, consume combustible y detiene el motor al agotarse). |
| **Aerodinámica** (`350..352`, etc.) | `FluidStats` aplica drag y downforce al `Chassis`. | **Idéntico:** `FluidStats` aplica drag y downforce al `Chassis`. |
| **Audio del Motor** | `EngineAudioSynth` alimentado por `current_rpm` y `throttle`. | **Idéntico:** `EngineAudioSynth` alimentado por `current_rpm` y `throttle`. |
| **Pistones y Puente de Datos** (`92, 139, 140, 376`) | **Activos:** sub-cuerpos físicos independientes, juntas lineales/rotativas y retransmisión de tracción/dirección entre islas. | **Exclusivos de Simulación** en el MVP (se mantienen visuales/estáticos en Arcade hasta una fase posterior). |
| **Estabilidad y Aire** | Física pura (si te vuelcas o sales de una rampa, dependes de tus masas y suspensiones). | **Asistencia Trailmakers equilibrada:** anti-volteo/auto-enderezado suave y control aéreo ligero (`W/S` cabeceo, `A/D` guiñada). |
| **Fatiga / Rotura** (`gear_fatigue`) | **Activa:** sobrepar sostenido rompe y eyecta engranajes físicamente. | **Desactivada** en el MVP (`wear_enabled = false`). |

---

## 3. Regla de Implementación Inmediata para el Bug "Arcade No Se Mueve"

Para que **cualquier plano con al menos 1 motor y 1 rueda** se mueva en Arcade:
1. **`DriveController`:** En modo `arcade`, **ignorar `powered_wheel_indices.is_empty()`** para `is_disconnected`. Si `has_engine` es verdadero, `base_torque` se obtiene de la suma de potencia de motores del plano (si `powertrain_result.total_torque <= 0.0`, usar la suma directa de par de motores instalados + un `eff_max_spd` base derivable del motor dominante).
2. **`SpawnerArcadeBuilder`:** Por defecto en Arcade, **todas las ruedas son motrices** (`is_driven = true`) cuando existe al menos un motor, salvo que en el futuro se añada configuración explícita FWD/RWD/AWD.
3. **Resolución de ruedas direccionales en Arcade:** Respetar el cable `steer` (incluida inversión 4WS); si no hay cables `steer` en el plano, asignar dirección al eje delantero (`z <= mid_z`).
4. **Cobertura de test obligatoria:** Añadir un caso en `tests/physical/test_arcade_mode_trailmakers.gd` con un vehículo **con motor y ruedas SIN cadena mecánica conectada** (motor montado sobre un bloque de chasis, ruedas en otro eje) comprobando que **Simulación** reporta desconexión y **Arcade** acelera con normalidad.

---

## 4. Criterio de Validación Comparativa (Simulación vs Arcade)

Sobre el mismo `.rsd`, ambos modos deben:
1. Cargar sin errores ni modificar el archivo guardado.
2. Mantener paridad visual (ruedas, dirección, compresión de suspensión, cadenas, orugas, mangueras estáticas).
3. Responder distinto **solo donde la física lo justifica**:
   - **Simulación** premia ingeniería correcta (cadena mecánica, transmisión, frenos por eje, `gear_fatigue`).
   - **Arcade** premia diversión/fluidez inmediata (potencia general, raycast estable, sin efecto hielo, control aéreo suave).
