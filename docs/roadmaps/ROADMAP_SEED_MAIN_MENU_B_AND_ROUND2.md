# 🌱 Hoja de Ruta Semilla: Menú Principal Opción B y Ronda 2 (Mundo y Bloques)

> **Estado:** Semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Punto de partida:** `main` @ `0b21e88` (`2026-12-21`).  
> **Rama sugerida:** `feature/menu-b-and-round2-world` (creada desde `main`; puede dividirse en 2 ramas).  
> **Referencias:**
> - [`MASTER_CHRONOLOGICAL_ROADMAP.md`](../master/MASTER_CHRONOLOGICAL_ROADMAP.md)
> - [`02_TERRAIN_ROADS_AND_WATER_SYSTEM.md`](../master/02_TERRAIN_ROADS_AND_WATER_SYSTEM.md)
> - [`03_VEHICLES_BLOCKS_AND_PHYSICS_EVOLUTION.md`](../master/03_VEHICLES_BLOCKS_AND_PHYSICS_EVOLUTION.md)
> - [`BRANCH_REPORT_terrain-build-expansion.md`](../reports/BRANCH_REPORT_terrain-build-expansion.md)
> - [`BRANCH_REPORT_blocks-engines-chains-hoses.md`](../reports/BRANCH_REPORT_blocks-engines-chains-hoses.md)

---

## 1. Objetivo de la Rama

Cerrar el ciclo de **Segunda Ronda** heredado de las ramas de Terreno y Bloques, y desacoplar completamente los modos de juego migrando el Menú Principal a escenas independientes (**Opción B**).

---

## 2. Bloques Propuestos

### 🔹 Bloque A — Menú Principal Opción B (Escenas Independientes)
- Extraer `AppRouter` (Autoload ligero) que conserve vehículo activo, mapa activo y preferencias (`UserPreferences`).
- Separar `scenes/scene_setup.gd` en escenas dedicadas:
  - `scenes/main_menu.tscn` (portada y selección de modo).
  - `scenes/vehicle_workshop.tscn` (Taller de Vehículos).
  - `scenes/terrain_editor.tscn` (Editor de Terreno, Vías y Agua).
  - `scenes/drive_arena.tscn` (Pista / Conducción).
- **Criterio de éxito:** menor acoplamiento, arranque limpio de cada modo sin cargar nodos del otro editor y tests existentes en verde.

### 🔹 Bloque B — Ronda 2 de Terreno y Carreteras
- **Props físicos y puntos de interés:** rocas, troncos, banderas de *Checkpoint* intermedias cronometradas en `RaceTimerHud`.
- **Estación de descarga / refinería minera fija** en el mapa, preparada para conectarse con los ductos `ITEM_DUCT` de los vehículos.
- **Casos límite de `Road Tool 2.0`:** puentes en zonas muy bajas, serpentinas en laderas extremas y transición involuntaria túnel → puente cuando la excavación Voxel perfora techos delgados.

### 🔹 Bloque C — Ronda 2 de Bloques y Mecánicas
- **Combustibles y agua/vapor (`PART_FLUID_TANK = 375`):** variantes (gasolina, diésel, biocombustible) con densidades energéticas distintas y consumidores de agua/vapor (refrigeración o motor de vapor).
- **Nuevas suspensiones (`⚙️ Config [C]`):** doble horquilla (*double wishbone*), eje rígido (*solid axle*) y amortiguación progresiva.
- **Renovación visual PBR/ORM restante:** cabinas/asientos y vigas estructurales que aún usan geometría MVP en `PartMeshFactory`.
- **Conexión Vehículo ↔ Refinería fija:** enlazar mangueras/ductos `ITEM_DUCT` con la estación fija del Bloque B.

### 🔹 Bloque D — Estabilización Simulación (Opcional / Paralelo)
- Revisar los flags experimentales resguardados en `stash@{0}` (`round6-experimental-driving-flags`).
- Recalibrar `use_slip_control` para recuperar potencia máxima en modo Simulación sobre Jolt (subiendo `max_angular_velocity` si aplica).
- Evaluar ampliación de bloques de lógica/sensores más allá de `394..399` si surge un caso de uso concreto.

---

## 3. Preguntas Abiertas antes de Implementar
1. ¿Hacemos **Opción B del Menú Principal** en una rama corta aparte antes de Ronda 2 de Terreno/Bloques?
2. En Ronda 2 de Terreno, ¿qué prefieres primero: **checkpoints intermedios** o **estación/refinería fija (`ITEM_DUCT`)**?
3. ¿Queremos tocar **Simulación (`use_slip_control`)** en esta rama o mantenerla aislada en `fix/traction-and-joint-stability`?

---

## 4. Arranque Rápido

```powershell
git checkout main
git pull origin main
git checkout -b feature/menu-b-and-round2-world
powershell -ExecutionPolicy Bypass -File tests/run_all_tests.ps1
```
