# 🌱 Hoja de Ruta Semilla: Actualización de Bloques, Motores Trabajados, Cadenas y Mangueras
> **Estado:** Semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Rama sugerida:** `feature/blocks-engines-chains-hoses` (o sub-ramas temáticas desde `main`)  
> **Objetivo:** Dar un salto de calidad visual, anatómica y mecánica en las piezas constructibles de vehículos, renovando bloques y motores detallados e incorporando **cadenas** y **mangueras**.

---

## 1. Punto de Partida Actual en `main`

- **Catálogo e IDs (`core/part_enums.gd`):** Ya contempla identificadores compatibles con *Screw Drivers* para motores avanzados (`PART_MOTOR_V_ENGINE = 260`, `PART_MOTOR_DUKE_ENGINE = 304`, `PART_MOTOR_ROTARY_V1 = 201`, `PART_MOTOR_PNEUMATIC_1 = 123`), cadena/orugas (`PART_GEAR_CHAIN = 305`, `PART_TANK_TRACKS = 310`, `PART_TANK_TRACK_WHEEL = 152`) y bloques de factoría (`360..365`), pero muchos carecen todavía de geometría detallada, comportamiento físico propio o conexión visual en `PartMeshFactory` y `PowertrainSolver`.
- **Compuestos de Rodaje y Superficies (`core/part_data.gd` + `driving/surface_material_detector.gd`):** Tras la fusión de `feature/terrain-build-expansion`, `PartData.get_wheel_compound()` ya asigna compuestos (`slick`, `street`, `mud_terrain`) consumidos por `VehicleSpawner` y la matriz `SurfaceMaterialDetector.TIRE_SURFACE_MULT` sobre 6 superficies (`asphalt`, `wet_asphalt`, `dirt`, `gravel`, `grass`, `mud`).
- **Terreno, Rampas y Gálibos (`map_editor/`):** El mundo soporta relieve Voxel SDF, pintura de biomas (`BiomeSplatMap`), rampas/serpentinas (`max_grade` 14%–18%), túneles arqueados y arcos de meta `RaceGateBuilder` (`8.5m × 4.6m`).
- **Fábrica Visual (`core/part_mesh_factory.gd`):** Construye geometrías modulares básicas para bloques, ejes, engranajes, un bloque motor unificado, placas aero y máquinas de factoría.
- **Tren Motriz y Cableado:** `PowertrainSolver` resuelve ejes coaxiales y engranajes coplanares; `InputBus` maneja señales lógicas entre cabina y actuadores.

---

## 2. Líneas de Evolución Propuestas (Abiertas a Ajuste en la Rama)

### 🔹 Bloque A — Motores Trabajados y Comportamiento Mecánico Diferenciado
- **Anatomía y Detalle 3D (Regla de Fidelidad Morfológica):**
  - Diferenciar visualmente las familias de motores en lugar de compartir una carcasa genérica:
    - *Eléctricos:* Carcasa cilíndrica/aletada de aluminio, bobinado de cobre visible en ventanas de ventilación y rotor interno giratorio.
    - *Combustión / V-Engine / Rotativo:* Cárter, cilindros en línea o en V con **pistones/poleas/ventilador animados** cuya frecuencia siga `current_rpm`, colectores de escape y toma de aire.
    - *Neumáticos:* Acumulador, manómetro/pistones y puertos de entrada de presión.
- **Diferenciación Mecánica en `PartData` / `DriveController`:**
  - Curvas de par e inercia propias por familia (eléctrico: par instantáneo desde 0 RPM; combustión: pico a medio/alto régimen con sonido/vibración o escape; V-Engine: alto par con mayor masa), calibradas para ascensos prolongados en **rampas y serpentinas V3** (`max_grade` $0.14$–$0.18$).
  - Puertos explícitos en el bloque (salida de eje motriz + puerto auxiliar de alimentación/manguera).
  - Respetar gálibos viales (`8.5m × 4.6m` de arcos `RaceGateBuilder` y bóvedas de túnel Voxel) al definir envolventes de motores grandes (`V-Engine`, `Duke`, `Fusion`).

### 🔹 Bloque B — Sistema de Cadenas (`PART_GEAR_CHAIN` y/o Orugas)
- **Variante 1 — Transmisión por Cadena entre Ejes Distantes:**
  - Permitir unir un piñón (`PART_GEAR_CHAIN = 305`) con otro piñón coplanar separado en el chasis sin necesidad de llenar el espacio intermedio con engranajes.
  - Cálculo en `PowertrainSolver`: detección de pares enlazados, relación de transmisión por número de dientes, **malla procedural de eslabones cerrados** recorriendo ambas poleas/piñones con animación sincronizada a la velocidad angular y límite de tensión bajo carga en rampa.
