# Progresión / Economía
### Documento 7 de la serie — cierre del set de seis módulos

> Este es el último de los seis módulos identificados en el documento 1. No repite lo que el documento 2 ya definió (el campo de costo y condición de desbloqueo por pieza) — define el sistema que alimenta ese campo: de dónde sale el progreso, cómo se gana, y cómo se relaciona con la pregunta de equidad que el documento 5 dejó abierta al hablar de multijugador competitivo.

---

## 0. Qué resuelve este documento y qué ya estaba resuelto antes

| Ya resuelto en | Qué queda | Este documento agrega |
|---|---|---|
| Documento 2, sección 4 | El campo por pieza: costo conceptual, condición de desbloqueo (moneda/misión/nivel/progreso-de-linaje), visibilidad previa | El sistema que produce esos valores: fuentes de progreso, tipos de recompensa, alcance del progreso |
| Documento 5, sección 3 | La pregunta de equidad entre jugadores con distinto progreso en partidas competitivas | La formaliza como parte del eje "recompensa otorgada" (sección 2), sin resolverla — sigue siendo decisión de diseño de producto |

---

## 1. Progresión como ejes combinables, no como una sola barra

Igual que en el resto de la serie, "progresión" no es una sola barra de experiencia — es la combinación de tres ejes independientes:

| Eje | Valores posibles |
|---|---|
| Fuente de progreso | Distancia recorrida / carreras ganadas / misiones cumplidas / tiempo jugado / participación en la comunidad (planos compartidos y usados por otros) |
| Recompensa otorgada | Moneda blanda / moneda dura / desbloqueo directo sin moneda intermedia / plano o pieza única |
| Alcance del progreso | Por vehículo (ligado a un chasis concreto) / por cuenta (disponible en cualquier vehículo) / por linaje (solo aplica dentro de A o de B) |

Ubicando cada juego de la serie sobre estos tres ejes:

| Juego | Fuente | Recompensa | Alcance |
|---|---|---|---|
| Linaje A — referencia | Distancia / resultado de carrera | Moneda blanda | Por cuenta |
| Linaje A — evolución | Añade combate/PvP ganado | Añade una segunda moneda (dura) | Por cuenta, con la fricción de equidad ya anotada en el documento 5 |
| Linaje B — referencia | Misión cumplida / exploración | Moneda blanda, o pieza directa sin moneda intermedia en hitos concretos | Por cuenta |
| Linaje B — evolución | Añade participación en el editor de pistas / uso de planos propios por otros jugadores | Piezas o planos exclusivos por participación, no necesariamente moneda | Por cuenta |

---

## 2. La segunda moneda de la evolución: qué problema resuelve y cuál genera

Cuando la evolución de Linaje A introduce una moneda dura ligada a PvP, conceptualmente cumple una función clara: separa el progreso "de habilidad/juego" del progreso "de gasto", evitando que ambos compitan por el mismo número y se vuelvan difíciles de balancear por separado.

Pero esa misma separación es la raíz de la pregunta de equidad que el documento 5 dejó abierta: un jugador que adquirió moneda dura accede a piezas antes que otro que solo progresa jugando. Este documento no resuelve esa tensión —es una decisión de monetización, fuera de alcance en toda la serie desde el documento 1— pero la deja formalizada dentro del eje "recompensa otorgada": una moneda dura no es solo "otra moneda", es una vía de desbloqueo que compite con las vías basadas en habilidad, y cualquier implementación futura tiene que decidir explícitamente cuánto se le permite competir (piezas exclusivas de moneda dura vs. piezas alcanzables por ambas vías, solo que a distinto ritmo).

---

## 3. Progresión y la regla de convivencia entre linajes (conexión con el documento 2)

Como las piezas ya llevan un campo de linaje de origen (documento 2, sección 3), la progresión hereda la misma regla de convivencia: el progreso ganado en Linaje A no debería, en principio, desbloquear piezas de Linaje B ni viceversa — son economías separadas, igual que las piezas no comparten vehículo entre linajes salvo excepción.

La única vía de cruce es la misma ya identificada: una **pieza puente** (como la rueda motriz eléctrica) puede declararse desbloqueable desde el progreso de cualquiera de los dos linajes, exactamente porque ya está diseñada para convivir en ambos espacios. No se necesita ningún concepto nuevo de progresión para esto — la excepción ya existente en el diccionario de piezas es suficiente.

---

## 4. Progresión y planos (conexión con el documento 6)

El documento 6 ya señaló que la evolución de Linaje B desbloquea "piezas y planos", no solo piezas sueltas. Esto significa que el sistema de progresión no necesita saber qué hay del otro lado de un desbloqueo — solo necesita apuntar a un identificador estable de "elemento desbloqueable", que puede resolver a una pieza (documento 2), a un plano o sub-plano completo (documento 6), o a un elemento puramente cosmético que todavía no se ha definido en esta serie. La progresión es agnóstica al contenido que desbloquea, de la misma forma en que el grafo de ensamblaje (documento 3) es agnóstico a qué categoría de pieza conecta.

---

## 5. Qué se deja explícitamente sin cerrar

| Pregunta abierta | Por qué se deja así |
|---|---|
| ¿Cuánta moneda otorga cada fuente de progreso? | Es curva numérica, trabajo de balance/playtesting, no de arquitectura |
| ¿Existe tasa de conversión entre moneda blanda y dura? | Decisión de monetización, fuera de alcance desde el documento 1 |
| ¿El progreso por participación comunitaria (planos usados por otros) se mide por descargas, por calificación, o por ambas? | Depende de qué tan lejos llegue el repositorio en línea del documento 6, todavía no decidido |
| ¿Un jugador nuevo en modo competitivo entra con progreso nivelado artificialmente? | Es la misma pregunta de equidad del documento 5, sigue sin resolverse a propósito |

---

## 6. Qué queda deliberadamente fuera de este documento

- **Curvas de progresión reales** (cuánta moneda por carrera o misión, ritmo de desbloqueo) — trabajo de balance, no de este esquema.
- **Precio de la moneda dura en dinero real y cualquier decisión de monetización** — diseño de negocio, fuera de alcance en toda la serie.
- **El catálogo concreto de misiones** que alimentan la fuente "misión cumplida" — es contenido, no arquitectura.
- **Un sistema de logros/achievements como capa aparte** — es un candidato razonable a futuro, pero no se desarrolla acá para no mezclar progresión funcional con reconocimiento simbólico.

---

*Con este documento se cierra el set de los seis módulos identificados en el documento 1: Ensamblaje, Física, Terreno, Multijugador, Editor/Compartir y ahora Progresión/Economía. Cada uno quedó definido a nivel conceptual, con sus ejes combinables y sus decisiones de implementación explícitamente abiertas donde correspondía, listo para el mismo tipo de síntesis final que cerró la serie de Botánica.*
