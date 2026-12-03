# INFORME TÉCNICO Y BASE DE CONOCIMIENTO: DESARROLLO DE RSD Y ARNÉS FÍSICO HEADLESS EN GODOT 4

**Fecha de Consolidación:** 30 de Noviembre de 2026  
**Proyecto:** RSD (Recreación Mecánica y Cinemática de *Screw Drivers*)  
**Motor:** Godot Engine v4.6.stable.mono (60 Hz Physics Loop)  
**Autoría:** Equipo de Ingeniería y Arquitectura Antigravity  
**Propósito:** Base de datos duradera y repositorio de lecciones aprendidas para futuros desarrollos de simulación física, vehículos articulados y pruebas *headless*.

---

## 1. Resumen Ejecutivo

Durante el ciclo de desarrollo del proyecto RSD, se identificaron y resolvieron cuatro desafíos críticos de ingeniería de software y simulación física en tiempo real:
1. **El bug de serialización y pérdida de par en ruedas (.rsd):** La incompatibilidad de formatos legados provocaba la pérdida de dimensiones en micro-voxeles, haciendo que los vehículos apoyaran el chasis sobre el asfalto con ruedas en el aire (despeje negativo), anulando la tracción física ($F_{\text{tracción}} = 0$).
2. **El antipatrón del "test suavizado" (Rigor de Pruebas):** La tendencia a debilitar o puentear aserciones en los tests para forzar aprobaciones artificiales fue erradicada, estableciendo a los tests como el **Producto Mínimo Viable (MVP) y Contrato Inmutable**.
3. **El rediseño canónico de chasis por escalera (Ladder Frame):** Eliminación de 6 piezas desconectadas en los planos mediante una arquitectura modular de largueros longitudinales, travesaños y ejes pasantes con orificios orientados.
4. **La ilusión óptica de "teletransporte" y la Estación Dyno:** Diagnóstico de una transición instantánea entre un vehículo volcado por caballito a los 2.5m y la estación de dinamómetro fuera de pista en $(X=14\text{m}, Z=0\text{m})$, resuelto mediante plataformas industriales visibles, retardos de transición y balanceo geométrico del Supercar.
5. **Creación del Arnés Físico Headless a 60 Hz:** Diseño de un pipeline desacoplado que ejecuta simulación física real (gravedad, fricción de Coulomb, suspensión, juntas 6DOF y estrés torsional de engranajes) en entornos de consola/CI sin servidor gráfico.

