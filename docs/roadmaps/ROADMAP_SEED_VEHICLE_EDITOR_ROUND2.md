# 🌱 Borrador Semilla: Editor de Vehículos — Segunda Ronda (4 Modos de Juego)

> **Estado:** Borrador semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Rama sugerida:** `feature/vehicle-editor-round2` *(crear cuando los agentes activos terminen sus cambios en curso)*.  
> **Documentos complementarios:**
> - Contrato actual Sim vs Arcade: [`SIM_VS_ARCADE_CONTRACT.md`](SIM_VS_ARCADE_CONTRACT.md)
> - Variante extrema realista (documento aparte): [`ROADMAP_SEED_FULL_SIMULATION_GEAREO.md`](ROADMAP_SEED_FULL_SIMULATION_GEAREO.md)
> - Ronda 1 cerrada: [`ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md`](ROADMAP_BLOCKS_CHAINS_HOSES_DETAILED.md)

---

## 1. Idea Principal: De "Selector de Física" a "Modo de Juego"

En la Ronda 1, `physics_mode` (`sim` / `arcade`) solo cambiaba el backend al conducir (`SimDriveBackend` vs `ArcadeDriveBackend`), manteniendo el **mismo editor y las mismas reglas de interacción** para todos.

En la **Segunda Ronda**, el concepto evoluciona a un **Modo de Juego** que gobierna **dos capas a la vez**:
1. **Cómo se usan los bloques en el editor** (qué herramientas, cables, puertos, configuraciones y restricciones están visibles/activas).
2. **Cómo interactúan esos bloques con el entorno** (terreno, agua, aire, fatiga, combustible, transmisión y física).

---

## 2. Espectro de los 4 Modos de Juego

| Modo | Referencia | Filosofía | Editor de Vehículos | Física e Interacción con el Entorno |
| :--- | :--- | :--- | :--- | :--- |
| **`FULL Arcade`** *(nuevo)* | Prototipado instantáneo | *"Quiero hacer algo divertido con 3 bloques sin configurar nada."* | **Ultra-simple:** solo **colocar, rotar y borrar**. Sin cablear, sin mangueras, sin cadenas, sin puertos ni paneles `[C]`. | Cuerpo único súper permisivo: todo funciona automáticamente (ruedas, motores, alas, agua), cero desconexiones, cero fatiga, cero combustible, cero frustración. |
| **`Arcade`** *(existente)* | *Trailmakers* | *"Construir libre con bloques que suman efecto directo."* | Taller completo simplificado (bloques, moldear, accesos opcionales a config). | `ArcadeDriveBackend` (raycast, pool global de potencia, partículas/audio de derrape, agua/aire arcade). |
| **`Simulación`** *(existente)* | *Screw Drivers* | *"Lo que conectas mecánicamente es lo que transmite movimiento."* | Taller completo con cableado, cadenas, mangueras, puertos, `[C]` config, combustible opcional. | `SimDriveBackend` (`HingeJoint3D` / `6DOF` en Jolt, `PowertrainSolver`, `gear_fatigue`, pistones, `DataBridge`). |
| **`FULL Simulación`** *(nuevo, aparte)* | ***Geareo*** | *"Fidelidad mecánica total sin rejillas ni trucos."* | **Sin vóxeles ni rejilla** — colocación, rotación y escalado libre 3D. | **Documento aparte:** [`ROADMAP_SEED_FULL_SIMULATION_GEAREO.md`](ROADMAP_SEED_FULL_SIMULATION_GEAREO.md) (desafía la arquitectura actual del proyecto). |

---

## 3. Especificación Inicial de `FULL Arcade` (Nuevo Modo Extremo Simple)

### Por qué nace
De la frustración de **no poder armar y probar algo con 3 bloques** porque el editor pide ejes, orientación de orificios, cables, cadenas, mangueras o ajustes en `[C]`. Además, en parte recupera la simplicidad de una etapa temprana de RSD (antes de existir ejes y motores complejos, cuando los bloques eran lisos).

### Reglas de Diseño (`FULL Arcade`)
1. **Editor mínimo (`3` acciones):**
   - **Colocar** bloque.
   - **Rotar** (`[R]`).
   - **Borrar** (clic derecho / `[X]`).
   - Se ocultan o deshabilitan temporalmente: `Cablear`, `Cadena/Oruga`, `Manguera`, `Config [C]`, `Chequeos [X]` y advertencias de desconexión.
2. **Catálogo limpio y bloques adaptados:**
   - **Se filtran y ocultan los bloques no compatibles** (ejes, engranajes, cadenas, mangueras, puertos, lógica/sensores, motores modulares `370..374`, `DataBridge` `376`, etc.), dejando únicamente un set compacto y claro.
   - **Bloques lisos:** las piezas estructurales cambian a su versión visual/física **lisa** (sin orificios coaxiales ni acoples mecánicos expuestos).
   - **Ruedas auto-acoplables:** se conectan automáticamente al **chasis principal más cercano** sin requerir eje, mangueta ni suspensión previa.
   - **Motores especiales autocontenidos:** se conservan los propulsores/motores directos (como el **motor jet**, **motor acuático/turbina/fuera de borda**, hélice o motor básico) listos para empujar al instante.
