# 🌱 Hoja de Ruta Semilla: Expansión del Modo Construcción de Terreno
> **Estado:** Semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Rama sugerida:** `feature/terrain-build-expansion` (creada desde `main`)  
> **Objetivo:** Hacer evolucionar el editor de mapas y terreno hacia una herramienta completa, cómoda y expresiva para diseñar circuitos, rutas off-road, zonas mineras y mapas compartibles `.rsdmap`.

---

## 1. Punto de Partida Actual en `main`

La infraestructura base ya está implementada, desacoplada de `BuildMode` y verificada en `main`:

- **Orquestación y UI:** [`scenes/scene_setup.gd`](../../scenes/scene_setup.gd), [`ui/mode_switch_menu.gd`](../../ui/mode_switch_menu.gd) (`[F5]`), [`map_editor/hud_terrain_build.gd`](../../map_editor/hud_terrain_build.gd) (con barra contextual *"👁️ Vista Previa"*).
- **Controlador y Cámara:** [`map_editor/terrain_build_mode.gd`](../../map_editor/terrain_build_mode.gd), [`map_editor/map_editor_camera.gd`](../../map_editor/map_editor_camera.gd).
- **Vistas Previas 3D:** [`map_editor/terrain_preview_visuals.gd`](../../map_editor/terrain_preview_visuals.gd) (anillo de pincel, fantasma mineral, cinta curva vial en vivo).
- **Mundo, Chunks y Terraplén:** [`map_editor/world_chunk_manager.gd`](../../map_editor/world_chunk_manager.gd) ($64\text{m}\times 64\text{m}$, `FastNoiseLite`), [`map_editor/terrain_chunk_mesh_builder.gd`](../../map_editor/terrain_chunk_mesh_builder.gd), [`map_editor/terrain_embankment.gd`](../../map_editor/terrain_embankment.gd) (taludes $\le 35^\circ$), [`map_editor/mineral_vein_builder.gd`](../../map_editor/mineral_vein_builder.gd).
- **Carreteras:** [`map_editor/inertial_road_generator.gd`](../../map_editor/inertial_road_generator.gd) ($R_{min} \ge 25\text{m}$, peralte $\pm 8^\circ$), [`map_editor/road_mesh_builder.gd`](../../map_editor/road_mesh_builder.gd) (anti Z-fighting $\Delta Y \ge 0.04\text{m}$), [`map_editor/road_network_tool.gd`](../../map_editor/road_network_tool.gd) (empalmes T/X).
- **Física en Conducción:** [`driving/surface_material_detector.gd`](../../driving/surface_material_detector.gd) ($\mu$ y rodadura $C_{rr}$ por superficie).

---

## 2. Líneas de Evolución Propuestas (Abiertas a Ajuste en la Rama)

### 🔹 Bloque A — Pinceles Avanzados, Pintura de Superficies y UX de Editor
- **Nuevos modos de Pincel (`SCULPT`) con `zylann.voxel` (`VoxelTerrainManager`):**
  - [x] *Añadir / Cavar / Aplanar (Terraza) / Suavizar (Smooth):* Implementados sobre `VoxelTerrain` + `VoxelMesherTransvoxel`, con redimensión de radio en tiempo real manteniendo `[R]` + mouse estilo Blender.
  - [ ] *Pintura de Bioma / Superficie:* Pincel dedicado para pintar zonas reales de **Barro ($\mu=0.35$)**, **Tierra ($\mu=0.65$)**, **Hierba ($\mu=0.45$)** o **Grava**, conectadas directo con `SurfaceMaterialDetector` y un *splatmap* en el shader de terreno.
- [ ] **Historial Autónomo (`TerrainUndoRedo`):** Deshacer/rehacer (`Ctrl+Z` / `Ctrl+Y`) unificado para trazos de escultura, nodos de carretera y vetas (actualmente disponible para vías y estructuras).
- [ ] **Feedback / Retardo Táctil de Construcción (~1s):** Nota de UX observada durante pruebas Voxel: añadir un breve retardo/carga intencional (~0.5–1.0s con barra/efecto) al aplicar herramientas de terreno pesadas da sensación de "maquinaria pesada / construcción" (implementar como opción configurable en fase posterior).
- [x] **Gestor Visual de Mapas (`MapDialog`):** Diálogo modal Guardar/Cargar/Eliminar `.rsdmap` + `.sqlite` (terreno Voxel, vetas minerales, vías y estructuras) con vista previa de estadísticas.
- [x] **HUD Contextual Flotante y `[F1] Atajos`:** Barra inferior compacta, paneles flotantes por herramienta activa y selector `🧱 Mapa: Voxel` / `🗺️ Mapa: Default` en `[4] Generar Mapa` (sin regenerar automáticamente al seleccionar la herramienta).

