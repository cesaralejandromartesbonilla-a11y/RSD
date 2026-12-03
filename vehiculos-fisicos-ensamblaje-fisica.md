# Ensamblaje y Física del Vehículo
### Documento 3 de la serie — nivel conceptual, sin cerrar en una única implementación

> Este documento no elige un método de ensamblaje ni un motor de física. Define los **problemas que cualquier sistema de ensamblaje tiene que resolver**, y dentro de cada problema deja las opciones candidatas abiertas a propósito, porque el mismo esquema debe poder alimentar tanto el carril restringido de Linaje A como el ensamblaje libre de Linaje B (y a cualquier linaje futuro) sin haberse comprometido de antemano con una sola forma de resolverlo.

---

## 0. Qué resuelve este documento y qué deja abierto a propósito

| Resuelve | Deja abierto |
|---|---|
| Qué preguntas tiene que responder cualquier sistema de ensamblaje | Cómo se responde cada pregunta en la implementación concreta |
| Cómo se propagan las propiedades físicas de pieza a vehículo compuesto | Qué motor de física ejecuta esa propagación |
| Qué hace que un conjunto de piezas sea "un vehículo válido" | El algoritmo exacto de validación (grid, grafo, colisión) |
| Cómo el carril 1D de Linaje A se relaciona con esta misma física | El detalle de implementación de esa restricción |

---

## 1. Los tres problemas de fondo, sin importar cómo se implementen

Todo sistema de ensamblaje —sea por grid, por snap libre o por sockets— tiene que resolver los mismos tres problemas. Cambiarle la implementación no cambia la lista:

| Problema | Pregunta que responde | Por qué se deja abierto |
|---|---|---|
| **Conectividad** | ¿Qué piezas pueden tocar a qué otras y cómo se declara esa unión? | Un juego puede resolverlo con grid discreto, otro con snap libre por normal de superficie, otro con sockets tipados — los tres son formas válidas de crear el mismo tipo de dato: una conexión |
| **Propagación de propiedades** | ¿Cómo se agregan masa, potencia, arrastre de piezas individuales en propiedades del vehículo compuesto? | La regla de agregación puede ser distinta por propiedad (algunas suman, algunas promedian, algunas se propagan en cadena) sin que el concepto de "propagación" cambie |
| **Validez estructural** | ¿Qué distingue un vehículo real de una pila de piezas sueltas? | La condición mínima (ver sección 4) es constante; el algoritmo que la verifica no lo es |

---

## 2. Modelo conceptual de conectividad: grafo, no grid

En vez de asumir una cuadrícula, conviene pensar el ensamblaje como lo que es debajo de cualquier implementación: un **grafo**, donde cada pieza es un nodo y cada unión declarada es una arista entre dos puntos de conexión (ya definidos en el Diccionario de Pieza, documento 2).

- Un sistema de **grid discreto** (Trailmakers clásico) es una forma de generar aristas: solo permite unión si dos puntos de conexión caen en celdas adyacentes de una cuadrícula.
- Un sistema de **snap libre por superficie** es otra forma de generar el mismo tipo de arista: la unión se permite si dos normales de superficie se alinean dentro de una tolerancia, sin depender de ninguna cuadrícula.
- Un sistema de **sockets tipados** (un eje solo encaja en un socket "de eje") es una tercera forma: la arista solo se permite si los tipos de los dos puntos de conexión son compatibles.

**Lo importante para esta serie**: el grafo resultante es el mismo dato final en los tres casos. El Diccionario de Pieza no necesita saber cuál de los tres se usa — solo necesita declarar puntos de conexión con suficiente información (posición relativa, orientación, tipo) para que cualquiera de los tres métodos pueda operar sobre ellos.

---

## 3. Propagación de propiedades: reglas de agregación, no promedio automático

Cada propiedad física del Diccionario (documento 2, sección 2) necesita su propia regla de agregación declarada — no todas se combinan igual:

| Propiedad | Candidata de agregación | Nota |
|---|---|---|
| Masa | Suma directa de todas las piezas conectadas | Rara vez varía entre implementaciones |
| Centro de masa | Promedio ponderado por masa y posición relativa de cada pieza | Requiere que cada pieza declare su offset (ya cubierto en doc. 2) |
| Potencia | En resolución abstracta: suma o máximo ponderado. En resolución simulada: resultado de recorrer la cadena motor→eje→engranaje→rueda | La misma propiedad, dos reglas de agregación distintas según resolución — coherente con lo definido en el documento 2 |
| Arrastre | Suma simplificada de coeficientes (abstracta) o función de la silueta expuesta al viento (simulada) | Es la propiedad más sensible a qué tan simulado sea el linaje |

