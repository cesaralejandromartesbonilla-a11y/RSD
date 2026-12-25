# 🌱 Borrador Semilla (Bloque Aparte): `FULL Simulación` — Referencia: *Geareo*

> **Estado:** Documento conceptual aislado / Exploración de arquitectura (**NO es un contrato cerrado**).  
> **Documento padre:** [`ROADMAP_SEED_VEHICLE_EDITOR_ROUND2.md`](ROADMAP_SEED_VEHICLE_EDITOR_ROUND2.md)  
> **Por qué vive aparte:** ***Geareo*** desafía los supuestos de construcción y resolución mecánica de RSD (`VehicleGraph`, `PartConfig`, `CELL_SIZE`, `MICRO_CELL_SIZE`, `PowertrainSolver` y `BlueprintManager`). No debe mezclarse dentro de la rama del editor de vóxeles.  
> **Ventaja de reconocimiento:** Se puede tener **acceso al juego compilado (*Geareo*)** para inspeccionar cómo funciona realmente por dentro (igual que se hizo con *Trailmakers*) y evitar sorpresas arquitectónicas — p. ej. descubrir que en realidad sí usa algún tipo de rejilla/vóxeles discretos o solvers analíticos en lugar de física pura.

---

## 1. Motivación

`FULL Simulación` nace de la frustración opuesta a `FULL Arcade`: **no poder construir un mecanismo 100% fiel a lo previsto** porque la rejilla de micro-vóxeles (`0.1667 m`), las rotaciones discretas y las relaciones matemáticas precalculadas impiden tolerancias libres, engranajes reales de cualquier tamaño/ángulo o transmisiones mecánicas emergentes.

---

## 2. Qué Define a *Geareo* (y Por Qué Desafía a RSD)

| Dimensión | RSD Actual (`Voxel / Micro-Voxel`) | `FULL Simulación` (Ref. *Geareo*) | Impacto Arquitectónico |
| :--- | :--- | :--- | :--- |
| **Espacio de construcción** | Coordenadas enteras `Vector3i` (`MICRO_CELL_SIZE = 0.1667 m`). | **Continuo en 3D** (`Transform3D` libre: posición y rotación arbitrarias). | `VehicleGraph` (`Vector3i -> PartConfig`) **no sirve** para indexar piezas sin rejilla. |
| **Tamaño de piezas** | Discreto (`footprint`, `length_in_voxels`). | **Escalado y estiramiento continuo** sin romper la física. | Requiere mallas paramétricas y colisionadores recalculados en vivo. |
| **Engranajes y transmisión** | Grafo lógico `PowertrainSolver` (sin deslizamiento ni malla física de dientes). | **Engrane físico real de dientes** (rectos, cónicos, cremallera, corona, planetarios) transmitiendo fuerza y RPM por contacto real. | Exige colisionadores de dientes precisos y **sub-stepping / iteraciones altas** en Jolt a 120–240 Hz (o solver de contactos dedicado). |
| **Vapor, neumática y fluidos** | Flujos escalares por grafo (`hose_network_solver`). | **Calderas, tuberías, válvulas y pistones** con presión física real acoplada a los mecanismos. | Requiere modelo de presión/caudal acoplado a fuerzas lineales reales. |
| **Unión de piezas** | Adyacencia de vóxeles / sub-cuerpos de pistón. | **Soldadura / "super glue" explícita** entre cuerpos arbitrarios + *ghost bodies* durante el montaje para evitar explosiones por solape. | Nuevo formato de grafo de restricciones (`Body + Joint/Weld list`), no mapa de vóxeles. |
| **Formato de guardado** | `.rsd` v2 basado en vóxeles. | Nuevo formato (ej. `.rsdmech` / `.rsdfree`) basado en `Transform3D`, parámetros geométricos y lista de uniones. | Separado del serializer actual (posible importación *one-way* desde `.rsd` v2). |

---

## 3. Principio Clave: NO Hacer Todo 100% Físico — "Hornos" en Tiempo de Ejecución

> **Lección aprendida en RSD:** Intentar resolver **todo** con física pura (colisiones diente-a-diente y cadenas de joints rígidos) es una **pésima práctica** en tiempo real (inestable, lenta, propensa a vibración y *tunneling*).

