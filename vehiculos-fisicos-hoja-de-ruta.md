# Hoja de Ruta — Vehículos de Construcción Física
### De la investigación de Fase 0 a los seis documentos de sistema

> Esta hoja de ruta no agrega diseño nuevo. Toma los siete documentos ya escritos (la investigación y los seis documentos de sistema) y responde en qué orden se construyen, usando el mismo criterio que ya usaron Botánica, Terreno e IA de NPCs: **menor dependencia primero**.

---

## 0. Mapa de la serie hasta ahora

| # | Documento | Aporte central |
|---|---|---|
| 1 | Investigación — Ejes y Módulos Compartidos | Dos linajes (Escalada y Sandbox), seis módulos, principio de rasgos combinables aplicado al género |
| 2 | Diccionario de Piezas | Categorías con eje de configuración, propiedades físicas base, regla de convivencia linaje/resolución con la pieza puente como excepción |
| 3 | Ensamblaje y Física del Vehículo | Conectividad como grafo, propagación de propiedades por regla declarada, validez estructural, ejes de implementación deliberadamente abiertos |
| 4 | Terreno / Escenario | Linaje A como dato aislado sin dependencias externas; Linaje B como tercer consumidor conceptual del ecosistema de Terreno, vía su Interfaz |
| 5 | Capa Multijugador | Modalidad/sincronía/simetría como ejes combinables; problema propio distinto por linaje (construir desde cero vs. repropósito); autoridad de simulación abierta |
| 6 | Editor / Compartir | Exclusivo de Linaje B; tres formas de editor y cuatro formas de exportar/importar planos, todas sobre el mismo grafo serializado |
| 7 | Progresión / Economía | Fuente/recompensa/alcance como ejes combinables; segunda moneda formalizada (no resuelta); hereda la regla de convivencia y la pieza puente |

---

## 1. Por qué el orden no es el orden en que se escribieron los documentos

Igual que en las tres series anteriores, se escribieron en el orden en que aparecieron las preguntas de diseño, no en el orden de construcción. La pregunta correcta sigue siendo la misma: **¿qué necesita que otra cosa exista primero para tener sentido?**

| Pieza | Depende de | ¿Puede probarse de forma aislada? |
|---|---|---|
| Diccionario de Piezas | Investigación (vocabulario de linaje/resolución) | Sí — es esquema, se valida con datos de prueba |
| Ensamblaje y Física del Vehículo | Diccionario de Piezas (categorías y propiedades a conectar/agregar) | Parcialmente — el modelo de grafo se puede validar con piezas ficticias antes de tener el diccionario final |
| Terreno de Linaje A | Ensamblaje y Física (consume la masa/potencia ya agregada) | Sí, en cuanto existe un valor agregado que consumir, aunque sea de prueba |
| Terreno de Linaje B, rama no destructible | Ensamblaje y Física (el vehículo necesita colisionar contra el mundo) | Sí |
| Editor/Compartir (vehículo) | Diccionario + Ensamblaje y Física (el plano es su grafo serializado) | Sí — un plano se puede guardar y cargar sin mundo real todavía |
| Editor de pista | Editor/Compartir + Terreno de Linaje B no destructible (noción de tramo navegable) | Parcialmente |
| Terreno de Linaje B, rama destructible | Terreno de Linaje B no destructible + Fase 4 (Interfaz) del proyecto externo de Terreno | No — necesita que Terreno exponga su interfaz real, no solo el concepto |
| Capa Multijugador | Ensamblaje y Física + Terreno + Diccionario (todo lo que se va a sincronizar) | No — sincroniza datos que antes deben ser estables sin red |
| Progresión/Economía | Diccionario (campo de costo por pieza) + Editor/Compartir (el desbloqueable puede ser un plano) + Multijugador (la pregunta de equidad solo es real con competitivo en red) | No — es la fase más integradora de toda la serie |

---

## 2. Fases de implementación

1. **Fase 0 — Investigación (ya cerrada)**: fija el vocabulario de linaje (A/B) y resolución (abstracta/simulada) para que ningún documento posterior tenga que redefinirlo a mitad de camino.

2. **Fase 1 — Diccionario de Piezas**: se implementa primero porque solo depende del vocabulario de la Fase 0. Entrega el esquema de categoría + configuración, las propiedades físicas base y la regla de convivencia con su excepción de pieza puente.

3. **Fase 2 — Ensamblaje y Física del Vehículo**: con el esquema de la Fase 1 ya disponible, entrega el modelo de grafo de conectividad, las reglas de agregación de propiedades y la condición mínima de validez estructural — sin comprometerse todavía a una implementación concreta (grid, snap libre, sockets; rígido o articulado).

