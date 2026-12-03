# Hoja de Ruta Jerárquica: Arnés de Validación Física Empírica en RSD
### De la dependencia de scripts matemáticos al banco de pruebas físicas en motor

> **Principio Rector:** La física de un vehículo se valida en el motor (fricción, colisiones, masa, inercia y suspensión en tiempo real), no en una pizarra matemática abstracta.  
> **Paradigma Constructivo:** Torre Eiffel (Etapa $\to$ Fase $\to$ Paso: Cero apresuramiento, cimientos sólidos antes de levantar la estructura).  
> **Referencia Técnica:** Cumplimiento estricto de [Docs/architecture/physical_validation_harness.md](file:///c:/Users/cesar/Desktop/skill/Docs/architecture/physical_validation_harness.md) y [Docs/architecture/hierarchical_roadmap_standard.md](file:///c:/Users/cesar/Desktop/skill/Docs/architecture/hierarchical_roadmap_standard.md).

---

## 1. Visión y Arquitectura de los Cuatro Pilares

El objetivo de este sistema es sustituir las pruebas unitarias que solo calculan números estáticos por una **Escena de Pruebas Físicas Automatizada** en Godot 4. El sistema ejecuta una cola de vehículos construidos a partir de **planos (Blueprints `.rsd`)**, evaluando cada vehículo de forma aislada y secuencial:

```mermaid
flowchart TD
    subgraph Arnés ["Arnés de Validación Física Automatizada"]
        D["1. Desencadenador<br/>(HarnessDispatcher)<br/>Gestiona cola de planos y ciclo de vida"]
        V["2. Validador<br/>(HarnessValidator)<br/>Define suites: estáticas vs dinámicas"]
        R["3. Recopilador<br/>(HarnessCollector)<br/>Telemetría continua: qué y por qué pasó"]
        C["4. Cronómetro<br/>(HarnessTimer)<br/>Medición modular y benchmarking"]
    end

    Cola["Cola de Planos (.rsd)<br/>Vehículo A, B, C..."] --> D
    D -->|Instancia secuencial| Spawner["VehicleSpawner (res://driving)"]
    Spawner -->|Cuerpo físico| Arena["Arena de Pruebas (Area3D + Pista)"]
    Arena -->|Frames físicos 60Hz| R
    R -->|Telemetría estructurada| V
    C -->|Mide tiempos de módulo y test| V
    V -->|Veredicto: Éxito / Fallo| D
    D -->|Despawn & siguiente| Spawner
```

### Los 4 Pilares del Arnés:
1. **El Desencadenador (`HarnessDispatcher`):**
   - Consume una lista ordenada de planos seleccionados.
   - Carga el blueprint con `BlueprintManager` y genera el vehículo físico vía `VehicleSpawner`.
   - Espera a que el vehículo termine su prueba antes de destruirlo limpiamente (`despawn()`) y pasar al siguiente.
2. **El Recopilador (`HarnessCollector`):**
   - Monitorea frame a frame (`_physics_process`) velocidad lineal/angular, aceleración, derrape de ruedas (slip ratio), par de transmisión, temperatura/estrés y actitud (roll, pitch).
   - Genera salidas estructuradas en consola: `[TEST-FISICO:EXITO]` o `[TEST-FISICO:FALLO]` explicando **QUÉ PASÓ Y POR QUÉ PASÓ**.
3. **El Validador (`HarnessValidator`):**
   - Alberga la lógica de escenarios:
     - **Pruebas Estáticas (Sin movimiento):** Dyno / banco de estrés de engranajes a par bloqueado, comprobación de integridad mecánica y relación de reducción/overdrive bajo carga estática.
     - **Pruebas Dinámicas (Con movimiento):** Aceleración en recta de 50m hacia sensor `Area3D`, velocidad punta, estabilidad anti-vuelco ($|\text{roll}| < 25^\circ$) y adherencia en tracción.
4. **El Cronómetro (`HarnessTimer`):**
   - Mide el tiempo de ejecución discriminado por módulos: tiempo de carga de plano, tiempo de andamiaje físico (spawn), tiempo de estabilización física inicial, duración efectiva de la prueba y tiempo de limpieza (teardown).
   - Mide la duración total individual de cada prueba, permitiendo perfilar rendimiento de motor y latencias de física.

---

## 2. Catálogo Requerido de Planos para Pruebas

Para alimentar este arnés, necesitaremos los siguientes perfiles de vehículos (a construir con el constructor del juego o provistos como presets):

| ID Plano | Nombre del Plano | Tipo de Ensayo | Propósito Mecánico |
|---|---|---|---|
| **BP-01** | `01_Recta_Directa_1_1.rsd` | Dinámico (Aceleración) | Chasis simple 4 ruedas, tracción trasera 1:1 directa. Línea base de aceleración rectilínea en 50m. |
| **BP-02** | `02_Torque_Reduccion_3_1.rsd` | Dinámico (Tracción/Par) | Chasis con reducción 3:1 (Gear 8 $\to$ Gear 24). Evaluar empuje inicial, aceleración 0-10 m/s y agarre. |
| **BP-03** | `03_Velocidad_Overdrive.rsd` | Dinámico (Punta) | Chasis con overdrive 0.33:1 (Gear 24 $\to$ Gear 8). Evaluar velocidad máxima y estabilidad a altas RPM. |
| **BP-04** | `04_Dyno_Estres_Engranajes.rsd` | Estático (Sin avance) | Chasis fijado o ruedas bloqueadas con tren de engranajes bajo aceleración sostenida a fondo. Evaluar resistencia a rotura por torsión y pérdidas mecánicas. |
| **BP-05** | `05_Estabilidad_Centro_Alto.rsd` | Dinámico (Anti-vuelco) | Chasis con centro de gravedad elevado ($Y \ge 1.2\text{m}$). Evaluar límite de estabilidad y detección de vuelco dinámico ($|\text{roll}| > 30^\circ$). |

---

## 3. Jerarquía de Implementación (Etapa $\to$ Fase $\to$ Paso)

### ETAPA 1: Cimientos y Arquitectura de la Escena de Pruebas Físicas

#### Fase 1.1: Especificación de Datos y Contratos de los 4 Módulos
- **Prerrequisitos:** Ninguno (arranque del arnés).
- **Objetivo:** Definir las clases base, estructuras de datos (`HarnessTelemetry`, `HarnessResult`, `TestProfile`) y señales para comunicar el Desencadenador, Recopilador, Validador y Cronómetro de forma desacoplada.
- **Pasos:**
  - [X] `[E1-F1-P01]` Crear `tests/physical/harness_contracts.gd` con enumeraciones de suites de test (`STATIC_GEAR_STRESS`, `DYNAMIC_ACCELERATION`, `DYNAMIC_HANDLING`), estados del arnés y clases de datos de telemetría.
  - [X] `[E1-F1-P02]` Definir el formato de salida estandarizado `[TEST-FISICO:EXITO|FALLO]` ("Qué pasó y Por qué pasó") compatible con la especificación global.
- > **Gate de Cierre de Fase 1.1 (DoD):**
  > - [X] Contratos de datos compilables en Godot 4 sin errores de sintaxis.
  > - [X] Estructuras preparadas para recibir tanto telemetría estática como dinámica.

#### Fase 1.2: Escena Base de Ensayos Físicos (`physical_harness_arena.tscn`)
- **Prerrequisitos:** Fase 1.1 completada.
- **Objetivo:** Construir la arena física mínima en Godot: pista plana con fricción estandarizada ($\mu = 0.8$), zona de meta con sensor `Area3D`, y estación estática (Dyno) para pruebas de banco.
- **Pasos:**
  - [X] `[E1-F1-P03]` Crear `tests/physical/physical_harness_arena.tscn` con geometría optimizada (pista plana de 100m, iluminación direccional neutra, colisión con `PhysicsMaterial` de fricción calibrada).
  - [X] `[E1-F1-P04]` Implementar el nodo `GoalArea3D` al final de la recta para detectar la entrada del vehículo físico.
  - [X] `[E1-F1-P05]` Configurar estación de dyno / fijación para vehículos de prueba estática (sin movimiento).
- > **Gate de Cierre de Fase 1.2 (DoD):**
  > - [X] La escena carga limpiamente en Godot sin dependencias circulares ni errores de nodos.
  > - [X] Pista y sensores físicos verificados con colisiones activas a 60 Hz.

---

### ETAPA 2: Implementación Modular de los Cuatro Pilares del Arnés

#### Fase 2.1: Módulo Cronómetro (`HarnessTimer`)
- **Prerrequisitos:** Fase 1.2 completada.
- **Objetivo:** Implementar la medición modular de latencia interna (carga de blueprint, instanciación física, simulación activa, limpieza) y tiempo total por vehículo con precisión de microsegundos (`Time.get_ticks_usec`).
- **Pasos:**
  - [X] `[E2-F1-P01]` Crear `tests/physical/harness_timer.gd` con métodos para registrar hitos temporales por fase de ciclo de vida (`mark_stage_start`, `mark_stage_end`).
  - [X] `[E2-F1-P02]` Implementar cálculo de duraciones y generación de tabla de benchmarking en consola (tiempo de spawn vs tiempo de simulación física).
- > **Gate de Cierre de Fase 2.1 (DoD):**
  > - [X] Cronómetro reporta tiempos independientes para cada fase de la prueba sin desviaciones temporales.

#### Fase 2.2: Módulo Recopilador de Telemetría (`HarnessCollector`)
- **Prerrequisitos:** Fase 2.1 completada.
- **Objetivo:** Capturar telemetría continua del vehículo físico en cada tick de físicas (`_physics_process`).
- **Pasos:**
  - [X] `[E2-F2-P01]` Crear `tests/physical/harness_collector.gd` con muestreo de velocidad lineal, aceleración longitudinal, roll, pitch, RPM del motor, torque articular y deslizamiento de neumáticos.
  - [X] `[E2-F2-P02]` Implementar formateo de diagnóstico en tiempo real y generación del reporte final "Qué pasó y Por qué pasó".
- > **Gate de Cierre de Fase 2.2 (DoD):**
  > - [X] El recopilador procesa datos físicos reales del `VehicleSpawner` sin causar caídas de frames ni llamadas repetitivas.

#### Fase 2.3: Módulo Validador de Ensayos (`HarnessValidator`)
- **Prerrequisitos:** Fase 2.2 completada.
- **Objetivo:** Implementar los criterios de evaluación cuantitativa para tests estáticos y dinámicos.
- **Pasos:**
  - [X] `[E2-F3-P01]` Crear `tests/physical/harness_validator.gd` con soporte para suite estática (test de estrés de engranajes: detección de rotura o bloqueo a par máximo sin traslación requerida).
  - [X] `[E2-F3-P02]` Implementar suite dinámica (aceleración rectilínea hacia `Area3D`, límites de velocidad de entrada, umbral máximo de vuelco $|\text{roll}| < 25^\circ$, detección de timeout/estancamiento).
- > **Gate de Cierre de Fase 2.3 (DoD):**
  > - [X] El validador emite veredictos claros (`PASSED` / `FAILED`) basados en métricas físicas comprobables.

#### Fase 2.4: Módulo Desencadenador y Gestor de Cola (`HarnessDispatcher`)
- **Prerrequisitos:** Fases 2.1, 2.2 y 2.3 completadas.
- **Objetivo:** Implementar el orquestador secuencial que toma una lista de planos, los genera uno por uno, espera su terminación y limpia la escena antes del siguiente.
- **Pasos:**
  - [X] `[E2-F4-P01]` Crear `tests/physical/harness_dispatcher.gd` integrando máquina de estados (`IDLE`, `SPAWNING`, `RUNNING_TEST`, `TEARDOWN`, `FINISHED`).
  - [X] `[E2-F4-P02]` Implementar carga automática desde `BlueprintManager` y generación con `VehicleSpawner`.
  - [X] `[E2-F4-P03]` Asegurar la secuencia estricta: un vehículo no se instancia hasta que el anterior ha completado su test, generado su reporte y sido liberado de memoria (`despawn()`).
- > **Gate de Cierre de Fase 2.4 (DoD):**
  > - [X] Ejecución en serie demostrada con al menos 2 planos sin interferencias físicas ni fugas de memoria.

---

### ETAPA 3: Integración de Planos Reales, Ensayos en Serie y Verificación

#### Fase 3.1: Configuración de los Planos de Prueba
- **Prerrequisitos:** Etapa 2 completada.
- **Objetivo:** Disponer de los planos `BP-01` a `BP-05` listos para ser consumidos por el arnés (vía presets en `user://blueprints/` o construidos por el usuario en el editor).
- **Pasos:**
  - [X] `[E3-F1-P01]` Registrar o verificar la presencia de los planos requeridos en el gestor de planos.
  - [X] `[E3-F1-P02]` Asociar a cada plano su perfil de prueba correspondiente en el arnés (cuál va a dyno de engranajes y cuál va a aceleración de recta).
- > **Gate de Cierre de Fase 3.1 (DoD):**
  > - [X] Todos los planos son legibles y válidos según `BlueprintManager` y `VehicleValidator`.

#### Fase 3.2: Ejecución Completa y Verificación en Caliente (Godot-AI / Headless)
- **Prerrequisitos:** Fase 3.1 completada.
- **Objetivo:** Correr la suite física completa de principio a fin, verificar logs limpios y validar la fidelidad física del motor.
- **Pasos:**
  - [X] `[E3-F2-P01]` Ejecutar la escena del arnés mediante Godot en modo headless o con el addon Godot-AI conectado.
  - [X] `[E3-F2-P02]` Verificar el reporte consolidado con los tiempos del Cronómetro y los diagnósticos del Recopilador para cada vehículo.
  - [X] `[E3-F2-P03]` Documentar los resultados y persistir los hallazgos en la memoria del proyecto.
- > **Gate de Cierre de Fase 3.2 (DoD):**
  > - [X] Todos los tests corren secuencialmente de forma autónoma.
  > - [X] Salida de telemetría limpia y legible con tiempos exactos por módulo.