- **Variante 2 — Orugas Todoterreno (`PART_TANK_TRACKS` / `PART_TANK_TRACK_WHEEL`):**
  - Tren de rodaje multi-rueda envuelto por una cadena continua con dirección diferencial (*skid steering*).
  - **Integración obligatoria con `TIRE_SURFACE_MULT`:** Registrar compuesto dedicado (ej. `"track"`) en `PartData.get_wheel_compound()` y `SurfaceMaterialDetector.TIRE_SURFACE_MULT` (alta tracción en `mud`/`dirt`/`grass` y penalización/tope realista en `asphalt`), cubriendo también `PART_WHEEL_TRACTOR = 193`.

### 🔹 Bloque C — Sistema de Mangueras y Conductos Flexibles ("Hoses")
- **Trazado y Geometría:**
  - Conexión flexible entre dos puertos de bloques mediante curva suave (`Curve3D` con caída natural por gravedad / catenaria) y malla tubular extruida con acoples metálicos en los extremos (cero primitivas planas o rectas rígidas).
  - Herramienta de colocación/borrado en `BuildMode` (submodo dedicado o integración limpia en `WIRING` sin inflar `build_mode.gd`) y persistencia completa en `BlueprintManager` (`.rsd`).
- **Funcionalidad Física / Lógica (a decidir según diseño):**
  - *Mangueras de Fluidos/Potencia:* Suministro de combustible desde tanque a motores de combustión, aire comprimido hacia motores neumáticos o presión hidráulica hacia pistones/actuadores.
  - *Ductos Logísticos Flexibles (Etapa 6):* Transporte de menas/materiales entre máquinas no alineadas en línea recta (alternativa curva a las cintas transportadoras), con puerto compatible para futura conexión vehículo $\leftrightarrow$ **estación/refinería fija del mapa** (pendiente en Ronda 2 de Terreno).

### 🔹 Bloque D — Renovación de Bloques Estructurales, Mecánicos y Catálogo
- **Piezas Mecánicas Articuladas:**
  - *Suspensiones:* Muelle helicoidal real que se comprime en tiempo real + vástago amortiguador telescópico.
  - *Frenos y Pistones:* Pinzas/discos visibles y actuadores telescópicos reales.
- **Estructura, Cabinas y Carrocería:**
  - Vigas con rebajes, chaflanes, remaches/orificios Technic consistentes y asientos/cabinas con tablero/volante trabajado.
- **Pipeline 3D:** Evaluar qué piezas convienen como geometría procedural paramétrica en GDScript y cuáles conviene modelar/normalizar en Blender usando `tools/pipeline_3d_repair_export.py` (pivote $Y=0$, `Ctrl+A`, PBR/ORM).

---

## 3. Preguntas Abiertas para Definir al Iniciar el Nuevo Chat

Antes de implementar en esta rama, alinear con el usuario:
1. **Enfoque de Cadenas:** ¿Priorizamos primero **cadenas de transmisión mecánica** entre ejes/piñones distantes, **orugas tipo tanque** para vehículos todoterreno, o ambas?
2. **Rol de las Mangueras:** ¿Las mangueras llevarán **combustible/aire/hidráulica** (para alimentar motores trabajados y pistones), **transporte de ítems** en las factorías móviles, o ambos tipos de puerto con código de color?
3. **Pipeline Visual (Arte vs Procedural):** ¿Quieres construir los nuevos bloques/motores con **mallas GLB exportadas desde Blender** (`tools/pipeline_3d_repair_export.py`) o ampliar **mallas procedurales paramétricas** en GDScript para conservar escalado automático por micro-voxeles?
4. **Orden sugerido de sub-ramas (opcional):**
   - `feature/blocks-and-engines` (motores + bloques trabajados + suspensiones)
   - `feature/chains-drivetrain` (cadenas mecánicas / orugas)
   - `feature/hoses-system` (mangueras flexibles y persistencia `.rsd`)

---

## 4. Guía Rápida de Arranque para el Nuevo Chat

```powershell
# 1. Crear rama desde main (cuando main tenga ya los cambios que quieras incluir)
git checkout main
git pull origin main
git checkout -b feature/blocks-engines-chains-hoses

# 2. Verificar suite base antes de tocar nada
powershell -File tests/run_all_tests.ps1
```

**Restricciones arquitectónicas a mantener:**
- Respetar el umbral de $\le 300$ líneas por script mezclando responsabilidades: separar visual (`PartMeshFactory` o sub-fábricas), datos (`PartData`), grafo (`VehicleGraph` / `PowertrainSolver`) y herramientas de taller.
- Retrocompatibilidad con planos `.rsd` existentes en `BlueprintManager`.
- Validación física empírica obligatoria (`tests/physical` / `tests/test_*.gd`) comprobando par entregado, fricción real y funcionamiento antes de fusionar a `main`.
