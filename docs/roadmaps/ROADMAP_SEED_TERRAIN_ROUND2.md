# 🌱 Borrador Semilla: Editor de Terreno — Segunda Ronda (Materiales Granulares y Mundo Vivo)

> **Estado:** Borrador semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Rama sugerida:** `feature/terrain-editor-round2` *(crear cuando los agentes activos terminen sus cambios en curso)*.  
> **Base:** Continúa los pendientes de [`BRANCH_REPORT_terrain-build-expansion.md`](../reports/BRANCH_REPORT_terrain-build-expansion.md) y [`ROADMAP_SEED_TERRAIN_MODE.md`](ROADMAP_SEED_TERRAIN_MODE.md).  
> **Referencias de diseño:**
> - ***One Million Coins*** — pilas masivas de unidades discretas con cascada, masa, excavación y recolección física.
> - ***Dirt Town*** — terreno deformable y persistente con materiales diferenciados (arena, arcilla, tierra, grava, humedad/compactación) aplicable a **cualquier tipo de terreno**.
> - ***Farming Simulator*** *(proyecto aparte del usuario)* — estados de parcela/suelo impulsados por el pintado del terreno (arado, sembrado, regado, fertilizado, cosechado).

---

## 1. Punto de Partida (Lo Ya Construido en Ronda 1 + Agua)

- **Escultura Voxel SDF (`zylann.voxel` / `VoxelTerrainManager`):** Añadir, cavar, suavizar, aplanar, redimensión `[R]`, cola táctil FIFO y `TerrainUndoRedo`.
- **Pintura de Superficies (`BiomeSplatMap` `512×512`):** Barro, hierba, tierra y grava conectados a `SurfaceMaterialDetector` (`TIRE_SURFACE_MULT`).
- **Road Tool 2.0 (`RoadV3Builder` + `RoadNodeEditor`):** Catmull-Rom, PCHIP, peralte, puentes (Viga/Celosía/Arco/Colgante), rampas/serpentinas y túneles Voxel.
- **Estructuras y Carreras:** `StructureBuilderTool`, `Spawn` único, `RaceGateBuilder` + `RaceTimerHud` (`user://race_records.json`).
- **Streaming:** `VoxelBakedChunkLoader` (3 anillos, LOD $2\times$ lejano).
- **Sistema de Agua (`F1–F4`):** `WaterVolume` con áreas/paredes, cuencas horneadas (`WaterBasinBaker`), arrastre/corriente (`WaterForces`), oleaje (`WaterWaves` + shader con espuma y líneas de flujo), splash y estelas.

---

## 2. Bloques Ya Planificados para Ronda 2 (Heredados de Ronda 1)

### 🔹 Bloque A — Props Físicos, Checkpoints y Refinería Fija
- **Obstáculos físicos:** rocas, troncos y barreras destructibles o estáticas colocables desde el editor.
- **Checkpoints intermedios cronometrados:** banderas/arcos de paso que se integran con `RaceTimerHud` (tiempos parciales / *splits*).
- **Estación de descarga / refinería minera fija:** punto del mapa compatible con los puertos `ITEM_DUCT` de los vehículos y las máquinas de factoría (`360..365`).

### 🔹 Bloque B — Casos Límite de `Road Tool 2.0`
- Ajuste fino de **puentes en zonas muy bajas** (altura mínima libre y estribos).
- Estabilización de **serpentinas/rampas en laderas extremas**.
- Evitar la transición involuntaria **túnel → puente** cuando la excavación Voxel perfora techos delgados.

### 🔹 Bloque C — Mantenimiento de Tests de Terreno
- Actualizar aserciones legacy en `test_mode_switching_and_terrain_editor.gd` y `test_terrain_tools_and_road_network.gd` cuando cambie el HUD.
- Mantener guard/verificación headless limpia para `test_voxel_brushes.gd` (renderizador `dummy`).

---

## 3. Nuevos Tipos de Terreno / Materiales (Propuesta Principal)

### 🔹 Bloque D — Pilas Discretas con Cascada (Referencia: *One Million Coins*)
**Concepto:** Superficies/zonas rellenas con **miles de unidades discretas** (monedas, pepitas, mineral triturado, grava suelta o bolas) que el jugador puede empujar, excavar, aspirar, volcar o transportar — dando feedback inmediato de **masa, cascada y volumen restante**.

**Enfoque técnico sugerido para Godot 4 (sin colapsar a 60 Hz):**
1. **Representación híbrida (LOD físico):**
   - *Visual masivo:* `MultiMeshInstance3D` por zona/pila (miles de instancias en 1 *draw call*).
   - *Física activa local:* un pool acotado de cuerpos físicos ligeros (p. ej. `64–256` unidades activas solo alrededor de la pala/rueda/aspirador del vehículo); las unidades quietas se "duermen" o vuelven a la malla/heightmap consolidado.
