# Informe de Rama: `feature/terrain-build-expansion`

> **Proyecto:** RSD (Godot 4.6 Mono)  
> **Rama base:** `main` (`4b7e822`) → Commit intermedio `d943862` + cambios pendientes en árbol de trabajo  
> **Hoja de ruta asociada:** [`docs/roadmaps/ROADMAP_SEED_TERRAIN_MODE.md`](../roadmaps/ROADMAP_SEED_TERRAIN_MODE.md)

---

## 1. Resumen Ejecutivo

La rama `feature/terrain-build-expansion` expande el editor de terreno y carreteras hacia un flujo completo de diseño de circuitos y rutas todoterreno:

1. **Bloque A (Pinceles Voxel SDF, Biomas y UX):**
   - Pinceles sobre `zylann.voxel` (`Añadir`, `Cavar`, `Suavizar` con slider de suavidad, `Aplanar`), redimensión en vivo con `[R] + mouse` y selector `Mapa: Voxel / Default`.
   - Pintura de bioma/superficie (`[5] 🎨 Bioma / Suelo`, `BiomeSplatMap` `512×512`) para Barro, Hierba, Tierra y Grava conectada a `SurfaceMaterialDetector` (`TIRE_SURFACE_MULT` y compuestos `slick`, `street`, `mud_terrain` en `PartData` + `VehicleSpawner`).
   - Cola de **Retardo Táctil FIFO** (`⏳ Retardo: ON/OFF`), **Historial Unificado** (`TerrainUndoRedo`, `Ctrl+Z` / `Ctrl+Y`), **HUD animado** (`[G]`), Catálogo flotante (`[Tab]`) y ayuda unificada (`[F1]`).

2. **Bloque B (Road Tool 2.0):**
   - Generador V3 (`RoadV3Builder`) con peralte multi-velocidad, Acordeón, panel `⚙️ config` en vivo y preajustes por vía (`Autopista`, `Asfaltada`, `Pista Rally`) con ajuste de cuneta (`shoulder_width`).
   - Caché incremental (`_segment_cache`), puentes por distancia (`Viga`, `Celosía`, `Arco`, `Colgante`) con evitación de vías inferiores, rampas (`Directa`, `Terraplén`, `Serpentina`) y túneles arqueados con excavación Voxel (`RoadStructures`, `RoadTerrainSampler`, `RoadTerrainClassifier`, `RoadTunnelBuilder`).
   - **Modo Editar Nodos 2.0 (`RoadNodeEditor`):** selección múltiple/por caja, `Rejilla 2m`, `Ctrl+C / Ctrl+V` de tramos, elevación `[E]`/`[Q]` sobre nodos seleccionados y marcadores `3×` con `no_depth_test`.

3. **Bloque C (Estructuras y Puntos de Interés — Ronda 1):**
   - Modo Estructuras (`[G]`, `StructureBuilderTool`) con 9 presets incluyendo **`🚩 Spawn`** único y **`[7] 🚦 Partida` / `[8] 🏁 Meta`**.
   - **Líneas de Partida/Meta (`RaceGateBuilder` + `RaceTimerHud`):** generación automática en carreteras (`🏁 Líneas Meta: ON/OFF`), estructuras libres, conexión opcional (`[L]`), cronómetro superior desplegable que sube al cruzar la meta, **Top 3 por tramo** persistido en `user://race_records.json`, telemetría (`Máx km/h`, `Distancia`, `Prom km/h`, `Origen`) y ventana flotante **`📊 Telemetría de Tramo`** al seleccionar un poste desde el Road Tool.

4. **Bloque D (Streaming y Rendimiento):**
   - `VoxelBakedChunkLoader` con streaming en 3 anillos: LOD de malla reducido `2×` en chunks lejanos, liberación de colisionadores `BakedCol` fuera del radio físico y evicción de caché.

---

## 2. Archivos Principales Modificados y Nuevos

