# Manual Técnico del Arnés de Validación Física Empírica (Headless)

Este documento detalla la arquitectura, operación, comandos CLI y análisis de telemetría del **Arnés de Ensayos Físicos de RSD**, diseñado bajo el [Protocolo Global de Operación](../../Docs/architecture/physical_validation_harness.md) para garantizar validaciones empíricas en el motor físico de Godot 4 a 60 Hz sin falseamiento de datos.

---

## 1. Arquitectura del Arnés Físico

El arnés opera de manera autónoma y secuencial desacoplando la orquestación, la física, la medición y el arbitraje:

```
                  ┌─────────────────────────────────────────┐
                  │       run_physical_harness.tscn         │
                  └────────────────────┬────────────────────┘
                                       │ Instancia
                                       ▼
                  ┌─────────────────────────────────────────┐
                  │      HarnessRunner (harness_runner.gd)  │
                  └────────────────────┬────────────────────┘
                                       │ Orquesta
                                       ▼
                  ┌─────────────────────────────────────────┐
                  │   HarnessDispatcher (harness_dispatcher)│
                  └───┬────────────────┬────────────────┬───┘
                      │                │                │
     Carga / Spawn    │   Telemetría   │   Arbitraje    │   Ciclo de Vida
     ▼                ▼   60 Hz        ▼   Cuantitativo ▼   Benchmarking
┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐
│  Vehicle    │ │   Harness   │ │   Harness   │ │   Harness   │
│  Spawner    │ │  Collector  │ │  Validator  │ │    Timer    │
└─────────────┘ └─────────────┘ └─────────────┘ └─────────────┘
      ▲                               ▲
      │ Spawn en pista                │ Señal meta
┌─────┴───────────────────────────────┴───────────────────────┐
│           PhysicalHarnessArena (physical_harness_arena.tscn) │
│ • Pista 120m (μ = 0.8)     • Guardarraíles (X = ±5.25m)     │
│ • Sensor GoalArea3D (50m)  • Estación Dyno (X = 14.0m)      │
└─────────────────────────────────────────────────────────────┘
```

### Componentes Principales

| Archivo | Rol en el Sistema |
| :--- | :--- |
| [run_physical_harness.tscn](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/run_physical_harness.tscn) | Escena raíz que ejecuta el bucle físico a 60 Hz en Godot. |
| [harness_runner.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_runner.gd) | Inicializador de la batería y presentador del resumen final. |
| [harness_dispatcher.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_dispatcher.gd) | FSM de ciclo de vida (`IDLE -> LOAD -> SPAWN -> SETTLE -> RUNNING -> TEARDOWN`). |
| [physical_harness_arena.tscn](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/physical_harness_arena.tscn) | Pista asfaltada de 120m ($\mu = 0.8$), barreras rígidas a $\pm 5.25\text{m}$, meta a 50m y banco Dyno. |
| [harness_collector.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_collector.gd) | Muestreador continuo a 60 Hz: velocidad, aceleración longitudinal, roll, pitch, slip y par motor. |
| [harness_validator.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_validator.gd) | Árbitro que evalúa cruce de meta, vuelco lateral ($> 25^\circ$), agotamiento de tiempo o par sostenido. |
| [harness_suite_registry.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_suite_registry.gd) | Catálogo oficial de planos (`BP-01` a `BP-05`) con sus criterios cuantitativos. |

---

## 2. Comandos CLI para Ejecutar en Modo Headless

El modo headless ejecuta la física completa de Godot sin inicializar servidor gráfico ni ventana de audio, maximizando la velocidad y permitiendo benchmarking puro.

### A. Ejecución de la Batería Completa de Ensayos Físicos (5 Vehículos)

```powershell
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless "res://tests/physical/run_physical_harness.tscn"
```

### B. Ejecución de Pruebas Unitarias de Soporte

```powershell
# 1. Validar integridad estructural y cinemática de los planos
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_harness_suite_registry.gd"

# 2. Validar persistencia de ruedas y formato .rsd
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_wheel_resize_save_load.gd"

# 3. Validar herramientas de edición (Cincel, Extensor y Submodos)
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_chisel_extender_and_undo.gd"
```

---

## 3. Interpretación de la Salida de Telemetría

Cada ensayo produce en consola un bloque con formato estructurado según la regla de oro: **Qué pasó, Por qué pasó y Recomendación física**:

