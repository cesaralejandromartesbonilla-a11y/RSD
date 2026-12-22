# Vol. 1 — Fundaciones, Arquitectura Modular y Arnés Físico Headless

> **Parte de:** [`MASTER_CHRONOLOGICAL_ROADMAP.md`](MASTER_CHRONOLOGICAL_ROADMAP.md)  
> **Fuentes consolidadas:** `screw.txt`, `screwdriver-mvp-diseno.md`, `2026-11-14-microvoxeles.md`, `manual_arnes_headless.md`, `informe_completo_aprendizaje_rsd_headless.md`.

---

## 1. Visión y Principio de Diseño

El objetivo fundacional de RSD nació de combinar ***Screw Drivers*** (ingeniería mecánica de ejes y engranajes), ***GearBlocks*** (física creíble) y ***Trailmakers*** (construcción libre arcade, hoy la referencia principal de diseño).

### Principios rectores consolidados
1. **Entradas y Reacciones (desacoplamiento por puertos):** Un bloque no sabe "qué es un coche"; expone puertos que reciben valores desde una `Fuente` (teclado, sensores, lógica) mediante un `Cable/Asignación` (`InputSystem.InputBus`).
2. **Precálculo antes de conducir:** El costo pesado (aerodinámica, validación, relación de marchas) ocurre antes del *spawn*, entregando estadísticas resueltas al vehículo en tiempo de ejecución.
3. **Factorías como vehículos:** Las máquinas de manufactura (`360..365`) comparten el mismo sistema de bloques, grafo y validadores que los vehículos móviles (inspirado en *TerraTech*).
4. **Tests como Contrato Inmutable:** Prohibido suavizar aserciones para "poner en verde" un test roto; si falla un plano o sistema, se corrige el sujeto de prueba.

---

## 2. Sistema de Micro-Voxeles ($3\times3\times3$)

Para permitir que ejes, cardanes y engranajes atraviesen bloques estructurales sin colisionar entre sí:
- **Subdivisión:** $K = 3$ micro-voxeles por celda macro ($0.5\text{ m}$ → $s = 0.5/3 \approx 0.1667\text{ m}$).
- **Huellas discretas:** `PartConfig.get_occupied_voxels()` devuelve los voxeles ocupados; los bloques estructurales dejan un túnel coaxial central ($1\times1\times3$) libre.
- **Grafo espacial:** `VehicleGraph` indexa ocupación mediante `Vector3i -> PartConfig`, permitiendo que un eje atraviese el núcleo de un bloque o engranaje con acoplamiento `1:1` en `PowertrainSolver`.
- **Migración v1 → v2:** El formato `.rsd` v2 JSON preserva `length_in_voxels` (crítico para ruedas S/M/L/XL y ejes largos), resolviendo el fallo histórico donde ruedas redimensionadas volvían a Tier S (`0.19 m`) dejando el chasis apoyado en el suelo (`N = 0`).

### Chasis Canónico (*Ladder Frame*)
- Doble larguero longitudinal en $X = \pm 3$ micro-voxeles.
- Travesaños en $X = 0$ uniendo ambos lados.
- Ejes pasantes de 13 micro-voxeles en $X = 0$ con orificios orientados (`direction = 1, rotation = 0`).

---

## 3. Arnés de Validación Física Empírica (Headless 60 Hz)

Para probar vehículos sin servidor gráfico ni depender de capturas manuales:
- **Orquestación (`tests/physical/run_physical_harness.tscn`):** `HarnessRunner` → `HarnessDispatcher` (FSM `IDLE → LOAD → SPAWN → SETTLE → RUNNING → TEARDOWN`).
- **Arena (`physical_harness_arena.tscn`):** Pista de 120m ($\mu = 0.8$), guardarraíles a $\pm 5.25\text{ m}$, meta `GoalArea3D` a 50m y plataforma visual de banco **Dyno** en $(X=14, Z=0)$.
- **Telemetría y arbitraje:** `HarnessCollector` muestrea a 60 Hz (velocidad, *roll*, *pitch*, *slip*, par, estrés de engranajes) y `HarnessValidator` arbitra cruce de meta, vuelco ($>25^\circ$) o agotamiento de tiempo.
- **Lección aprendida (Supercar):** El supuesto "teletransporte" al vacío era el vuelco del Supercar en 0.42s seguido del *spawn* instantáneo (`0 ms`) del vehículo 4 en un `DynoStation` entonces invisible. Se resolvió con plataforma visual, `inter_test_delay_sec = 0.6` y alargando la batalla del Supercar (`Roll: 173.8° → 5.3°`).

---

## 4. Documentos Fuente de Este Volumen
- [`2026-11-14-microvoxeles.md`](../superpowers/plans/2026-11-14-microvoxeles.md)
- [`screw.txt`](../screw.txt)
- [`screwdriver-mvp-diseno.md`](../screwdriver-mvp-diseno.md)
- [`manual_arnes_headless.md`](../manual_arnes_headless.md)
- [`informe_completo_aprendizaje_rsd_headless.md`](../informe_completo_aprendizaje_rsd_headless.md)