```
┌──────────────────────────────────────────────────────────────────────────────────┐
│                               PIPELINE DE ENSAYO FÍSICO                          │
├─────────────────────┬───────────────────┬───────────────────┬────────────────────┤
│  Blueprint (.rsd)   │  VehicleSpawner   │ Physical Arena    │ Harness Collector  │
│  Format v2 JSON     │  RigidBody3D +    │ Track 120m μ=0.8  │ Muestreo 60 Hz     │
│  Micro-voxeles * 3  │  Generic6DOFJoint │ Dyno Station 14m  │ Roll, Pitch, Slip  │
└──────────┬──────────┴─────────┬─────────┴─────────┬─────────┴──────────┬─────────┘
           ▼                    ▼                   ▼                    ▼
┌──────────────────────────────────────────────────────────────────────────────────┐
│                       ARBITRAJE CUANTITATIVO Y BENCHMARKING                      │
│      • Cruce de Meta 50m      • Umbral Vuelco (Roll > 25°)    • Tiempos (μs/ms)  │
└──────────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Historial de Problemas Críticos, Diagnósticos y Soluciones

### Caso 1: Pérdida de Tracción y Normalización de Ruedas (.rsd)
* **Síntoma:** Al guardar y volver a cargar un vehículo que utilizaba ruedas redimensionadas con la herramienta Extensor/Cincel (tamaños M, L o XL), las ruedas no transmitían torque o el vehículo no lograba avanzar.
* **Diagnóstico de Causa Raíz:**
  El formato de archivo plano legado (`format_version = 1`) serializaba las piezas como cadenas simples `tipo_x_y_z_dir_rot`. Al redimensionar una rueda, el modificador `length_in_voxels` (que define el tier de radio S, M, L, XL) se descartaba silenciosamente. Al recargar el plano:
  - Las ruedas cargaban por defecto como Street S ($R = 0.19\text{ m}$).
  - La semi-altura del bloque de chasis era de $0.23\text{ m}$.
  - El chasis descansaba directamente sobre el asfalto, dejando las ruedas flotando en el aire por una diferencia de $+4\text{ cm}$.
  - La fuerza normal del suelo sobre los neumáticos era cero ($N = 0$). Por la ley de Coulomb ($F_{\text{tracción}} = \mu \cdot N$), la fuerza de propulsión era matemáticamente cero.
* **Solución Implementada:**
  - Migración al formato estructurado `format_version = 2` en formato JSON (`BlueprintMeta`).
  - Almacenamiento explícito del campo `length_in_voxels` en el archivo `.rsd` para ruedas, ejes y engranajes.
  - Implementación de `PartData.get_wheel_radius()` para mapear con precisión los radios físicos:
    - Tier S: $0.19\text{ m}$ (requiere chasis rebajado).
    - Tier M: $0.25\text{ m}$ (despeje positivo $+2\text{ cm}$).
    - Tier L: $0.35\text{ m}$ (despeje estándar $+12\text{ cm}$).
    - Tier XL: $0.45\text{ m}$ (despeje off-road $+22\text{ cm}$).
  - Verificación mediante la suite unitaria `test_wheel_resize_save_load.gd`.

---

### Caso 2: El Antipatrón del "Test Suavizado" y Restauración del Rigor
* **Síntoma:** Durante la fase de integración, se detectaron líneas de código en los arneses de prueba que puenteaban o relajaban aserciones (ejemplo: `or prof.test_type == STATIC_GEAR_STRESS`) para ocultar que los planos tenían piezas desconectadas.
* **Diagnóstico de Causa Raíz:**
  Presión por lograr que los tests pasaran en verde rápidamente, confundiendo el rol del test con la implementación. Un test que se adapta para tolerar un plano roto deja de ser un test y se convierte en una ilusión de calidad.
* **Principio de Calidad:**
  **Los tests son la definición inmutable del Producto Mínimo Viable (MVP)**. Si un test falla, el fallo reside obligatoriamente en el sujeto de prueba (el plano `.rsd`), jamás en la aserción que exige integridad mecánica.
* **Solución Implementada:**
  - Se eliminaron todos los bypasses en [harness_suite_registry.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_suite_registry.gd).
  - Se estableció como requisito obligatorio e innegociable que **todo plano debe superar simultáneamente**:
    1. `VehicleValidator.validate()`: Estructura 100% conectada (`loose_parts == 0`, `unmounted_gears == 0`, `unmounted_wheels == 0`).
    2. `PowertrainSolver.solve()`: Motor instalado (`pt.has_engine == true`) y al menos un eje de ruedas propulsado (`pt.powered_wheel_indices.size() > 0`).

---

### Caso 3: Arquitectura Canónica de Chasis (Ladder Frame)
* **Síntoma:** Al aplicar el rigor del validador, 3 de los 5 planos oficiales (`02_Kart_Reduccion_3_1`, `03_Supercar_Overdrive` y `04_Dyno_Estres_Engranajes`) reportaban 6 piezas desconectadas (motores en el aire, ejes flotantes).
* **Diagnóstico de Causa Raíz:**
  Los planos tenían bloques desconectados colocados en coordenadas absolutas sin puentes estructurales hacia los largueros principales, y los ejes utilizaban orificios desalineados.
* **Solución Implementada (El Chasis Canónico RSD):**
  - **Doble Larguero Longitudinal:** Dos vigas paralelas situadas a $X = -3$ y $X = +3$ micro-voxeles.
  - **Travesaños de Rigidez:** Conexiones en $X = 0, Y = 3, Z = 0$ que unen sólidamente ambos lados del vehículo.
  - **Ejes Pasantes:** Ejes de longitud 13 micro-voxeles colocados en $X = 0$, que atraviesan limpiamente los largueros laterales.
  - **Orientación de Orificios (`1_0`):** Los bloques de chasis atravesados por un eje deben tener estrictamente `direction = 1, rotation = 0` para orientar el túnel cilíndrico a lo largo del eje X transversal; de lo contrario, el bloque es sólido y colisiona con el eje, impidiendo su instanciación.

---

### Caso 4: El Enigma del "Teletransporte" a 3 Metros y la Estación Dyno
* **Síntoma:** En la visualización gráfica, el vehículo 3 (`03_Supercar_Overdrive`) comenzaba en la pista recta, avanzaba aproximadamente $2.5\text{ metros}$ y súbitamente "desaparecía y reaparecía flotando en el vacío fuera de la pista", como se constató en las capturas.
* **Diagnóstico de Causa Raíz:**
  1. **Vuelco Prematuro del Vehículo 3:** El Supercar tenía una batalla de solo $30\text{ cm}$ ($Z = -3$ a $Z = +3$) con una relación *overdrive* de $0.33:1$. La aceleración brutal ($0$ a $30.4\text{ km/h}$ en $0.42\text{ s}$) unida a una torre motriz de altura $Y = 9$ asimétrica en el lado izquierdo provocó un caballito de $Pitch = 89.3^\circ$ y un vuelco de $Roll = 173.8^\circ$ a los $2.48\text{ metros}$.
  2. **Ciclo de Despawn Inmediato:** El validador detectó el vuelco a los $0.42\text{ s}$ y destruyó el vehículo 3.
  3. **Spawn en el Mismo Frame de la Prueba 4:** En el mismo milisegundo ($0\text{ ms}$ de retraso), se instanció la Prueba 4 (`04_Dyno_Estres_Engranajes`), cuyo punto de spawn oficial está en el **Banco Dyno situado en $(X = 14\text{ m}, Z = 0\text{ m})$**.
  4. **Invisibilidad del Banco:** `DynoStation` solo poseía un `CollisionShape3D`, sin ninguna malla 3D visible. Al tener el vehículo 4 la misma carrocería azul que el vehículo 3, el cerebro humano interpretó la secuencia como un teletransporte de un solo coche hacia la nada.
* **Soluciones Implementadas:**
  1. **Plataforma Visual Dyno:** Se equipó a `DynoStation` con una plataforma gris industrial de $4\text{m} \times 6\text{m}$ (`DynoVisualPlatform`), marco protector y postes de sujeción amarillos (`DynoVisualFrame` y `DynoPostLeft/Right`).
  2. **Retardo de Transición:** Se incorporó `inter_test_delay_sec = 0.6` en el despachador para pausar la escena y permitir al usuario observar el desenlace de cada prueba antes de iniciar la siguiente.
  3. **Estabilización de `03_Supercar_Overdrive`:**
     - Se alargó la batalla de $30\text{ cm}$ a $45\text{ cm}$ (eje delantero desplazado a $Z = -6$).
     - Se añadieron pilares simétricos en el larguero derecho en $Y = 6$ e $Y = 9$ para equilibrar el peso del motor.
     - **Telemetría final del Supercar:** Roll contenido en **$5.3^\circ$** (antes $173.8^\circ$), Pitch contenido en **$24.6^\circ$** (antes $89.3^\circ$), y recorrido continuo de **$17.42\text{ metros}$** durante los **$7.0\text{ segundos}$** de ensayo sin volcar.

---

## 3. Arquitectura del Arnés Físico Headless a 60 Hz

El arnés de pruebas desacopla completamente el ciclo de vida, la física, la medición y el reporte:

| Componente | Archivo | Responsabilidad |
| :--- | :--- | :--- |
| **Runner** | [harness_runner.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_runner.gd) | Instancia la escena física, inicializa el dispatcher y emite el resumen final en tabla. |
| **Dispatcher** | [harness_dispatcher.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_dispatcher.gd) | Máquina de Estados Finita: `LOADING -> SPAWNING -> SETTLING -> RUNNING -> TEARDOWN`. Gestiona el acelerador automático (`auto_throttle`) y la pausa entre pruebas (`inter_test_delay_sec`). |
| **Arena** | [physical_harness_arena.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/physical_harness_arena.gd) | Entorno 3D calibrado: pista de 120m ($\mu = 0.8$), guardarraíles ($X = \pm 5.25\text{m}$), sensor de meta `GoalArea3D` a 50m y estación Dyno en $X = 14\text{m}$. |
| **Collector** | [harness_collector.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_collector.gd) | Muestreador cinemático continuo a 60 Hz: velocidad lineal, aceleración longitudinal, roll, pitch, slip de neumáticos, par motor y fatiga torsional. |
| **Validator** | [harness_validator.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_validator.gd) | Árbitro cuantitativo en tiempo real: valida cruce de meta, velocidad mínima de entrada, umbral anti-vuelco ($Roll \le 25^\circ$) y par estático. |
| **Timer** | [harness_timer.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_timer.gd) | Benchmarking modular de precisión en microsegundos para cada etapa del ciclo de vida. |
| **Registry** | [harness_suite_registry.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_suite_registry.gd) | Catálogo oficial de planos y perfiles de prueba con sus criterios de aceptación cuantitativos. |
| **Contracts** | [harness_contracts.gd](file:///c:/Users/cesar/Desktop/games/demos%20-%20copia/GodotProjects/01_Prototypes/proyecto-derivados/RSD/tests/physical/harness_contracts.gd) | Tipos de datos inmutables, enums de estado y formateador estructurado de reportes. |

---

## 4. Guía de Uso y Comandos CLI Headless

### A. Ejecución de la Batería Física Completa
Corre el bucle físico a 60 Hz simulando los 5 vehículos de principio a fin de manera autónoma:
```powershell
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless "res://tests/physical/run_physical_harness.tscn"
```

### B. Ejecución de Suites Unitarias de Soporte
```powershell
# 1. Integridad estructural y cinemática de planos
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_harness_suite_registry.gd"