```text
================================================================================
[TEST-FISICO:EXITO] Test Dinámico de Aceleración en Recta :: '01_Coche_Basico'
- Evento: Meta alcanzada exitosamente en GoalArea3D
- Qué pasó: Completó el recorrido de 48.4m en 4.32s con velocidad de entrada de 12.24 m/s
- Telemetría Física:
    • Velocidad final = 12.24 m/s (44.1 km/h) | Pico = 12.99 m/s
    • Recorrido = 48.36 metros
    • Actitud angular = Roll máx: 0.4° | Pitch máx: 59.3°
    • Transmisión = Relación: 1.00:1 | Par pico: 20.0 Nm | Slip rueda: 0.34
    • Estrés de engranajes = 0.01 (Índice de fatiga torsional)
- Por qué pasó: El vehículo mantuvo tracción efectiva continua y estabilidad dinámica dentro de los límites estipulados.
- Cronómetro y Benchmarking Modular:
    • Load: 2.44ms | Spawn: 11.70ms | Settle: 69.69ms | Test: 4.326s | Teardown: 0.01ms | Total: 4410.18ms
================================================================================
```

### Métricas Clave

* **Veredictos Posibles:**
  * `[TEST-FISICO:EXITO]`: Alcanzó el sensor `GoalArea3D` dentro del tiempo límite, superando la velocidad mínima exigida y sin volcar.
  * `[TEST-FISICO:TIMEOUT]`: No cubrió la distancia antes de que expirara el tiempo límite (`timeout_seconds`).
  * `[TEST-FISICO:FALLO]`: El vehículo volcó lateralmente ($Roll > 25^\circ$), sufrió sobreesfuerzo en engranajes o no generó par motor.
* **Benchmarking del Ciclo de Vida:**
  * `Load`: Tiempo en deserializar el plano `.rsd` a `VehicleGraph`.
  * `Spawn`: Tiempo en instanciar cuerpos rígidos, joints y mallas.
  * `Settle`: Asentamiento de amortiguadores sobre el asfalto previo a la aceleración.
  * `Test`: Tiempo neto de simulación activa del vehículo en pista.
  * `Teardown`: Limpieza y destrucción limpia de nodos físicos.

---

## 4. Diagnóstico Físico y Resolución de Observaciones

### Observación 1: *"Los vehículos generados avanzan al inicio"*

* **Mecanismo Operativo (`auto_throttle`):**
  En el orquestador [harness_dispatcher.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_dispatcher.gd), el parámetro `@export var auto_throttle: bool = true` viene habilitado por defecto.
* **Flujo Secuencial al Iniciar cada Ensayo:**
  1. `SPAWN`: El vehículo se genera a $Y = 0.4\text{m}$ sobre la superficie de la pista o banco.
  2. `SETTLING_PHYSICS` ($0.25\text{s}$): Se concede un cuarto de segundo de reposo para que la gravedad y la suspensión asienten los neumáticos sobre el asfalto.
  3. `TEST_RUN`: Cumplido el asentamiento, el arnés emite automáticamente `Input.action_press("ui_up")`.
* **Propósito en Entornos Headless / CI:**
  En una ejecución sin interfaz gráfica (headless) no existe un operador humano pulsando teclas. El acelerador automático emula de forma determinista la pisada a fondo del acelerador para evaluar el tiempo $0\text{-}50\text{m}$, la velocidad punta, el par transmitido y la estabilidad dinámica sin intervención manual.
* **Ajuste:** Si se desea probar vehículos en reposo o conducirlos manualmente con teclado, basta con configurar `auto_throttle = false` en el inspector o por script.

---

### Observación 2: *"El plano 3 empieza dentro de la pista, avanza unos 3m y se teletransporta afuera"*

Lo observado por el usuario en pantalla y en la captura visual fue el resultado de una **ilusión óptica temporal producida por dos eventos físicos sucesivos sin transición visual intermedia**:

#### A. Secuencia Temporal Original (La Causa de la Ilusión)
1. **Segundo 0.0 a 0.42:** Se ejecuta la **Prueba 3 (`03_Supercar_Overdrive`)** en la pista recta en $(X=0, Y=0.4, Z=0)$.
   * Con su relación *overdrive* agresiva de $0.33:1$ (triplica las RPM de las ruedas) y motor elevado a $Y=9$, el vehículo arrancó violentamente alcanzando $30.4\text{ km/h}$ en solo $0.42\text{s}$.
   * La falta de longitud entre ejes ($30\text{cm}$) y la asimetría lateral de la torre motriz causaron un caballito incontrolable ($Pitch = 89.3^\circ$) seguido de vuelco lateral ($Roll = 173.8^\circ$) a los $2.5\text{ metros}$ de recorrido.