2. **Propiedades por tipo de unidad (`CoinPileMaterial` / `Resource`):**
   - Radio/forma visual, color metálico/rugosidad, densidad/masa, fricción, valor económico o tipo de recurso (oro/moneda, mena de hierro, carbón, grava).
3. **Interacción con vehículos y herramientas:**
   - **Empuje / surco:** ruedas, orugas o palas frontales desplazan las unidades cercanas.
   - **Recolección / aspiración:** compatibilidad con tolvas (`365`), extractores (`360`) o una nueva boca de succión/cazo para depositar en la **refinería fija** del Bloque A.
   - **Pérdida y cascada:** al quitar soporte debajo de un montón, las piezas superiores resbalan por pendiente en cascada (recalculando la altura local del montón).
4. **Editor de terreno:** pincel/herramienta para **generar un montón o llenar un recinto/bóveda** con `N` unidades o altura objetivo, con persistencia compacta en `.rsdmap`.

---

### 🔹 Bloque E — Terreno Granular Universal (Referencia: *Dirt Town*)
**Concepto:** Un sistema de **material deformable, persistente y con ángulo de reposo** que **NO se limite solo a la arena**, sino que pueda pintarse y aplicarse sobre **cualquier tipo de terreno** (arena, tierra suelta, arcilla, grava, barro, nieve, escombro o roca fragmentada).

**Principios clave:**
1. **Catálogo unificado de materiales granulares (`GranularMaterialProfile`):**

| Material | Ángulo de reposo (estabilidad) | Cohesión | Fricción base (`μ`) | Efecto de humedad / compactación |
| :--- | :---: | :---: | :---: | :--- |
| **Arena** | Bajo (~30°–34°) | Muy baja | Baja–media | Se desmorona fácil; al mojarse mejora algo la cohesión pero hunde más. |
| **Tierra suelta** | Medio (~38°–42°) | Media | Media | Equilibrada; se compacta en caminos con el paso repetido. |
| **Arcilla** | Alto (~45°–55°) | Alta | Media (muy baja húmeda) | Mantiene paredes verticales al cavar; resbaladiza como hielo cuando está húmeda. |
| **Grava** | Medio (~35°–40°) | Baja | Media–alta | Ideal para **endurecer caminos de barro/arena** (compactación). |
| **Barro** | Muy bajo (<25°) | Media (viscosa) | Muy baja | Surcos profundos y alta resistencia a la rodadura. |
| **Nieve / Escombro** *(futuro)* | Variable | Baja–media | Baja / irregular | Reutiliza el mismo solver sin código especial por bioma. |

2. **Persistencia real ("el suelo recuerda"):**
   - Capa granular por chunk (heightfield / buffer de densidad-material ligero sobre el Voxel o `VoxelTerrain` + mapa de desplazamiento) donde cada excavación, surco de rueda o montón depositado queda guardado en `.rsdmap`.
3. **Avalancha / relajación por ángulo de reposo:**
   - En vez de simular cada grano a 60 Hz, ejecutar un **solver incremental de difusión/deslizamiento** en una cola acotada por frame (solo en las celdas modificadas recientemente, *"dirty cells"*): si la pendiente entre celdas vecinas supera el ángulo de reposo del material, el exceso fluye hacia abajo.
4. **Interacción con Agua y Ruedas:**
   - Consultar `WaterVolume` para marcar **humedad** automática en celdas bajo o cerca del nivel del agua (arena seca → húmeda; tierra → barro).
   - Leer compactación y material desde `SurfaceMaterialDetector` para que ruedas/orugas (`track`, `mud_terrain`, `street`) dejen **surcos más profundos** en materiales sueltos y compacten gradualmente los caminos.
5. **Herramientas de editor y maquinaria:**
   - Pincel para **pintar o depositar capa granular** de cualquier material sobre el relieve existente (convertir una ladera de tierra en arena suelta o reforzar un camino con grava).
   - Base futura para bloques/herramientas de pala frontal (*dozer*), cazo excavador y compactadora.

---

### 🔹 Bloque F — Mecánicas sobre el Pintado del Terreno (Referencia: *Farming Simulator*)
> **Nota importante:** El usuario ya cuenta con un **proyecto aparte que recrea mecánicas tipo *Farming Simulator***. Antes de implementar este bloque, reutilizar/adaptar su lógica, estados y parámetros en lugar de diseñarlos desde cero.

**Concepto:** Darle **uso jugable directo** al pintado del terreno (`BiomeSplatMap` / capas de superficie), transformando las celdas pintadas en **estados funcionales** que reaccionan a los vehículos y herramientas:
- **Capas de estado por celda:** natural → labrado/arado → sembrado → regado/fertilizado (conectado a `WaterVolume` o tanque `375`) → maduro → cosechado (reutilizando la infraestructura de pintura existente).
- **Interacción con vehículos:** aperos/implementos acoplados leen y modifican la máscara bajo el área de trabajo (p. ej. ancho de barra), alterando también la fricción/rodadura en `SurfaceMaterialDetector`.
- **Reutilización general:** la misma máscara de estado sirve para otros usos de pintado (nieve retirada, asfalto desgastado, terreno compactado, zonas limpias/sucias).

