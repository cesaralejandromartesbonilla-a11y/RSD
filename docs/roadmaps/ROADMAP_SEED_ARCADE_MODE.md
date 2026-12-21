# 🌱 Hoja de Ruta Semilla: Refactorización Sostenible y Modo de Conducción Arcade

> **Estado:** Borrador semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Ramas sugeridas:** `refactor/core-modularization` (opcional previa) y `feature/arcade-driving-mode` (creadas desde `main`).  
> **Objetivo:** Hacer sostenible el proyecto eliminando deuda técnica (código espagueti y duplicación) e introducir una **variante de modo de juego más apegada a un arcade**, que preserve la esencia de construcción (motores, engranajes, ruedas, suspensiones, cadenas, mangueras y masa) sin depender de cadenas multi-joint frágiles para la conducción.

---

## 1. ¿Por Qué Nace Esta Rama? (Diagnóstico Empírico)

Tras las auditorías de Ronda 6 y las pruebas reales sobre `driving/drive_controller.gd`:

1. **Prototipo de tracción vs pérdida de potencia (`driving/drive_controller.gd:570-593`):**
   - El prototipo `use_slip_control` (objetivo de rueda relativo al suelo con radios reales `_wheel_real_radii`) mitiga en gran parte el "efecto hielo" y la vibración del vehículo reportados en [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md).
   - **Costo actual:** pierde una parte importante de la potencia máxima disponible. Queda pendiente ajustar la entrega de potencia/velocidad en el modo simulación.
2. **Fragilidad de "hacer todo con físicas" multi-cuerpo:**
   - [`ROUND6_SPRING_JOLT_VS_GODOT.md`](../reports/ROUND6_SPRING_JOLT_VS_GODOT.md): bajo **GodotPhysics**, el muelle `Generic6DOFJoint3D` no aplica fuerza elástica apreciable (se queda clavado en ~120.4 mm para `k=2200..40000`). Solo **Jolt** escala correctamente con `1/k`.
   - [`ROUND6_VELOCITY_SWEEP.md`](../reports/ROUND6_VELOCITY_SWEEP.md): a `≥ 40 m/s`, **GodotPhysics** colapsa (guiñada `3.9–7.6 rad/s`), mientras que **Jolt** es estable pero está saturado por `physics/jolt_physics_3d/limits/max_angular_velocity = 47.12 rad/s` (~16.5 m/s con `r=0.35 m`).
3. **Deuda arquitectónica y duplicación acumulada:**
   - Varios scripts críticos superan con creces el límite modular de `300` líneas (Regla Global 4) mezclando responsabilidades (spawn, física, UI, geometría, gráficos).
   - Hay lógica duplicada entre módulos de construcción, spawn, conducción y editor de terreno; antes de añadir un segundo modo de conducción, conviene extraer contratos compartidos para **no duplicar aún más**.

---

## 2. Dos Conclusiones Estratégicas

1. **Refactorización para sostenibilidad:** Extraer módulos pequeños y reutilizables (sin código duplicado) antes o al inicio de la rama, estableciendo una interfaz común entre ambos modos de conducción.
2. **Coexistencia de dos modos de conducción (Sim-Física vs Arcade):**
   - **Modo Simulación (existente):** Multi-cuerpo con joints (`Chassis -> SuspHub -> Knuckle -> Wheel`), conservado para pruebas mecánicas realistas y calibración futura en Jolt.
   - **Modo Arcade (nuevo en esta semilla):** Física simplificada y predecible (chasis como cuerpo único / *raycast suspension* o cinemática asistida) que **lee el mismo `VehicleGraph` y `PowertrainSolver`**, pero simula ruedas, suspensión, dirección, cadenas y mangueras de forma robusta y barata.

---

## 3. Líneas de Evolución Propuestas (Abiertas a Ajuste)

### 🔹 Bloque A — Auditoría de Duplicación y Contratos Compartidos
- Inventariar y consolidar funciones duplicadas (cálculo de radios de rueda, lecturas de superficie/agarre, masas/centros de masa, helpers de transformación).
- Extraer una interfaz/contrato común de conducción (`driving/contracts/` o equivalente) que separe:
  - **Entrada / Telemetría** (`throttle`, `steer`, `brake`, `rpm`, `speed`, `surface_mu`).
  - **Cálculo de tren motriz y límites** (`PowertrainSolver`, curva de par, combustible opcional, rotura de engranajes opcional).
  - **Actuador de movimiento** (`SimPhysicsDriveBackend` vs `ArcadeDriveBackend`).
- Priorizar el despiece gradual de los scripts monolíticos más afectados (solo lo que se toque primero, sin big-bang):
  - `driving/drive_controller.gd` (722+ líneas)
  - `driving/vehicle_spawner.gd` (1,389+ líneas)
  - `building/build_mode.gd` (1,646 líneas)
  - `core/part_mesh_factory.gd` (1,235 líneas)
  - `core/vehicle_graph.gd` (765 líneas)
  - `scenes/scene_setup.gd` (755 líneas)
  - `ui/hud_build.gd` (783 líneas)

### 🔹 Bloque B — Prototipo de Controlador Arcade (`ArcadeDriveBackend`)
- **Cuerpo único + suspensión por RayCast (`RayCast3D` / `PhysicsRayQueryParameters3D`):**
  - Eliminar la cadena `SuspHub -> Knuckle -> Wheel` con `Generic6DOFJoint3D` + doble `HingeJoint3D` en modo Arcade.
  - Calcular compresión de resorte/amortiguador ($F = k \cdot x - c \cdot v$), normal de suelo y punto de contacto con matemáticas explícitas y predecibles.
