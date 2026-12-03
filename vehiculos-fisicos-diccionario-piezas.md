# Diccionario de Piezas
### Categorías, Propiedades Físicas Base y Reglas de Convivencia entre Linajes
### Documento 2 de la serie

> Este documento no lista piezas todavía, define el esquema con el que cualquier pieza futura se va a describir — el mismo rol que cumplió el Diccionario de Sectores para Terreno antes de que existiera un solo sector real. Resuelve además cuatro decisiones de diseño tomadas sobre el documento 1: que las categorías necesitan su propio esquema (no solo un nombre en una lista), que las propiedades físicas merecen el mismo tratamiento, y que compatibilidad y resolución no son una etiqueta binaria sino una regla de convivencia con una excepción explícita.

---

## 0. Las cuatro decisiones que este documento incorpora

| Decisión tomada | Consecuencia para el esquema |
|---|---|
| Las categorías necesitan su propio documento | La categoría deja de ser un string suelto ("motor") y pasa a ser una entidad con sub-ejes propios (sección 1) |
| Un motor V4, un I4, un X4 y un radial de 4 cilindros "son lo mismo pero con diferencias" | Existe un eje de **configuración** dentro de la categoría Motor que cambia propiedades derivadas sin cambiar la categoría (sección 1.1) |
| Linaje (A/B) y Resolución (abstracta/simulada) no son exclusión mutua entre linajes, sino **convivencia en el mismo espacio, no en el mismo vehículo** — salvo integración elegante | Se reemplaza la idea de "campo de compatibilidad" por una **regla de convivencia** con una única vía de excepción: la pieza puente (sección 3) |
| Costo/desbloqueo es diseño de juego, pero admite conceptualización aquí | Se define su forma (qué tipo de campo es) sin definir su contenido (tablas, precios, balance) (sección 4) |

---

## 1. Diccionario de Categoría de Pieza (plantilla)

Toda categoría se describe con esta plantilla, no con un nombre suelto:

| Campo | Descripción |
|---|---|
| Nombre de categoría | Chasis, Rueda, Motor, Conector, Arma, Engranaje, Eje, Transmisión... |
| Linaje donde aparece | A / B / ambos |
| Resolución que admite | Abstracta / Simulada / ambas (ver sección 3) |
| Eje(s) de configuración | Sub-variantes dentro de la misma categoría que comparten función pero difieren en propiedades derivadas |
| Propiedades físicas heredadas | Referencia al Diccionario de Propiedades Físicas Base (sección 2) que esta categoría activa |

### 1.1 Ejemplo resuelto: la categoría Motor

Un V4, un I4 (inline), un X4 y un radial de cuatro cilindros son la misma categoría (Motor) y comparten el mismo propósito (convertir combustible/carga en torque), pero **el eje de configuración** cambia propiedades derivadas sin que dejen de ser motores:

| Configuración | Cilindrada compartida | Qué cambia respecto a las demás |
|---|---|---|
| I4 (en línea) | Sí | Bloque angosto y alto, centro de masa elevado, vibración media |
| V4 | Sí | Bloque corto y ancho, centro de masa más bajo, requiere ángulo de banco como propiedad extra |
| X4 (bóxer/oposición) | Sí | Bloque muy bajo y ancho, centro de masa mínimo, refrigeración distribuida |
| Radial de 4 cilindros | Sí | Geometría circular, vibración dependiente de orden de encendido, uso poco común fuera de linaje B simulado |

**Esto es lo que la categoría resuelve y una lista plana no podía**: la categoría "Motor" no necesita cuatro entradas independientes en el diccionario de piezas — necesita una entrada de categoría con un eje de configuración, y cada configuración hereda las propiedades físicas base (sección 2) con valores derivados distintos. El mismo mecanismo se repite para Rueda (eje: diámetro/compuesto/ancho), Arma (eje: tipo de daño/alcance) y cualquier categoría futura.

---

## 2. Diccionario de Propiedades Físicas Base (plantilla)

Estas son las propiedades que una categoría puede activar, independientemente del linaje:

| Propiedad | Aplica en resolución abstracta | Aplica en resolución simulada |
|---|---|---|
| Masa | Sí, valor único | Sí, valor único |
| Potencia | Sí, número plano | Sí, como salida de una curva potencia/RPM |
| Arrastre (drag) | Sí, coeficiente único | Sí, depende de geometría real de la pieza |
| Puntos de conexión | Implícitos, no editables | Explícitos, con orientación y cara de unión |
| Centro de masa (offset) | Opcional, casi siempre heredado del chasis | Obligatorio, propio de cada pieza |
| Torque transmitido | No existe como campo propio (va dentro de "potencia") | Campo propio, se propaga por la cadena eje→engranaje→rueda |

**Regla de diseño**: una propiedad no desaparece entre resoluciones, cambia de forma. La resolución abstracta colapsa varias propiedades simuladas en un solo número; la simulada las separa. Esto es lo mismo que ya pasó en Botánica con "reservas de energía": el campo existe siempre, lo que cambia es cuánto detalle expone.

---

## 3. Reglas de convivencia entre linajes y resoluciones

Linaje (A/B) y Resolución (abstracta/simulada) se gobiernan con la misma regla, no con dos reglas distintas:

