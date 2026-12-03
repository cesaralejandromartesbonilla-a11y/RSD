# Capa Multijugador
### Documento 5 de la serie

> Este módulo es el más asimétrico de los seis identificados en el documento 1. En Linaje A la evolución introduce multijugador donde antes no existía nada — es un problema de construcción desde cero. En Linaje B el multijugador ya está presente desde la referencia — el problema de la evolución es de repropósito, no de arquitectura nueva. Este documento separa ambos problemas en vez de tratarlos como una sola pregunta.

---

## 0. Qué resuelve este documento

| Resuelve | No resuelve |
|---|---|
| Qué ejes describen cualquier modo multijugador de esta serie, combinables entre sí | Qué protocolo o tecnología de red se usa |
| Por qué el problema de diseño es distinto en cada linaje | El balance de partidas (jugadores por sala, matchmaking) |
| Qué dato de los módulos ya definidos es el más costoso de sincronizar | El anti-cheat o la validación de servidor |

---

## 1. Multijugador como ejes combinables, no como categoría cerrada

Siguiendo el mismo principio del documento 1 (rasgos combinables, no categorías cerradas), "multijugador" no es una sola cosa — es la combinación de tres ejes independientes:

| Eje | Valores posibles |
|---|---|
| Modalidad | Ausente / Cooperativo / Competitivo / Ambos en modos distintos |
| Sincronía | Tiempo real / Asíncrono (fantasmas, replays, turnos) |
| Simetría de objetivos | Objetivos compartidos (construir o sobrevivir juntos) / Objetivos opuestos (combate, carrera) |

Ubicando cada juego de la serie sobre estos tres ejes:

| Juego | Modalidad | Sincronía | Simetría de objetivos |
|---|---|---|---|
| Linaje A — referencia | Ausente | — | — |
| Linaje A — evolución | Competitivo | Tiempo real | Objetivos opuestos |
| Linaje B — referencia | Cooperativo | Tiempo real | Objetivos compartidos |
| Linaje B — evolución (rama tipo Screw Drivers) | Cooperativo, con competitivo opcional | Tiempo real (competitivo puede ser asíncrono, ej. mejores tiempos en una pista) | Compartidos, o opuestos si se activa el modo carrera |
| Linaje B — evolución (rama tipo Scrap Mechanic) | Cooperativo, más profundo que la referencia | Tiempo real | Compartidos (amenaza común, no entre jugadores) |

---

## 2. Qué dato de los módulos ya definidos es el más costoso de sincronizar

- **Ensamblaje y física del vehículo (doc. 3)**: el grafo de conectividad y las propiedades agregadas de cada vehículo son el dato más pesado — cualquier decisión de autoridad de red (sección 5) gira alrededor de esto, no de otra cosa.
- **Terreno/Escenario (doc. 4)**: solo relevante en Linaje B, rama destructible. Si el terreno cambia de estado (fragmentado, colapsado) por acción de un jugador, ese cambio de estado de Sector debe ser consistente para todos — es el mismo problema que ya tiene cualquier terreno destructible multijugador, esta serie no le agrega uno nuevo, solo lo hereda.
- **Diccionario de piezas (doc. 2)**: el catálogo debe ser idéntico en todos los clientes. Una pieza puente (como la rueda motriz eléctrica) no complica esto — es una entrada más del mismo catálogo compartido, no un caso especial de red.

---

## 3. El problema propio de Linaje A: construir multijugador donde no existía

Pasar de una experiencia de un solo jugador, determinista (una pista, un vehículo, sin nadie más que sincronizar) a competitivo en tiempo real abre preguntas que no existían antes y que quedan anotadas, no resueltas:

- **Equidad del terreno**: ¿todos los jugadores enfrentan exactamente la misma curva de altura en la misma partida, o cada uno una variación procedural distinta? Cambia por completo qué se considera "trampa" o "ventaja".
- **Tolerancia a latencia en un género físico**: la escalada depende de reacción fina sobre física de vehículo — un género donde el retraso de red es más perceptible que en un shooter por turnos de decisión más gruesos.
- **Balance de progresión antes de competir**: un jugador con piezas desbloqueadas (documento 2, sección 4) enfrenta a uno nuevo — si el emparejamiento no lo considera, el eje de progresión de un solo jugador se convierte en una fuente de frustración multijugador que no existía en la referencia.

Estas tres preguntas se dejan explícitamente abiertas, en el mismo espíritu del documento 3: son ejes de decisión de implementación, no contenido que este documento deba cerrar.

---

## 4. El problema propio de Linaje B: repropósito, no reconstrucción

A diferencia de Linaje A, Linaje B no necesita resolver "cómo construir multijugador" — ya lo tiene desde la referencia (construir/explorar juntos). El trabajo de la evolución es una **capa de objetivo** sobre esa misma infraestructura:

- Rama tipo Screw Drivers: el mismo taller compartido de la referencia se reutiliza para comparar creaciones — probar la pista de otro jugador, competir por mejor tiempo — sin rediseñar cómo dos jugadores construyen en el mismo espacio.
- Rama tipo Scrap Mechanic: la cooperación de la referencia se profundiza (sobrevivir a una amenaza compartida) pero sigue siendo el mismo modelo de "varios jugadores construyendo en el mismo mundo", solo con una razón nueva para hacerlo.

Esto confirma otra vez el principio del documento 1: la evolución activa una capa, no reconstruye el núcleo — acá se ve con especial claridad porque el núcleo multijugador de B ni siquiera cambia de arquitectura entre referencia y evolución.

---

## 5. Eje que queda abierto a propósito: autoridad de la simulación

No se resuelve en este documento quién decide qué físicamente ocurre cuando hay más de un vehículo en la misma partida:

| Candidata | Ventaja | Por qué no se cierra acá |
|---|---|---|
| Servidor autoritativo | Más difícil de hacer trampa, consistente para todos | Más costoso de mantener, penaliza más la latencia percibida en Linaje A |
| Cliente autoritativo con reconciliación | Latencia percibida más baja | Más expuesto a manipulación, más complejo de implementar bien |
| Peer-to-peer con host | Simple para partidas pequeñas (coop de Linaje B) | No escala bien a competitivo con más jugadores o a terreno destructible compartido |

La elección probablemente no sea la misma para Linaje A (pocas partidas competitivas, sensibles a latencia) que para Linaje B (partidas cooperativas más largas, con terreno compartido que cambia de estado) — y por eso se deja como eje de implementación, no como decisión de este documento.

---

## 6. Qué queda deliberadamente fuera de este documento

- **Protocolo o tecnología de red concreta** — decisión de implementación técnica, no de arquitectura de diseño.
- **Balance de partidas** (jugadores por sala, sistema de matchmaking, tiempo de espera) — trabajo de diseño de producto, no de este esquema.
- **Anti-cheat y validación de servidor** — depende de la elección de autoridad de la sección 5, no se puede definir antes de esa decisión.
- **Contenido de modos de juego específicos** (tipos de carrera, tipos de misión cooperativa) — es diseño de contenido, no arquitectura de módulo.

---

*Con este documento, la serie separa dos problemas que se ven parecidos pero no lo son: en Linaje A el multijugador es infraestructura nueva con preguntas de equidad todavía abiertas; en Linaje B es una capa de objetivo sobre una infraestructura que ya funciona desde la referencia.*