- **Tracción y curva arcade responsiva:**
  - Aplicar agarre longitudinal y lateral directo (con asistencia de estabilidad / control de deriva configurable) sin "efecto hielo" ni resonancias a los 3 s.
  - Mantener la relevancia de las piezas construidas: motor/engranajes → aceleración y velocidad punta real; neumáticos y bioma (`SurfaceMaterialDetector`) → agarre y derrape; masa y distribución → inercia y estabilidad; combustible opcional → autonomía.
- **Alta velocidad sin topes artificiales:**
  - Verificar estabilidad limpia a `20–83 m/s` (reutilizando el protocolo de `tests/physical/test_velocity_envelope.gd`) tanto en 60 Hz como en 120 Hz.

### 🔹 Bloque C — Paridad Visual y *Game Feel*
- Animar visualmente el giro de ruedas, dirección de ejes/nudillos, recorrido de suspensión (incluyendo 4 brazos y Trophy `377`), cadenas y mangueras usando el estado calculado por el backend Arcade.
- Mantener el audio sintetizado de motor (`EngineAudioSynth`), telemetría del HUD y `RaceTimerHud`.
- Añadir sensación arcade opcional: ligera inclinación de carrocería (*pitch/roll*), humo/marcas de derrape y suavizado de cámara.

### 🔹 Bloque D — Menú Principal, Selector de Modo y Calibración del Modo Sim-Física
- **Opción A (Implementada primero — overlay `MainMenu` en `main.tscn`):** Estado `GameState.MAIN_MENU` en `SceneSetup` + `ui/main_menu.gd` con tarjetas separadas para **Taller de Vehículos** y **Editor de Terreno y Vías**, acceso rápido a **Conducir**, checkbox `⛽ Consumo de combustible`, placeholder de física **`Simulación / Arcade`**, y botón `⬅ Menú` en `ModeSwitchMenu`.
- **Opción B (Propuesta futura — Escena Independiente `scenes/main_menu.tscn`):**
  - Separar por completo el ciclo de vida en escenas dedicadas (`scenes/main_menu.tscn`, `scenes/vehicle_workshop.tscn`, `scenes/terrain_editor.tscn`, `scenes/drive_arena.tscn`) usando un `AppRouter`/Autoload ligero para compartir vehículo y mapa activos.
  - **Ventajas:** Menor memoria/tiempo de arranque en cada modo, desacoplamiento real de `SceneSetup` (reduciendo sus `755` líneas) y menor riesgo de que estados del taller interfieran con el editor de terreno o la conducción.
  - **Cuándo migrar:** Junto con la refactorización modular (`Bloque A`) una vez validado el flujo UX con la Opción A.
- En paralelo o tras el MVP Arcade, decidir si el modo Sim-Física fija **Jolt Physics** como motor oficial y recalibra el prototipo de `drive_controller.gd:570-593` para recuperar la potencia máxima perdida.

### 🔹 Bloque E — Validación Empírica y Quality Gate
- Reutilizar `tests/physical/test_velocity_envelope.gd` y añadir un test físico comparativo (`Sim` vs `Arcade`) midiendo:
  - Estabilidad en recta (`20 / 40 / 60 / 83 m/s`).
  - Curvas y peraltes (`RoadV3Builder`).
  - Cambios de superficie (`asphalt`, `mud`, `gravel`, `grass`).
  - Ascenso de rampas y respuesta a masa/motor.
- Ejecutar `python tools/error_ledger_auditor.py --target <ruta>` y `tests/run_all_tests.ps1` antes de fusionar a `main`.

---

## 4. Preguntas Abiertas para Cerrar Antes de Programar

1. **Orden de trabajo:** ¿Hacemos primero una rama corta `refactor/core-modularization` (despiece de `driving/` y eliminación de duplicación) o refactorizamos incrementalmente dentro de `feature/arcade-driving-mode`?
2. **Nivel de "Arcade":** ¿Cuánto quieres simplificar la física?
   - *Opción 1 (Híbrido recomendado):* Cuerpo único `RigidBody3D` + suspensión `RayCast3D` + modelo de agarre/drift calibrado (se siente físico y divertido, cero jitter de joints).
   - *Opción 2 (Ultra-arcade):* `CharacterBody3D` / fuerzas cinemáticas muy guiadas (máximo control, menos física emergente en choques/saltos).
3. **Motor físico por defecto del proyecto:** ¿Fijamos **Jolt Physics** (ya probado que el muelle 6DOF y la estabilidad a alta velocidad funcionan en Jolt) revisando `max_angular_velocity`?
4. **Rotura de engranajes y físicas de sub-cuerpos (pistones/puentes de datos) en modo Arcade:** ¿Se mantienen opcionales/simplificadas o activas solo en modo Simulación?

---

## 5. Guía Rápida de Arranque

```powershell
# Partir desde main limpio
git checkout main
git pull origin main

# Opción A: Refactor previo (si se decide separar)
git checkout -b refactor/core-modularization

# Opción B: Directo a la semilla de modo arcade
git checkout -b feature/arcade-driving-mode
```

**Documentos base de referencia:**
- [`PHYSICS_TRACTION_JITTER_ISSUE.md`](../reports/PHYSICS_TRACTION_JITTER_ISSUE.md)
- [`ROUND6_SPRING_JOLT_VS_GODOT.md`](../reports/ROUND6_SPRING_JOLT_VS_GODOT.md)
- [`ROUND6_VELOCITY_SWEEP.md`](../reports/ROUND6_VELOCITY_SWEEP.md)
- [`CURRENT_STATE_AND_ROUND2_HANDOFF.md`](../reports/CURRENT_STATE_AND_ROUND2_HANDOFF.md)