- **Conviven en el mismo espacio**: el catálogo de piezas, el taller/garaje y el mundo compartido pueden mostrar piezas de linaje A y B, o de resolución abstracta y simulada, sin ningún problema — no hay necesidad de separarlas en catálogos distintos.
- **No conviven en el mismo vehículo**: un vehículo dado se ensambla en un solo linaje y una sola resolución. Mezclar un chasis de Linaje A (carril de escalada, física restringida) con un drivetrain simulado de Linaje B no es un caso que el sistema deba resolver — es una combinación que no debería ofrecerse en el ensamblaje.
- **Excepción explícita: la pieza puente**. Existen piezas diseñadas a propósito para cruzar esta frontera de forma elegante en vez de forzar toda la cadena a simularse. El caso ya identificado es la **rueda motriz eléctrica** (motor integrado en el buje): abstrae toda la cadena motor→eje→engranaje en una sola pieza autocontenida, por lo que puede aparecer en un vehículo de resolución simulada sin exigirle simular un motor de combustión completo, y puede aparecer en uno de resolución abstracta sin romper su simplicidad.

| Campo nuevo en la pieza | Valor por defecto | Qué significa un valor distinto |
|---|---|---|
| `es_pieza_puente` | Falso | Verdadero habilita esta pieza a ignorar la regla de "mismo linaje/resolución que el resto del vehículo" |
| `linaje_de_origen` | A o B | De qué linaje conceptual proviene, aunque pueda usarse en el otro |
| `resolución_expuesta` | Abstracta o Simulada | Qué nivel de detalle expone hacia afuera, independientemente de qué tan compleja sea por dentro |

Esto evita dos errores: forzar un motor real dentro del carril simplificado de Linaje A (rompería su simpleza), y prohibir cualquier integración eléctrica cross-linaje solo porque las categorías de origen son distintas (perdería el caso legítimo que ya se identificó).

---

## 4. Costo y desbloqueo — conceptualización, no economía

Se define la forma del campo, no su contenido:

| Campo | Tipo de valor | Nota |
|---|---|---|
| Costo conceptual | Unidad abstracta (no moneda real todavía) | Se traduce a números concretos en un documento de balance, fuera de esta serie |
| Condición de desbloqueo | Enum: moneda / misión / nivel / progreso-de-linaje | Una pieza puede requerir más de una condición a la vez |
| Visibilidad previa | Booleano | Si la pieza se muestra bloqueada (genera deseo de progresar) o permanece oculta hasta cumplir la condición |

No se definen aquí tablas de precios, curvas de progresión ni economía dual (moneda blanda/dura) mencionada en el documento 1 — eso pertenece al diseño de juego y de monetización, que esta serie deja fuera a propósito (ver documento 1, sección 7).

---

## 5. Diccionario de Pieza (instancia) — ensamblando todo lo anterior

Una pieza concreta es la combinación de:

```
Pieza
 ├─ Identificador único
 ├─ Categoría (→ Diccionario de Categoría, sección 1)
 │    └─ Configuración específica dentro del eje de esa categoría
 ├─ Propiedades físicas resueltas (→ sección 2, con valores ya derivados de la configuración)
 ├─ Linaje de origen + Resolución expuesta (→ sección 3)
 ├─ es_pieza_puente (→ sección 3)
 └─ Costo y desbloqueo conceptual (→ sección 4)
```

### Ejemplo resuelto de punta a punta

| Campo | Motor V4 (Linaje B, simulado) | Rueda motriz eléctrica (pieza puente) |
|---|---|---|
| Categoría | Motor | Rueda |
| Configuración | V4 | Integrada (motor+buje) |
| Masa | Valor propio de la configuración V4 | Valor propio, algo mayor que una rueda pasiva |
| Torque transmitido | Campo propio, se propaga a un eje separado | Autocontenido, no requiere eje externo |
| Linaje de origen | B | B |
| Resolución expuesta | Simulada | Abstracta hacia afuera, aunque contenga un motor eléctrico simplificado por dentro |
| es_pieza_puente | Falso | **Verdadero** |

---

## 6. Qué queda deliberadamente fuera de este documento

- **El catálogo real de piezas** de cada categoría (qué ruedas, qué armas, qué chasis existen exactamente) — es contenido de juego, candidato a un documento propio por categoría cuando se decida llenarlo.
- **Los valores numéricos** de cualquier propiedad física (masa exacta, curvas de potencia reales) — trabajo de playtesting y balance, no de este esquema.
- **La economía completa** (precios, monedas duras/blandas, curvas de progresión) — se dejó conceptualizado en la sección 4, pero su contenido pertenece a diseño de juego.
- **Categorías nuevas más allá de las ya mencionadas** (Chasis, Rueda, Motor, Conector, Arma, Engranaje, Eje, Transmisión) — se agregan bajo el mismo esquema de la sección 1 cuando aparezcan, sin reabrir este documento.
- **El modelado 3D/arte de cada pieza** — capa visual, no funcional, no condiciona ningún campo de este diccionario.

---

*Con este diccionario, la serie tiene ya el esquema con el que cualquier pieza —presente o futura, de cualquier linaje— se describe de forma consistente, y una regla de convivencia explícita que evita mezclar linajes por accidente sin cerrar la puerta a integraciones elegantes como la rueda motriz eléctrica.*