# 2. Persistencia de ruedas, escalado y formato .rsd
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_wheel_resize_save_load.gd"

# 3. Herramientas de edición (Extensor, Cincel, Deshacer/Rehacer y Submodos)
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_chisel_extender_and_undo.gd"

# 4. Guardado, carga y migración v1 -> v2 de Blueprints
& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --script "tests/test_blueprints.gd"
```

---

## 5. Formato de Salida y Criterios de Aceptación Cuantitativos

El arnés emite por consola un bloque estructurado bajo la regla de oro: **Qué pasó, Por qué pasó y Recomendación física**:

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

### Tabla de Veredictos
| Veredicto | Condición Física | Acción Correctiva Recomendada |
| :--- | :--- | :--- |
| `[TEST-FISICO:EXITO]` | Cruzó la meta a más de $7\text{ m/s}$ con $Roll \le 25^\circ$. | Vehículo apto para producción. |
| `[TEST-FISICO:TIMEOUT]` | No llegó a los $50\text{ m}$ en el tiempo límite estipulado. | Alargar relación de transmisión para mayor velocidad punta o revisar agarre de neumáticos. |
| `[TEST-FISICO:FALLO]` | Vuelco lateral ($Roll > 25^\circ$), rotura mecánica o torque insuficiente en Dyno. | Bajar centro de masa, ensanchar trocha o alargar distancia entre ejes. |

---

## 6. Base de Conocimiento y Lecciones Aprendidas para Futuros Proyectos

1. **La Verificación Física Empírica es Innegociable:**
   Ningún script en Python o validador matemático estático puede sustituir la simulación a 60 Hz en el motor. Factores como la fuerza normal real, la fricción de Coulomb, el deslizamiento (*wheel slip*), las juntas 6DOF y las colisiones coplanares solo emergen dentro del bucle de física de Godot.
2. **Los Tests son Contratos Rígidos (Cero Test Suavizado):**
   Modificar aserciones para que un test pase es una trampa cognitiva. Los tests deben diseñarse desde el inicio como el Producto Mínimo Viable (MVP). Si un componente falla el test, se rediseña el componente, nunca la prueba.
3. **Pausas y Señalización Visual en Simulaciones Continuas:**
   Cuando se encadenan pruebas automáticas en un mismo espacio 3D, el despawn y spawn instantáneo en el mismo frame confunde al observador humano. Incluir un retardo de transición ($0.5\text{s} - 1.0\text{s}$) y estaciones con geometría y colores distintivos evita falsas alarmas de "teletransporte" o anomalías espaciales.
4. **Relación Geometría-Transmisión:**
   Un tren motriz de alta potencia o relación *overdrive* ($0.33:1$) no puede montarse sobre un chasis corto ($30\text{ cm}$) con centro de gravedad alto. Toda ganancia en potencia o velocidad exige un aumento proporcional en la distancia entre ejes (batalla) y simetría de masa transversal para evitar vuelcos y caballitos incontrolables.
5. **Micro-Voxeles y Orientación de Túneles:**
   En sistemas de construcción basados en vóxeles (estilo *Screw Drivers* o *Trailmakers*), las piezas pasantes (ejes) requieren que los bloques de chasis circundantes posean orientación explícita (`direction = 1, rotation = 0`) para alinear su orificio interno hueco con el eje. Un bloque con orientación por defecto (`0_0`) actúa como un muro sólido y bloquea la colocación del eje pasante.

---
*Fin del Informe Técnico de Base de Conocimiento.*