### 🔹 Bloque B — "Road Tool 2.0": Edición 3D de Nodos, Elevación y Tipos de Vía
- [x] **Generador Vial V3 (`RoadV3Builder`):** Catmull-Rom centrípeto, perfil vertical PCHIP, peralte multi-velocidad con Acordeón, vallas exteriores, botón `race road: on/off` y panel `⚙️ config` en vivo (`tier_max_bank_deg`, `tier_cap_small_deg`, `cap_radius_lo`, `cap_radius_hi`, `banked_radius_m`, `tier_substeps`).
- [ ] **Manipulación directa de `RoadNode`s existentes:** Seleccionar y arrastrar un nodo ya colocado para reconfigurar la curva en vivo sin rehacer el tramo.
- [ ] **Perfil Vertical (Puentes, Rampas y Desniveles):** Modificar altura $Y$ de nodos individuales (`Shift + Rueda` o gizmo vertical) con interpolación suave de pendiente y pilares/puentes cuando el tramo supera cierta altura sobre el suelo.
- [ ] **Preajustes de Calzada:** Alternar entre *Autopista* ($R_{min}=45\text{m}$, 2+2 o ancha), *Carretera Asfaltada* ($R_{min}=25\text{m}$) y *Pista de Tierra / Rally* ($\mu=0.65$, sin bordillos).

### 🔹 Bloque C — Estructuras, Props y Puntos de Interés
- [x] **Modo Estructuras (`[G]` / `StructureBuilderTool`):** HUD alterna con Bloque, Rampa, Pilar, Puente, Muro, Plataforma y **`🚩 Spawn`** único del vehículo (sincronizado con el Taller `BuildMode` y el modo Conducir).
- [ ] **Props y Puntos de Interés:** Obstáculos de rocas/troncos, banderas de *Checkpoint* / meta (`Area3D` cronometrada) y estación de descarga / refinería minera fija.

### 🔹 Bloque D — Streaming Continuo en Conducción y Rendimiento
- [x] **Cargador por Chunks Horneados (`VoxelBakedChunkLoader`):** Caché incremental de chunks `32×32m` horneados a `MeshInstance3D` + `StaticBody3D` (`ConcavePolygonShape3D`) con marcado sucio por región esculpida y streaming alrededor del vehículo al conducir.
- [ ] **Optimización avanzada:** LOD de malla reducido para chunks lejanos y limpieza de colisionadores fuera de rango.

---

## 3. Preguntas Abiertas para Definir al Iniciar el Nuevo Chat

Antes de bajar a código en esta rama, alinear con el usuario:
1. ¿Qué prioridad prefieres primero: **pinceles + pintura de barro/superficies + Undo/Redo**, o **edición 3D de nodos/alturas/puentes en Road Tool**?
2. ¿Qué tipo de mapas quieres probar primero (circuito de velocidad con peraltes, ruta todoterreno con barro/pendientes y canteras mineras, o *sandbox* mixto)?
3. ¿Quieres añadir **puntos de spawn, metas/checkpoints y props** en esta misma rama o dejarlos para una fase posterior?

---

## 4. Guía Rápida de Arranque para el Nuevo Chat

```powershell
# 1. Crear rama desde main
git checkout main
git pull origin main
git checkout -b feature/terrain-build-expansion

# 2. Verificar suite base antes de tocar nada
powershell -File tests/run_all_tests.ps1
```

**Restricciones arquitectónicas a mantener:**
- Desacoplamiento estricto: el editor de terreno reside en `map_editor/` sin mezclar lógica en `building/build_mode.gd` (scripts enfocados, idealmente $<300$ líneas por responsabilidad).
- Cero Z-fighting en carreteras y props (mantener offset de seguridad $\ge 0.04\text{m}$ y pivotes base en $Y=0$).
- Validación física empírica (`Area3D` / raycasts / vehículo real) y `run_all_tests.ps1` en verde antes de fusionar a `main`.