- **Modificados (17 archivos respecto a `main` en diff):**
  - `core/part_data.gd`, `driving/surface_material_detector.gd`, `driving/vehicle_spawner.gd`, `scenes/scene_setup.gd`
  - `map_editor/terrain_build_mode.gd`, `map_editor/hud_terrain_build.gd`, `map_editor/road_network_tool.gd`, `map_editor/road_v3_builder.gd`, `map_editor/road_mesh_builder.gd`, `map_editor/structure_builder_tool.gd`, `map_editor/terrain_preview_visuals.gd`, `map_editor/terrain_chunk_mesh_builder.gd`, `map_editor/voxel_baked_chunk_loader.gd`, `map_editor/voxel_terrain_manager.gd`, `map_editor/world_chunk_manager.gd`
  - `docs/roadmaps/ROADMAP_SEED_TERRAIN_MODE.md`, `tests/test_voxel_brushes.gd`
- **Nuevos módulos:**
  - [`driving/race_timer_hud.gd`](../../driving/race_timer_hud.gd)
  - [`map_editor/race_gate_builder.gd`](../../map_editor/race_gate_builder.gd)
  - [`map_editor/biome_splat_map.gd`](../../map_editor/biome_splat_map.gd)
  - [`map_editor/terrain_undo_redo.gd`](../../map_editor/terrain_undo_redo.gd)
  - [`map_editor/road_node_editor.gd`](../../map_editor/road_node_editor.gd)
  - [`map_editor/road_bridge_builder.gd`](../../map_editor/road_bridge_builder.gd), [`road_ramp_generator.gd`](../../map_editor/road_ramp_generator.gd), [`road_tunnel_builder.gd`](../../map_editor/road_tunnel_builder.gd), [`road_cut_builder.gd`](../../map_editor/road_cut_builder.gd), [`road_structures.gd`](../../map_editor/road_structures.gd), [`road_terrain_classifier.gd`](../../map_editor/road_terrain_classifier.gd), [`road_terrain_sampler.gd`](../../map_editor/road_terrain_sampler.gd)

---

## 3. Resultados de la Suite de Tests (`tests/run_all_tests.ps1`)

De los **43** scripts `tests/test_*.gd`:

- **40 suites completaron sin errores ni cuelgues:**
  - Incluyendo todas las suites de físicas, tren motriz, factorías, blueprints, micro-voxeles, `test_inertial_road_generator.gd`, `test_road_mesh_builder.gd`, `test_road_v3_builder.gd`, `test_surface_physics_and_mineral_extraction.gd`, `test_wheel_resize_save_load.gd` y `test_world_chunks_and_embankment.gd`.
- **2 suites legacy de UI de terreno reportaron aserciones desactualizadas tras la expansión del HUD:**
  - `test_mode_switching_and_terrain_editor.gd` (1 aserción: espera 4 herramientas de terreno en lugar de 5 al haberse añadido `[5] Bioma / Suelo`).
  - `test_terrain_tools_and_road_network.gd` (5 aserciones legacy previas a la reubicación de la barra contextual y al flujo `zylann.voxel`).
- **1 suite bloqueada por el renderizador dummy en `--headless`:**
  - `test_voxel_brushes.gd` se detuvo en el paso `[3]` por errores internos de `RID` en `servers/rendering/dummy/storage/mesh_storage.h` al regenerar mallas de `zylann.voxel` sin GPU. La validación sintáctica `--check-only` sobre los scripts editados (`race_gate_builder.gd`, `race_timer_hud.gd`, `road_network_tool.gd`, `structure_builder_tool.gd`, `hud_terrain_build.gd`, `terrain_build_mode.gd`, `test_voxel_brushes.gd`) salió con código **`0`**.

---

## 4. Pendientes para Segunda Ronda

1. **Bloque C (Ronda 2):** obstáculos de rocas/troncos, banderas de *Checkpoint* intermedias y estación de descarga / refinería minera fija.
2. **Bloque B (Casos límite):** ajuste fino de puentes en zonas muy bajas, serpentinas en laderas extremas y transición túnel $\to$ puente en techos delgados.
3. **Mantenimiento de Tests:** actualizar las aserciones legacy en `test_mode_switching_and_terrain_editor.gd` y `test_terrain_tools_and_road_network.gd`, y añadir un guard o ejecución sin malla GPU para `test_voxel_brushes.gd` en `--headless`.