### Arquitectura de "Hornos" Ligeros (*Runtime Bakers*)
En lugar de ejecutar siempre el **horneado completo** (el proceso pesado que construye el vehículo real para conducir en el mapa), dividir el cálculo en **uno o varios hornos incrementales en tiempo de ejecución** dentro del propio **modo de construcción**:
- **Propósito:** permitir construir libremente y **testear el mecanismo dentro del taller en vivo** (aunque no sea 1:1 exacto con la física del mapa), acelerando drásticamente la iteración.
- **Horno de piezas móviles (solver empírico / analítico):**
  - Módulo dedicado que identifica subconjuntos móviles (engranajes, ejes, levas, pistones, eslabones) y los resuelve de forma **empírica/matemática** (ratios, fases, límites de interferencia y par estimado) en lugar de depender únicamente de contactos rígidos del motor físico.
  - *Advertencia:* este solver requiere bastante trabajo de diseño, invariantes y validación para evitar errores silenciosos o divergencias entre la vista previa del taller y el comportamiento real en el mapa.
- **Horneado completo (solo al salir a conducir):** se ejecuta únicamente cuando el usuario entra al mapa real con el vehículo.

---

## 4. Enfoque Seguro: Aislamiento Total (Sandbox / Módulo Paralelo)

Para no desestabilizar ni romper ninguno de los sistemas actuales de RSD (`Arcade`, `Simulación`, `Terreno`, `Agua`, `Aéreo`):
1. **Primero hacer reconocimiento del juego compilado (*Geareo*)** para confirmar si realmente es 100% *gridless* o usa cuantización/rejillas/solvers analíticos internos.
2. **No refactorizar `VehicleGraph` ni `BlueprintManager`** hasta validar los hallazgos del reconocimiento.
3. Tratar `FULL Simulación` como un **sub-módulo experimental aislado** (p. ej. `full_sim/` o escena `tests/physical/proto_geareo_*`), compartiendo únicamente el mundo/terreno/agua/carreteras cuando se integre.

---

## 5. Fases de Investigación / Prototipado Propuestas

1. **Fase G0 — Reconocimiento de *Geareo* + Prueba de Viabilidad (Go / No-Go):**
   - Inspeccionar el juego compilado (*metadata*, arquitectura de engranajes, si usa rejillas/cuantización oculta y cómo separa edición vs simulación).
   - Evaluar prototipo mínimo de **horno de piezas móviles** en tiempo de ejecución (2–3 engranajes + eje + pistón) comparando resolución empírica/analítica frente a contactos Jolt.
2. **Fase G1 — Prototipo de Editor *Gridless* y Test en Taller:**
   - Gizmo 3D libre (mover/rotar/escalar), *ghost bodies*, herramienta de soldadura (*super glue*) y **hornos incrementales** para probar mecanismos sin salir del taller.
3. **Fase G2 — Familia de Engranajes y Ejes Paramétricos:**
   - Recto (*spur*), cónico (*bevel*), cremallera y piñón (*rack & pinion*), corona y planetarios, con número de dientes/módulo configurables.
4. **Fase G3 — Integración con Vapor/Neumática y Lógica:**
   - Pistones, válvulas, calderas y sensores conectados al solver empírico de piezas móviles.
5. **Fase G4 — Integración en el Menú Principal (4º Modo de Juego):**
   - Activar `FULL Simulación` en el selector de [`ROADMAP_SEED_VEHICLE_EDITOR_ROUND2.md`](ROADMAP_SEED_VEHICLE_EDITOR_ROUND2.md) compartiendo pistas/terreno si supera las pruebas de estabilidad y rendimiento.

---

## 6. Preguntas Críticas antes de Iniciar la Fase G0

1. **Reconocimiento de *Geareo*:** ¿Cuándo quieres que revisemos el ejecutable/build compilado para documentar su arquitectura real (igual que `TRAILMAKERS_RECON_REPORT.md`)?
2. **Equilibrio del horno de piezas móviles:** ¿Qué nivel de tolerancia entre el **test rápido en taller** y el **horneado completo en mapa** consideramos aceptable?
3. **¿Este modo se desarrollaría dentro de este mismo repo (carpeta `full_sim/` aislada) o en un prototipo/repo aparte primero?**