**Principio general**: la regla de agregación es una propiedad del campo, no del motor de física. Esto permite que un mismo campo (potencia, por ejemplo) se agregue distinto en Linaje A y Linaje B sin que el esquema del Diccionario de Pieza tenga que duplicarse — es la misma idea de "resolución expuesta" del documento 2 aplicada ahora a cómo se combinan las piezas, no solo a cómo se describen.

---

## 4. Validez estructural: la condición mínima, no el algoritmo

Independientemente de cómo se implemente la verificación, un ensamblaje es un vehículo válido si cumple dos condiciones conceptuales:

1. **Existe exactamente un nodo raíz** (el chasis, o la pieza designada como ancla) del cual cuelga el resto del grafo.
2. **Toda pieza tiene una ruta de conexión —directa o indirecta— hacia ese nodo raíz.** Una pieza sin ruta al chasis no es parte del vehículo, sea cual sea la razón (se desconectó, quedó flotando, el jugador la soltó sin unir).

Lo que **no** se resuelve acá: si el sistema permite sub-ensamblajes temporalmente desconectados durante la edición (útil para construir "módulos" fuera del vehículo y unirlos después), si hay un límite de piezas o de distancia desde la raíz, o si una pérdida de conexión en pleno movimiento (una pieza que se rompe) genera dos vehículos válidos en vez de uno inválido. Estas son decisiones de diseño de cada implementación, no del concepto de validez en sí.

---

## 5. Cómo el carril 1D de Linaje A consume esta misma física, restringida

Linaje A no necesita un modelo de física distinto — necesita el mismo grafo y las mismas reglas de agregación de las secciones 2-3, con menos grados de libertad expuestos:

| Elemento compartido | Cómo lo usa Linaje B (libre) | Cómo lo usa Linaje A (restringido) |
|---|---|---|
| Grafo de conectividad | Editable por el jugador en tiempo real, cualquier topología | Fijo por plantilla de vehículo, no editable en el momento de subir |
| Masa y centro de masa agregados | Se recalculan mientras el jugador construye | Se calculan una vez al elegir piezas, no cambian durante la subida |
| Potencia agregada | Alimenta un motor de física de cuerpo libre en un mundo 3D | Alimenta una función de aceleración sobre una curva de altura 1D |
| Validez estructural | Se verifica constantemente durante la edición | Se verifica una sola vez, en la pantalla de selección de piezas |

Esto confirma lo que el documento 1 ya anticipaba: la diferencia entre linajes no está en qué se calcula, está en cuántos de esos cálculos quedan expuestos y editables para el jugador en cada uno.

---

## 6. Ejes que quedan abiertos a propósito para la implementación

Ninguno de estos se resuelve en este documento — quedan como decisiones a tomar más adelante, posiblemente distintas por linaje:

- **Método de conectividad**: grid discreto / snap libre por normal de superficie / sockets tipados.
- **Motor de física subyacente**: cuerpo rígido compuesto único / piezas articuladas con constraints (joints) / híbrido con ambos según la pieza.
- **Momento de recálculo de propiedades**: en cada cambio durante la edición (tiempo real) / solo al confirmar el ensamblaje (bake).
- **Tolerancia a sub-ensamblajes desconectados**: permitidos temporalmente durante la edición / prohibidos, toda pieza suelta se descarta al instante.
- **Comportamiento ante pérdida de conexión en movimiento**: la pieza desprendida se vuelve un objeto físico independiente / simplemente desaparece / genera un segundo vehículo válido si aún cumple la condición de raíz.

---

## 7. Qué queda deliberadamente fuera de este documento

- **La elección real de motor de física o librería** — decisión de implementación técnica, no de arquitectura de diseño.
- **El algoritmo específico de snap/colisión** — depende de la elección de la sección 6, no de este documento.
- **Balance de valores** (cuánta masa penaliza cuánta potencia, curvas de daño estructural) — trabajo de playtesting, como ya se dejó fuera en los documentos 1 y 2.
- **UI/UX del editor de ensamblaje** — capa de interacción, no de arquitectura física.
- **El catálogo de piezas concretas** — ya cubierto por el documento 2, no se repite aquí.

---

*Con este documento, la serie tiene ya el modelo conceptual de cómo las piezas del documento 2 se combinan en un vehículo —y cómo ese mismo modelo sirve tanto al carril restringido de Linaje A como al ensamblaje libre de Linaje B— sin haber cerrado todavía ninguna decisión de implementación que hubiera limitado esa flexibilidad.*
