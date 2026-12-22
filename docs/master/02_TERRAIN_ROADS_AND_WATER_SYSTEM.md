# Vol. 2 — Terreno Voxel, Carreteras V3, Estructuras y Sistema de Agua

> **Parte de:** [`MASTER_CHRONOLOGICAL_ROADMAP.md`](MASTER_CHRONOLOGICAL_ROADMAP.md)  
> **Fuentes consolidadas:** `ROADMAP_SEED_TERRAIN_MODE.md`, `BRANCH_REPORT_terrain-build-expansion.md`, `ROADMAP_SEED_WATER_SYSTEM.md`, `PROJECT_STATE_MAP.md` §4–5, y entrega `1ea60bc`.

---

## 1. Editor de Terreno y Relieve Voxel (`map_editor/`)

Separado del taller de vehículos (`[F5]` o desde el Menú Principal):
- **Escultura SDF (`zylann.voxel` / `VoxelTerrainManager`):** Pinceles *Añadir*, *Cavar*, *Aplanar/Terraza* y *Suavizar*, redimensión `[R] + mouse` y cola táctil FIFO (`TerrainTactileQueue`).
- **Pintura de biomas (`BiomeSplatMap` `512×512 RGBA8`):** Pinta `mud` ($\mu=0.35$), `grass` ($\mu=0.45$), `dirt` ($\mu=0.65$), `gravel` ($\mu=0.55$), conectados en vivo a `SurfaceMaterialDetector` y la matriz de compuestos de neumático (`slick`, `street`, `mud_terrain`, `track`).
- **Streaming en conducción (`VoxelBakedChunkLoader`):** Caché incremental de chunks `32×32m` en **3 anillos** con LOD $2\times$ lejano sin colisionador y liberación automática fuera de radio.
- **Historial y persistencia:** `TerrainUndoRedo` (`MAX_HISTORY = 50`) y `MapDialog` para mapas `.rsdmap` + `.sqlite`.

---

## 2. Road Tool 2.0 / Generador Vial V3

- **Trazado y geometría (`RoadV3Builder` + `RoadV3MeshBuilder`):** Curvas Catmull-Rom centrípetas, perfil vertical PCHIP, peralte multi-velocidad, vallas exteriores y modo `race road: on/off`.
- **Elevación y obras:** 4 tipos de puente (*Viga*, *Celosía*, *Arco*, *Colgante*), rampas/serpentinas (`Directa`, `Terraplén`, `Serpentina Vial`) y túneles arqueados con excavación Voxel automática.
- **Edición 2.0 (`RoadNodeEditor`):** Arrastrado en vivo con caché incremental, selección por caja, rejilla `2m`, `Ctrl+C/V` y Undo/Redo.
- **Persistencia (`road_network_io.gd`):** Corregida en `946f706` para devolver `Array[Dictionary]` estricto sin `SCRIPT ERROR` silencioso.

---

## 3. Estructuras, Spawn y Cronómetro

- **`StructureBuilderTool` (`[G]`):** Bloque, Rampa, Pilar, Puente, Muro, Plataforma y **`🚩 Spawn`** único sincronizado con el Taller y Conducir.
- **`RaceGateBuilder` + `RaceTimerHud`:** Arcos de partida/meta, cronómetro automático, Top 3 persistido en `user://race_records.json` y ventana de telemetría de tramo.

---

## 4. Sistema de Agua (F1 + Ola 2 Implementada en `1ea60bc`)

### Contrato F1 (`water/water_volume.gd`)
- **Autoridad única:** `WaterVolume` responde `query_at(world_pos)` en **O(1)** sin raycasts por bloque.
- **Contención XZ:** Válido si la proyección horizontal cae dentro del volumen (o máscara de cuenca); `depth = level_y - y` es positivo sumergido y **negativo sobre la superficie**. Consumidores filtran por `is_underwater`.
- **Migración:** `buoyancy_provider.gd` consulta `WaterVolume` primero y conserva el método legado como fallback.

### Ola 2 — Volumen Real, Dos Modos y Bloques Náuticos (`1ea60bc`)
- **Modo 1 — Área (`VolumeMode.AREA`):** Caja con tapa superior + **4 paredes laterales translúcidas** (`[B]` alterna paredes ON/OFF).
- **Modo 2 — Rellenar Hueco Horneado (`VolumeMode.BASIN` / `water/water_basin_baker.gd`):** Estima el borde más bajo en 16 direcciones y ejecuta **BFS 2D una sola vez** al colocar (`[M]` alterna Área / Rellenar hueco). Hornea un único `ArrayMesh` con faldones solo en los bordes y serializa máscara/profundidades en Base64 (`O(1)` en runtime).
- **Flotabilidad y arrastre base:** Todo vehículo en `WaterVolume` recibe empuje de Arquímedes base (`m·g·sub_frac·1.15`) y arrastre hidrodinámico proporcional en `DriveController`.
- **Bloques náuticos nuevos (`400..402`):**
  - `PART_PONTOON_1X1 (400)`: Pontón compacto `1×1×1` amarillo con esquinas grises (`650 N`, `buoyancy_provider.gd`).
  - `PART_WATER_TURBINE (401)`: Turbina de agua amarilla `1×1×1` (`1200 N`, `water_turbine_provider.gd`, solo sumergida).
  - `PART_OUTBOARD_MOTOR (402)`: Motor fuera de borda de 2 bloques de alto (carcasa en `y=0`, columna y hélice en `y=-s`, `1350 N`, giro vectorizado ±35° + par `yaw` + rotación visual `visual_node` con `A/D`).

### Pendientes de Agua (F2–F4) y Terreno (R2)
- **Agua F2:** Arrastre y corriente usando `drag_linear`/`drag_quadratic`/`current_velocity` ya serializados.
- **Agua F3:** Oleaje (`_wave_offset()` / `_surface_normal_at()`).
- **Agua F4:** Splash, espuma, partículas y peligro (`is_dangerous`).
- **Terreno R2:** Rocas/troncos, *checkpoints* intermedios, estación/refinería minera fija y casos límite túnel→puente.

---

## 5. Documentos Fuente de Este Volumen
- [`ROADMAP_SEED_TERRAIN_MODE.md`](../roadmaps/ROADMAP_SEED_TERRAIN_MODE.md)
- [`BRANCH_REPORT_terrain-build-expansion.md`](../reports/BRANCH_REPORT_terrain-build-expansion.md)
- [`ROADMAP_SEED_WATER_SYSTEM.md`](../roadmaps/ROADMAP_SEED_WATER_SYSTEM.md)
- [`PROJECT_STATE_MAP.md`](../reports/PROJECT_STATE_MAP.md)
