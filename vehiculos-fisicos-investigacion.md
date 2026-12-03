# Investigación — Ejes y Módulos Compartidos
### Vehículos de Construcción Física: Escalada y Sandbox
### Documento 1 de la serie — Fase 0

> Este documento no diseña contenido todavía. Antes de escribir un solo sistema, responde la misma pregunta que la Fase 0 de Terreno respondió antes de Botánica: **qué vocabulario y qué ejes son comunes a todo el género**, para que ningún documento posterior tenga que redefinir qué es una "pieza", una "física de vehículo" o una "evolución" a mitad de camino.

---

## 0. Mapa de los dos linajes

| Linaje | Juego de referencia | Evolución | Qué agrega la evolución sobre el núcleo |
|---|---|---|
| A — Escalada | Hill Climb Racing (arquetipo del género) / RoverCraft: Race Your Space Car | Battle Climb Racing | Combate PvP, armas/armadura como piezas, multijugador en tiempo real, tienda con moneda dura |
| B — Sandbox | Trailmakers | Screw Drivers | Drivetrain simulado como piezas reales (ejes, engranajes, suspensión), editor de pistas propio, sistema de blueprints/sub-ensamblajes |
| B — Sandbox | Trailmakers | Scrap Mechanic | Lógica/electrónica programable, supervivencia y recolección, mundo voxel destructible |

**Nota de diseño explícita**: Screw Drivers y Scrap Mechanic no son dos pasos de una misma línea evolutiva — son dos ramas distintas que parten del mismo juego de referencia. La palabra "evolución" en esta serie significa *capa añadida sobre el mismo núcleo*, no *sucesor único*. Esto ya se ve en el propio posicionamiento de Screw Drivers, que se describe como el punto intermedio entre la simpleza de Trailmakers y la complejidad de GearBlocks — es decir, la evolución es un grado de profundidad sobre un eje, no una dirección obligatoria.

---

## 1. El principio de Botánica, aplicado a este género: módulo compartido, no juego nuevo

La síntesis de Botánica lo dijo para plantas y fauna: cada especie no es una categoría cerrada, es una combinación de ejes reutilizables. Lo mismo aplica acá. RoverCraft y Battle Climb Racing no son dos juegos con un parecido de familia — son **el mismo vehículo, el mismo terreno de subida y la misma física**, y la evolución simplemente activa un módulo de combate y uno de red que en el juego de referencia no existen. Trailmakers y Screw Drivers no son dos motores de física distintos — son el mismo ensamblaje por bloques con física real, y la evolución simplemente sube la resolución del módulo de tren motriz de "estadística abstracta" a "pieza mecánica simulada".

**Por qué importa a nivel de serie completa**: si el resto de esta serie define los módulos correctamente, un mismo módulo de "Ensamblaje de piezas" o "Física de vehículo" debería poder alimentar tanto al juego de referencia como a su evolución con solo activar o desactivar sub-campos — exactamente como en Botánica un mismo campo de "reservas de energía" aplica a un árbol y a un pez, solo que con distinto valor.

---

## 2. Los seis módulos presentes en todos los juegos de la serie, sin excepción

| # | Módulo | Linaje A | Linaje B | Qué varía entre referencia y evolución |
|---|---|---|---|---|
| 1 | Ensamblaje de piezas | Piezas mayormente cosméticas/estadística (motor, rueda, blindaje como multiplicador) | Piezas mecánicas explícitas (bloques, conectores, ejes) | La evolución sube la pieza de "número" a "mecanismo simulado" |
| 2 | Física del vehículo | Centro de masa, tracción, suspensión simplificada | Centro de masa, tracción, suspensión, torque real por drivetrain | La evolución expande grados de libertad físicos, no los cambia de naturaleza |
| 3 | Terreno/Escenario | Perfil de altura 1D (carril de subida) | Mundo 3D abierto con obstáculos colocables | Es el eje de mayor divergencia entre linajes (ver sección 3) |
| 4 | Progresión/Economía | Moneda por distancia/carrera, desbloqueo de piezas | Moneda por misión/carrera, desbloqueo de piezas y planos | La evolución añade una segunda moneda o recurso (ej. moneda dura de PvP) |
| 5 | Capa multijugador | Ausente en referencia, PvP en tiempo real en evolución | Cooperativo/creativo ya en referencia, se mantiene en evolución | En A la evolución *introduce* multijugador; en B ya existía y solo cambia su propósito (crear juntos → competir o sobrevivir juntos) |
| 6 | Editor/Compartir | Ausente en ambos (RoverCraft/Battle Climb no tienen editor de pista) | Presente desde la referencia (Workshop de Trailmakers), la evolución lo profundiza (editor de pistas propio en Screw Drivers) | Divide claramente los dos linajes: A no lo necesita para funcionar, B lo tiene como pilar |

---

## 3. Dónde los linajes divergen estructuralmente (y por qué no conviene forzarlos a un esqueleto único)