2. **Segundo 0.42:** El árbitro detectó $Roll > 25^\circ$, declaró `FALLO` por vuelco e invocó de inmediato la destrucción del vehículo (`despawn()`).
3. **Segundo 0.42 (Mismo frame, 0 ms de pausa):** El despachador pasó inmediatamente a la **Prueba 4 (`04_Dyno_Estres_Engranajes`)**.
   * Como la prueba 4 es un ensayo estático de banco de potencia (`STATIC_GEAR_STRESS`), su punto de spawn oficial está en la **Estación Dyno en $(X=14.0\text{m}, Y=0.4\text{m}, Z=0.0\text{m})$**, intencionalmente fuera de la pista de carreras.
   * La estación Dyno solo contaba con un `CollisionShape3D` invisible (sin malla 3D visible).
   * Dado que el chasis de la Prueba 4 compartía la misma arquitectura de largueros azules y ruedas que la Prueba 3, para el ojo humano pareció que el vehículo 3 avanzó 3 metros y **se teletransportó mágicamente flotando en el vacío fuera de la pista**.

---

### 5. Mejoras Implementadas para Erradicar la Ilusión Visual y Estabilizar el Supercar

1. **Plataforma Visual Distintiva para DynoStation ([dyno_station.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/dyno_station.gd)):**
   * Se incorporó una plataforma metálica visible de $4\text{m} \times 6\text{m}$ con acabado gris industrial (`DynoVisualPlatform`).
   * Se añadieron marcos perimetrales y postes de amarre en amarillo de seguridad (`DynoVisualFrame` y `DynoPostLeft/Right`).
   * Ahora resulta inequívoco que la posición $(X=14\text{m}, Z=0\text{m})$ es un banco de pruebas de taller separado de la pista.

2. **Pausa de Transición entre Ensayos ([harness_dispatcher.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_dispatcher.gd)):**
   * Se añadió `@export var inter_test_delay_sec: float = 0.6`.
   * Al finalizar cada prueba, el arnés se mantiene en pausa durante $0.6\text{s}$ antes de realizar el *despawn*, permitiendo al observador asimilar el resultado final del vehículo.
   * La consola informa con claridad meridiana la zona de cada prueba:
     `>>> [4/5] Preparando prueba: '04_Dyno_Estres_Engranajes' | Ubicación: [BANCO DYNO ESTÁTICO (X = 14m, Z = 0m)]`

3. **Estabilización Dinámica de `03_Supercar_Overdrive` ([core/blueprint_manager.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/core/blueprint_manager.gd)):**
   * **Ampliación de Distancia entre Ejes:** Se extendió el eje delantero de $Z = -3$ a $Z = -6$ (batalla de $45\text{cm}$ en lugar de $30\text{cm}$), cargando peso hacia adelante para impedir el caballito.
   * **Simetría de Torres:** Se añadieron bloques simétricos en el larguero derecho a $Y=6$ y $Y=9$, equilibrando la masa del motor izquierdo.
   * **Resultado Empírico:**
     * Roll máximo reducido de **$173.8^\circ$** a solo **$5.3^\circ$** (estabilidad lateral perfecta).
     * Pitch máximo contenido en **$24.6^\circ$** (sin caballito ni backflip).
     * Recorrido aumentado de **$2.5\text{m}$** a **$17.4\text{m}$** avanzando firmemente por la pista durante los **$7.0\text{ segundos}$** completos de simulación.

---

## 6. Guía Rápida de Uso del Arnés

### Cómo Correr la Batería Completa en la Terminal
```powershell
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless "res://tests/physical/run_physical_harness.tscn"
```

### Cómo Validar la Integridad Estructural de los Planos (.rsd)
```powershell
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_harness_suite_registry.gd"
```

### Cómo Interpretar los Veredictos del Resumen Final
| Veredicto | Significado Físico | Causa Habitual |
| :--- | :--- | :--- |
| **EXITO** | Cruzó la meta a más de $7\text{ m/s}$ sin volcar. | Relación de transmisión equilibrada y agarre adecuado. |
| **TIMEOUT** | No alcanzó los $50\text{m}$ en el tiempo límite. | Relación de transmisión demasiado corta (falta velocidad) o larga (falta aceleración). |
| **FALLO** | Vuelco ($Roll > 25^\circ$) o par insuficiente en dyno. | Centro de gravedad alto, vía estrecha o motor desconectado. |