4. **Fase 3 — Terreno de Linaje A y Terreno de Linaje B (rama no destructible), en paralelo**: ambas ramas dependen únicamente de la Fase 2 y no dependen entre sí, por lo que pueden avanzar con equipos distintos si los hay. Al cerrar esta fase, un vehículo de cualquiera de los dos linajes ya se mueve sobre un escenario real.

5. **Fase 4 — Editor/Compartir (vehículo)**: con el grafo de la Fase 2 disponible, entrega las tres formas de editor y las cuatro formas de exportar/importar planos exploradas en el documento 6. Puede probarse sin terreno real, guardando y cargando grafos en un espacio vacío.

6. **Fase 5 — Editor de pista**: requiere la Fase 4 (misma lógica de plano) y la Fase 3 (rama no destructible de Linaje B) ya cerradas — es la profundización de Linaje B sobre lo ya construido, no un sistema aparte.

7. **Fase 6 — Terreno de Linaje B, rama destructible**: requiere la Fase 3 cerrada y, fuera de esta serie, que el ecosistema de Terreno tenga cerrada su propia Fase 4 (Interfaz con Otros Ecosistemas y Agentes). Es la única fase de toda esta serie bloqueada por un proyecto externo completo, no solo por documentos internos — ver sección 3.

8. **Fase 7 — Capa Multijugador**: requiere las Fases 2 a 6 estables, porque sincroniza en red datos (ensamblaje, terreno, catálogo) que antes deben funcionar sin red. Activarla antes hace imposible distinguir un bug de física de un bug de sincronización.

9. **Fase 8 — Progresión/Economía**: requiere el Diccionario (Fase 1), el Editor (Fases 4-5, porque el desbloqueable puede ser un plano) y el Multijugador (Fase 7, porque la pregunta de equidad de la segunda moneda solo es real una vez que existe competitivo en red). Es la última fase de contenido porque es la que más módulos anteriores consume a la vez.

10. **Fase 9 — Cierre de retroalimentaciones**: activar las conexiones cruzadas (pieza puente atravesando linajes, progreso compartido entre editor y multijugador, terreno destructible ya sincronizado en red) solo una vez que cada módulo es estable por separado — la misma razón que en Botánica, Terreno e IA de NPCs: activarlas antes hace imposible depurar qué sistema está fallando cuando algo se ve mal.

---

## 3. Punto de conexión externo: el ecosistema de Terreno

De las diez fases, **solo la Fase 6** depende de algo fuera de esta serie. El resto de la serie —incluyendo Ensamblaje, Editor, Multijugador y Progresión— puede cerrarse por completo sin que el proyecto de Terreno exista todavía, usando datos ficticios donde el documento 4 lo anticipó. Esto significa que si en algún momento se decide no perseguir una rama de tipo Scrap Mechaic-like con destrucción real de mundo, la serie completa igual llega a un cierre funcional: la dependencia con Terreno es opcional para el conjunto, aunque sea obligatoria para esa rama específica.

---

## 4. Qué queda deliberadamente fuera de esta hoja de ruta

Igual que Botánica dejó fuera clima y fauna depredadora, Terreno dejó fuera la calibración numérica, e IA de NPCs dejó fuera los LLMs para NPCs, esta serie deja fuera, a propósito:

- **La calibración numérica** de cualquier propiedad, curva o balance (masa, potencia, progresión, economía) — trabajo de playtesting, no bloquea ninguna de las diez fases.
- **El contrato de datos exacto** entre esta serie y la Interfaz de Terreno — se define cuando se decida construir la Fase 6 en firme, no antes.
- **El contenido concreto** en cualquier categoría (catálogo real de piezas, pistas, misiones) — es contenido de juego, se llena de forma incremental sin reabrir ninguna fase.
- **La elección de tecnología** (motor de física, protocolo de red, formato de archivo de plano) — implementación técnica, no arquitectura de diseño.
- **Un tercer linaje o género adicional** — fuera de alcance por decisión explícita tomada al arrancar esta serie; candidato natural si se decide extender más adelante, siguiendo el mismo espíritu con el que Terreno dejó anotada su propia conexión futura con Botánica antes de construirla.

---

*Con esta hoja de ruta, Vehículos de Construcción Física queda en el mismo punto en el que llegaron Botánica, Terreno e IA de NPCs: siete documentos que dejaron de ser una colección suelta y pasaron a tener un orden de construcción explícito, con su único punto de enchufe externo ya identificado y marcado como opcional para el resto del conjunto.*