---

### 🔹 Bloque G — Escombros Enterrados y Memoria del Subsuelo (Anti-Caída al Vacío)
**Concepto:** Al excavar o modificar el terreno, lo que hay debajo no debe ser "vacío" ni provocar que los objetos se caigan fuera del mundo:
1. **Generación de escombros dentro del terreno:**
   - Distribuir rocas, escombros, bloques sueltos o bolsones de mineral **embebidos en el volumen SDF/subsuelo** por estrato/profundidad (no solo colocados en la superficie).
   - Al excavar el material contenedor, los escombros quedan expuestos y se convierten en entidades recolectables/empujables (enlazando con el **Bloque D** de pilas discretas).
2. **Memoria de lo que está debajo (soporte y persistencia):**
   - Registrar el **estrato base / lecho de soporte y el historial de celdas excavadas** por chunk (qué material había antes, si existe roca madre o soporte sólido debajo y qué objetos descansan encima).
   - **Prevención de caída al vacío:** cuando se modifica o recarga un chunk debajo de un vehículo, prop o escombro:
     - **Congelar / sostener temporalmente** los cuerpos afectados hasta que la nueva colisión del chunk esté horneada y activa.
     - Garantizar un **lecho mínimo / roca madre** (`bedrock`) o respaldo de colisión para que ningún objeto pueda atravesar el mapa si desaparece momentáneamente el suelo debajo.
     - Reubicar o despertar limpiamente los cuerpos apoyados sobre el nuevo `Y` de superficie una vez actualizado el colisionador.

---

## 4. Orden Sugerido de Implementación (Fases)

1. **Fase T2.1 — Contratos de Materiales (`GranularMaterialProfile` y `PileUnitProfile`):** Datos puros en `Resource`, sin romper `BiomeSplatMap` ni `SurfaceMaterialDetector`.
2. **Fase T2.2 — Prototipo Granular Universal (*Dirt Town*):** Capa por chunk con *dirty cells*, relajación por ángulo de reposo (arena vs arcilla vs grava) y test físico de surco/desmoronamiento.
3. **Fase T2.3 — Escombros Embebidos y Memoria del Subsuelo (Bloque G):** Estratos/roca madre, liberación de escombros al excavar y protección anti-caída al vacío durante rehorneado de chunks.
4. **Fase T2.4 — Prototipo Pilas Discretas (*One Million Coins*):** `MultiMeshInstance3D` + pool físico acotado en una zona de prueba, empuje con vehículo y cascada al excavar.
5. **Fase T2.5 — Integración de Pintado Jugable (*Farming Simulator*, Bloque F):** Reutilizar el proyecto aparte del usuario para conectar estados de parcela/superficie con `BiomeSplatMap` y `WaterVolume`.
6. **Fase T2.6 — Ronda 2 Heredada (Props, Checkpoints, Refinería Fija y Casos Límite Road Tool 2.0):** Cerrar los pendientes de la Ronda 1 del editor.

---

## 5. Preguntas Abiertas antes de Cerrar el Contrato

1. **Alcance inicial de las pilas (*One Million Coins*):** ¿Empezamos con **monedas/mineral decorativo + empuje y cascada física**, o lo conectamos desde el día 1 al **sistema de recolección/venta** (`360`/`364`/`365`)?
2. **Alcance del terreno granular (*Dirt Town*):** ¿Aplicamos el solver deformable solo a **zonas/capas pintadas** (más barato en memoria/CPU) o en **todo el mapa Voxel** desde el inicio?
3. **Reutilización del proyecto *Farming Simulator*:** ¿En qué ruta/repo está el proyecto aparte para importar o adaptar sus estados, máquinas y reglas de pintado de terreno?
4. **Maquinaria asociada:** ¿Incluimos en esta misma rama bloques básicos de **pala *dozer* / cazo / aspirador / aperos**, o los dejamos para una rama posterior de vehículos de obra/campo?
5. **Memoria del subsuelo (Bloque G):** ¿Qué profundidad máxima de excavación o cota de **roca madre (`bedrock`)** usamos como límite inferior de seguridad?
6. **Prioridad entre bloques:** ¿Qué probamos primero en prototipo aislado: **Terreno granular (arena/arcilla/grava)**, **Escombros + memoria del subsuelo**, **Pilas de monedas/mineral**, o **Props/Checkpoints/Refinería fija**?
7. **Sincronización con agentes activos:** Confirmar qué rama estará al día en `main` (p. ej. tras `feature/aerial-vehicles-trailmakers`) antes de abrir `feature/terrain-editor-round2`.
