# Plan de Implementación: Sistema de Micro-Voxeles ($3\times3\times3$) en RSD

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transformar la cuadrícula espacial de RSD de cubos atómicos indivisibles ($1\times1\times1$) a una cuadrícula continua de micro-voxeles ($3\times3\times3$, $0.1667\text{ m}$ por unidad) para permitir que los ejes de transmisión atraviesen libremente el núcleo de bloques, motores y engranajes de forma coaxial y preparar la base para piezas a medida (cincel/extensor).

**Architecture:** Se escala la resolución espacial por un factor de 3. Cada pieza define una huella discreta de micro-voxeles (`get_occupied_voxels()`). `VehicleGraph` indexa la ocupación mediante una tabla hash `Vector3i -> PartConfig`. Los bloques estructurales tienen un túnel coaxial desocupado ($1\times1\times3$ voxeles libres) permitiendo que un eje de $1\times1$ micro-voxel ocupe esa línea sin conflicto espacial. `PowertrainSolver` resuelve el acoplamiento concéntrico 1:1 cuando un eje pasa por el centro de un engranaje o motor.

**Tech Stack:** Godot 4.6 Mono (headless console), GDScript estricto tipado, `SceneTree` test runners.

**Spec:** [RSD-microvoxeles-diseno.md](file:///C:/Users/cesar/.gemini/antigravity/brain/5667bfaf-12aa-4edc-9b16-2c53b85d01ae/RSD-microvoxeles-diseno.md)

---

## Global Constraints

- Factor de subdivisión $K = 3$ ($1\text{ macro} = 3\text{ micro-voxeles}$).
- Tamaño de celda macro: $0.5\text{ m}$; tamaño de micro-voxel: $s = 0.5 / 3.0 \approx 0.166667\text{ m}$.
- GDScript estricto con tipado estático completo y cero advertencias como error.
- En Drive Mode, el chasis se ensambla como un único `RigidBody3D` con colisión compuesta unificada.
- Preservar al 100% las relaciones de engranajes y la física multicuerpo ya probadas.

## Review Focus

1. **Paso coaxial de eje a través de un bloque:** Un eje atraviesa los 3 voxeles centrales de un bloque sin que `VehicleGraph` reporte colisión de ocupación.
2. **Paso coaxial de eje a través de un engranaje:** El eje comparte el centro del engranaje y recibe su rotación con ratio 1:1 en `PowertrainSolver`.
3. **Pieza de longitud arbitraria (Eje de 5 voxeles):** Un eje con longitud de 5 micro-voxeles sobresale 1 voxel a cada lado de un bloque de 3 voxeles y conecta mecánicamente a ambos lados.
4. **Detección de colisión real:** Si dos bloques intentan solaparse en sus 24 voxeles sólidos periféricos, la colocación es rechazada.
5. **Migración de planos antiguos (v1):** Cargar un blueprint en formato macro multiplica automáticamente sus coordenadas por 3 y reconstruye el vehículo idénticamente.

---

### Task 1: Definición de Micro-Voxeles y Huellas en `core/part_data.gd` y `core/part_config.gd`

**Files:**
- Modify: `core/part_data.gd`
- Modify: `core/part_config.gd`
- Create: `tests/test_microvoxels_footprint.gd`

**Interfaces:**
- Consumes: `PartEnums.PartType`, `PartDirection`
- Produces:
  - `PartData.SUBDIVISIONS: int = 3`
  - `PartData.MICRO_CELL_SIZE: float = 0.5 / 3.0`
  - `PartConfig.get_occupied_voxels() -> Array[Vector3i]`
  - `PartConfig.length_in_voxels: int`

- [x] **Step 1: Write the failing test**

Crear `tests/test_microvoxels_footprint.gd` verificando:
- Constantes de escala en `PartData` (`SUBDIVISIONS == 3`, `MICRO_CELL_SIZE == 0.5/3.0`).
- Huella del bloque chasis: 24 micro-voxeles ocupados, dejando libres los 3 voxeles centrales en su eje longitudinal.
- Huella del eje estándar (longitud 3): 3 micro-voxeles colineales.
- Huella del eje personalizado (longitud 5): 5 micro-voxeles colineales.
- Huella de engranaje: orificio pasante central desocupado.

- [x] **Step 2: Run test to verify it fails**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_microvoxels_footprint.gd`  
Expected: FAIL con miembros no encontrados.

- [x] **Step 3: Implement `SUBDIVISIONS` y `get_occupied_voxels()`**

En `core/part_data.gd` y `core/part_config.gd`:
- Definir constantes de escala.
- Implementar `get_occupied_voxels() -> Array[Vector3i]` calculando los puntos locales rotados según `direction` y `rotation` sumados a `position` (origen en micro-voxeles).
- Para bloques de chasis, excluir $(-1, 0, 0), (0, 0, 0), (1, 0, 0)$ (túnel coaxial).

- [x] **Step 4: Run test to verify it passes**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_microvoxels_footprint.gd`  
Expected: PASS (100%).

- [x] **Step 5: Commit/Checkpoint**
Verificar estabilidad y ausencia de advertencias.

---

### Task 2: Indexación Espacial Multi-Voxel en `core/vehicle_graph.gd`

**Files:**
- Modify: `core/vehicle_graph.gd`
- Create: `tests/test_microvoxels_graph.gd`

**Interfaces:**
- Consumes: `PartConfig.get_occupied_voxels() -> Array[Vector3i]`
- Produces:
  - `VehicleGraph.can_place_part(cfg: PartConfig) -> bool`
  - `VehicleGraph.add_part(cfg: PartConfig) -> bool`
  - `VehicleGraph.remove_part(cfg: PartConfig) -> bool`
  - `VehicleGraph.get_part_at_voxel(voxel: Vector3i) -> PartConfig`

- [x] **Step 1: Write the failing test**

Crear `tests/test_microvoxels_graph.gd` verificando:
- Colocar un bloque de chasis en $(0, 0, 0)$ ocupa 24 micro-voxeles en el mapa de ocupación.
- Colocar un eje en $(0, 0, 0)$ que pasa a través del túnel central del bloque: `can_place_part` retorna `true` y ambas piezas coexisten pacíficamente.
- Colocar otro bloque solapado en la periferia: `can_place_part` retorna `false`.
- Borrar el bloque libera sus 24 voxeles sin borrar el eje.

- [x] **Step 2: Run test to verify it fails**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_microvoxels_graph.gd`  
Expected: FAIL.

- [x] **Step 3: Implement micro-voxel spatial map in `VehicleGraph`**

- Añadir `_voxel_occupancy: Dictionary[Vector3i, PartConfig] = {}`.
- Actualizar `can_place_part`, `add_part`, `remove_part` para comprobar y registrar los micro-voxeles devueltos por `get_occupied_voxels()`.
- Mantener la lista de piezas registradas `_parts: Array[PartConfig]`.

- [x] **Step 4: Run test to verify it passes**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_microvoxels_graph.gd`  
Expected: PASS (100%).

---

### Task 3: Adaptación Cinemática y Coaxial en `core/powertrain_solver.gd` y `core/gears_analyzer.gd`

**Files:**
- Modify: `core/gears_analyzer.gd`
- Modify: `core/powertrain_solver.gd`
- Create: `tests/test_microvoxels_powertrain.gd`

**Interfaces:**
- Consumes: Micro-voxeles de ejes, engranajes y motores.
- Produces:
  - `GearsAnalyzer.get_mesh_distance`: distancias escaladas por 3 (Gear 8 ↔ Gear 8 = 3 voxeles, etc.).
  - `PowertrainSolver._is_same_shaft`: detecta eje concéntrico que pasa por el núcleo de engranaje o motor.

- [x] **Step 1: Write the failing test**

Crear `tests/test_microvoxels_powertrain.gd` verificando:
- Un motor con un eje que atraviesa su centro o sale de su cara frontal.
- Un engranaje 24T atravesado por un eje a lo largo de X: rotación transmitida 1:1 del engranaje al eje pasante.
- Engranado a distancia $3\times$ (Gear 8 a Gear 24 a distancia 6 micro-voxeles).
- Transmisión de par a ruedas conectadas en bujes de micro-voxeles.

- [x] **Step 2: Run test to verify it fails**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_microvoxels_powertrain.gd`  
Expected: FAIL.

- [x] **Step 3: Implement scaled gear meshing & concentric shaft coupling**

- En `GearsAnalyzer.get_mesh_distance`: multiplicar la distancia esperada en celdas por `PartData.SUBDIVISIONS` (3).
- En `PowertrainSolver`: detectar acoplamiento concéntrico cuando los micro-voxeles del eje coinciden con la línea central del engranaje o motor.
- Adaptar `_is_wheel_connected_to_driving_part` a tolerancias de micro-voxeles.

- [x] **Step 4: Run test to verify it passes**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_microvoxels_powertrain.gd`  
Expected: PASS (100%).

---

### Task 4: Geometría 3D con Orificio Pasante en `core/part_mesh_factory.gd`

**Files:**
- Modify: `core/part_mesh_factory.gd`

**Interfaces:**
- Consumes: `MICRO_CELL_SIZE = 0.166667`, dimensiones de túnel.
- Produces:
  - Malla 3D del bloque de chasis con orificio pasante central (Technic hole).
  - Escala métrica exacta de ejes y engranajes con núcleo hueco.

- [x] **Step 1: Implement chassis block perforated mesh**

- En `PartMeshFactory.create_chassis_block_visual`: construir la geometría del bloque de $0.5\text{ m}$ con túnel hueco central de $0.167\text{ m}$ de diámetro en el eje X/Z para que el jugador vea el eje atravesando físicamente el bloque.
- Adaptar el radio de los ejes para encajar en el micro-voxel ($r \approx 0.07\text{ m}$).

- [x] **Step 2: Verify visual rendering and compilation**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless --check-only`  
Expected: 0 errores de sintaxis y compilación limpia.

---

### Task 5: Actualización de `BuildMode` y `BlueprintManager`

**Files:**
- Modify: `building/build_mode.gd`
- Modify: `core/blueprint_manager.gd`
- Modify: `tests/test_blueprints.gd`

**Interfaces:**
- Consumes: Cuadrícula de micro-voxeles.
- Produces:
  - Snapping en micro-voxeles (`MICRO_CELL_SIZE`).
  - Conversor retrocompatible de planos antiguos v1 $\to$ v2 ($pos \times 3$).
  - Presets actualizados en coordenadas de micro-voxeles.

- [x] **Step 1: Write test for blueprint migration**

En `tests/test_blueprints.gd`, añadir caso de carga de plano v1 en macro-celdas verificando que se escala automáticamente a micro-voxeles manteniendo todas las conexiones mecánicas.

- [x] **Step 2: Implement Blueprint migration and BuildMode snapping**

- En `BlueprintManager`: detectar si el plano usa v1 y multiplicar posiciones por 3.
- Actualizar los 3 presets por defecto (`01_Coche_Basico`, `02_Kart_Reduccion`, `03_Supercar_Overdrive`).
- En `BuildMode`: ajustar la cuadrícula de raycast y colocación al tamaño de micro-voxel.

- [x] **Step 3: Run test to verify it passes**

Run: `& "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe" --headless -s tests/test_blueprints.gd`  
Expected: PASS (100%).

---

### Task 6: Suite Completa de Regresión y Verificación Final

**Files:**
- Modify: `tests/test_vehicle_physics.gd`
- Modify: `tests/test_gears_90deg.gd`
- Modify: `RSD-roadmap.md`

- [x] **Step 1: Update existing integration tests to micro-voxels**

Ajustar coordenadas en `test_vehicle_physics.gd` y `test_gears_90deg.gd` para reflejar la escala $\times 3$.

- [x] **Step 2: Run all test suites**

Ejecutar secuencialmente:
1. `tests/test_microvoxels_footprint.gd`
2. `tests/test_microvoxels_graph.gd`
3. `tests/test_microvoxels_powertrain.gd`
4. `tests/test_blueprints.gd`
5. `tests/test_vehicle_physics.gd`
6. `tests/test_gears_90deg.gd`

Expected: 100% de tests exitosos, 0 fugas de memoria críticas, 0 errores.

- [x] **Step 3: Update documentation and roadmap**

Actualizar `RSD-roadmap.md` marcando completada la transición a micro-voxeles.