3. **Interacción automática e infalible con el entorno:**
   - **Ruedas:** con que existan ruedas, las delanteras giran y todas traccionan automáticamente.
   - **Motores (tierra/agua/aire):** cualquier motor/hélice/jet/turbina/fuera de borda empuja al pulsar `W/S` sin necesitar ejes ni engranajes ni tanques.
   - **Estabilidad y recuperación:** anti-volteo fuerte, control aéreo amigable y respuesta directa en agua/barro/arena (sin quedarse atascado).
   - **Cero penalizaciones:** sin `gear_fatigue`, sin roturas, sin consumo de combustible, sin agua peligrosa letal.
4. **Compatibilidad de planos:**
   - Todo vehículo creado en `FULL Arcade` es un `.rsd` estándar válido (solo con menos metadatos). El usuario puede abrirlo después en `Arcade` para empezar a personalizarlo.

---

## 4. Separación Arquitectónica Propuesta (`GameModeProfile`)

Para evitar llenar el editor y los controladores de `if mode == ...`:
- Definir un **`GameModeProfile`** (recurso/configuración declarativa) con banderas claras por modo:
  - **Capa Editor:** `allow_wiring`, `allow_chains`, `allow_hoses`, `allow_part_config`, `allow_sculpt_chisel`, `show_validation_warnings`, `grid_mode` (`VOXEL` vs `GRIDLESS`).
  - **Capa Entorno / Física:** `backend_id`, `require_powertrain_chain`, `enable_gear_fatigue`, `enable_fuel_consumption`, `enable_dangerous_water`, `enable_assist_stabilization`.
- Tanto `BuildMode` / `HudBuild` como `VehicleSpawner` / `DriveController` leen el `GameModeProfile` activo en vez de consultar strings sueltos.

---

## 5. Pendientes Heredados de Ronda 1 (Bloques y Mecánicas)

- **Combustibles y agua/vapor (`PART_FLUID_TANK = 375`):** variantes (gasolina, diésel, biocombustible) y consumidores de agua/vapor (en `Simulación` y opcional en `Arcade`; ignorados en `FULL Arcade`).
- **Más variantes de suspensión (`⚙️ Config [C]`):** doble horquilla (*double wishbone*), eje rígido (*solid axle*) y amortiguación progresiva.
- **Renovación visual PBR/ORM restante:** cabinas, asientos y vigas estructurales que aún conservan geometría MVP en `PartMeshFactory`.
- **Conexión Vehículo ↔ Refinería fija:** enlazar `ITEM_DUCT` con la estación fija planificada en [`ROADMAP_SEED_TERRAIN_ROUND2.md`](ROADMAP_SEED_TERRAIN_ROUND2.md).

---

## 6. Fases Sugeridas

1. **Fase VE2.1 — Contrato `GameModeProfile`:** Centralizar banderas de editor y entorno para los modos existentes (`Arcade` y `Simulación`) sin cambiar su comportamiento actual.
2. **Fase VE2.2 — Implementación de `FULL Arcade`:** Preset ultra-simple de editor (solo colocar/rotar/borrar), ocultamiento limpio de sub-barras técnicas y reglas infalibles de conducción/agua/vuelo.
3. **Fase VE2.3 — Selector en Menú Principal:** Ampliar el selector actual (`Simulación / Arcade`) a `FULL Arcade / Arcade / Simulación` (con `FULL Simulación` enlazado como experimento futuro aparte).
4. **Fase VE2.4 — Ronda 2 de Bloques:** Combustibles/vapor, suspensiones adicionales, PBR/ORM y conexión `ITEM_DUCT`.
5. **Fase VE2.5 — Evaluación de `FULL Simulación` (*Geareo*):** Revisar el prototipo aislado definido en [`ROADMAP_SEED_FULL_SIMULATION_GEAREO.md`](ROADMAP_SEED_FULL_SIMULATION_GEAREO.md).

---

## 7. Preguntas Abiertas antes de Cerrar el Contrato

1. **¿En `FULL Arcade` se conserva el catálogo completo o un catálogo reducido?** (p. ej. ocultar bloques de lógica/sensores, mangueras, tanques `375`, `DataBridge` `376` y piezas sueltas de motor modular `370..374`).
2. **¿Cómo manejar el paso de un plano de `Simulación` a `FULL Arcade`?** ¿Ignorar cables/cadenas en runtime sin borrarlos del `.rsd` (recomendado, no destructivo)?
3. **En `FULL Arcade`, ¿permitimos `Extensor`/`Espejo` o estrictamente solo colocar/rotar/borrar?**
4. **¿Qué prioridad damos a `FULL Arcade` frente a los bloques heredados de Ronda 2 (suspensiones, combustibles/vapor, PBR)?**