- **Dimensión de juego**: A es 2D/2.5D con cámara lateral fija — el vehículo avanza sobre una curva de terreno, no hay profundidad real de exploración. B es 3D libre, con el vehículo moviéndose en un espacio abierto.
- **Naturaleza del terreno**: A genera (o secuencia) un **perfil de altura**, una sola curva a recorrer de principio a fin. B genera un **volumen navegable** con rampas, obstáculos y rutas alternativas colocadas en las tres dimensiones.
- **Objetivo central**: A se resuelve en "llegar lo más lejos/rápido posible sin volcar" — el objetivo está en el propio movimiento. B se resuelve en "construir algo que cumpla un propósito" — carreras, exploración o combate son *modos* sobre una capacidad de construcción más general.
- **Resolución de la pieza**: en A, una pieza es casi siempre un multiplicador de estadística (este motor da +N de potencia). En B, una pieza es un objeto con comportamiento propio que otras piezas pueden consultar o accionar (un engranaje que transmite torque a otro bloque).

Estas cuatro diferencias son la razón por la que esta serie **no debe intentar un solo "Vehículo" universal para los dos linajes** desde el día uno — sería repetir el error que Botánica evitó al no forzar una sola clase para árbol y para alga. Lo correcto es lo que sigue en la sección 4.

---

## 4. Dónde sí conviene compartir módulo entre linajes: el hallazgo real de este documento

A pesar de la sección 3, los módulos 1 y 2 (Ensamblaje y Física) comparten el mismo vocabulario de fondo en ambos linajes: masa, punto de conexión, tracción, potencia transmitida. La diferencia no es de concepto, es de **grado de libertad expuesto**.

| Campo compartido | Linaje A (valor restringido) | Linaje B (valor completo) |
|---|---|---|
| Grados de libertad de ensamblaje | Fijo por plantilla de vehículo (chasis + ruedas + un motor) | Libre, cualquier combinación de bloques en cualquier posición |
| Puntos de conexión por pieza | Implícitos, no editables por el jugador | Explícitos, el jugador decide orientación y cara de unión |
| Resolución del drivetrain | Un solo número de potencia por motor | Cadena simulada: motor → eje → engranaje → rueda |
| Terreno como input de la física | Solo pendiente y fricción del punto actual del carril | Geometría completa del entorno, colisión por bloque |

**Implicación práctica para el próximo documento**: el "Diccionario de Piezas" que sigue a este puede usar un único esquema de datos con un campo de **linaje de compatibilidad** (A / B / ambos) y un campo de **resolución** (abstracta / simulada), en vez de dos diccionarios separados desde el inicio. Esto es exactamente el mismo movimiento que hizo Terreno al compartir vocabulario con Botánica antes de que existieran cuerpos de agua reales.

---

## 5. Eje de evolución: qué activa cada evolución sobre el núcleo compartido

- **Linaje A** — referencia (RoverCraft) = Ensamblaje restringido + Física de carril + Progresión simple. La evolución (Battle Climb Racing) activa: módulo de combate (arma como pieza con efecto), módulo de red en tiempo real, y una segunda economía para la tienda.
- **Linaje B, rama Screw Drivers** — referencia (Trailmakers) = Ensamblaje libre + Física sandbox + Editor ajeno (Workshop). La evolución sube la resolución del drivetrain (módulo 1 y 2 pasan de abstracto a simulado) y añade un editor de pistas propio.
- **Linaje B, rama Scrap Mechanic** — misma referencia (Trailmakers). Esta evolución no toca el drivetrain: en cambio activa un módulo de lógica/electrónica programable y un módulo de supervivencia/recolección sobre mundo voxel destructible.

Esto confirma lo anotado en la sección 0: la "evolución" no es un único camino obligatorio por linaje, es una lista de módulos candidatos a activar, y dos evoluciones del mismo juego de referencia pueden activar módulos distintos sin contradecirse.

---

## 6. Qué prepara este documento para el siguiente (Diccionario de Piezas)

Igual que el doc. 1 de Terreno dejó lista la Fase 1 (Diccionario de Sectores), este documento deja listos los campos candidatos para un futuro **Diccionario de Pieza (plantilla) + Diccionario de Vehículo (instancia)**:

- Identificador y categoría (chasis, rueda, motor, conector, arma, engranaje, eje...)
- Linaje de compatibilidad (A / B / ambos)
- Resolución (abstracta / simulada)
- Propiedades físicas base (masa, potencia, arrastre, puntos de conexión)
- Costo y condición de desbloqueo (moneda, misión, nivel)

No se listan valores numéricos ni el catálogo real de piezas — eso es contenido, no esquema, y corresponde al propio Diccionario.

---

## 7. Qué queda deliberadamente fuera de este documento

- **Calibración numérica** de física real (masa exacta, coeficientes de fricción, potencia por motor) — trabajo de playtesting, no de diseño conceptual.
- **Catálogo concreto de piezas, mapas o misiones** — corresponde al Diccionario de Piezas y a documentos de contenido posteriores, no a esta investigación.
- **Terceros linajes** (battle royale vehicular, otros géneros de construcción no mencionados) — fuera de alcance por decisión explícita para esta serie; candidato natural si se decide extender más adelante.
- **Monetización y anuncios** — mencionado como fricción de producto en las reseñas de Battle Climb Racing, pero es decisión de negocio, no de arquitectura de sistema.
- **Arte y estética** (tema espacial vs. terrestre, voxel vs. poligonal) — capa visual, no funcional; no condiciona ningún módulo de esta lista.

---

*Con esta investigación, la nueva serie arranca en el mismo punto en que arrancó Terreno antes de Botánica: un vocabulario de ejes compartido, las divergencias estructurales ya identificadas en vez de descubiertas a mitad de camino, y el esquema de datos del próximo documento ya preparado.*
