# Screwdriver MVP: documento de diseño

*Borrador redactado a partir de tus notas. Lo marcado como "Propuesta" es una sugerencia de implementación, no una decisión tomada.*

## 1. Visión y alcance

El MVP consiste en construir un **screwdriver** completo, con todo lo que representa y sus pequeños detalles. Una vez sólido, la meta de evolución es trasladar esa inmersión a una combinación **Trailmakers + Screwdriver + GearBlocks**: construcción libre de vehículos, física detallada y sistemas mecánicos creíbles.

**Objetivo central de ingeniería:** que el costo de cálculo ocurra *antes* de generar el vehículo, de modo que en juego cada bloque o ladrillo ya lleve sus estadísticas precalculadas y el rendimiento en ejecución sea mínimo.

## 2. Principio de arquitectura: entradas y reacciones

El proyecto no debe "entender" qué es una rueda, un tren motriz o un horno. Solo debe entender **entradas** y **reacciones**.

- Un bloque expone *puertos de entrada* (valores que recibe) y define cómo *reacciona* (qué hace con ellos).
- Una rueda delantera que pivota no es un caso especial: es un bloque cuya reacción a una entrada de tipo "dirección" es rotar sobre su eje. Una rueda trasera simplemente no tiene esa entrada conectada.
- **Problema detectado:** hoy las ruedas delanteras pivotan *automáticamente*. La solución es eliminar ese comportamiento implícito y volverlo una conexión explícita entrada → reacción.

**Propuesta:** un modelo de datos mínimo con tres piezas: `Fuente` (produce valores), `Cable/Asignación` (enlaza una fuente con un puerto) y `Puerto` (recibe y dispara la reacción del bloque).

**Tipos de valor:** lo que procesa cada puerto depende del módulo o bloque. Una rueda, por ejemplo, no entiende un booleano: solo entiende entradas textuales persistentes. El sistema de entradas se inspira en Trailmakers.

### Formato de las entradas textuales

Las entradas son **literales**, sin mayor misterio:

- **Entrada persistente:** una cadena que se mantiene mientras la acción continúa, por ejemplo `WWWWWWW`.
- **Pulso:** una entrada única, por ejemplo `W`.

La diferencia entre ambas es lo que permite que un bloque distinga una acción sostenida de una puntual.

## 3. Física de fluidos en vehículos

Secciones a documentar y calcular de forma independiente:

- **Resistencia aerodinámica (drag):** depende de la forma expuesta, la velocidad y la densidad del medio.
- **Carga aerodinámica (downforce):** fuerza vertical generada por la forma de la carrocería; afecta la tracción y la estabilidad.
- **Flotabilidad:** volumen desplazado frente a masa; determina si el vehículo flota, cuánto se hunde y cómo se inclina.
- **Hidrodinámica:** arrastre y comportamiento dentro del agua, separada de la aerodinámica.

Cada una produce estadísticas que se almacenan en el vehículo ya generado.

## 4. Pipeline de precálculo y optimización

### 4.1 Raycasts sobre la carrocería

Varios raycasts impactan la carrocería **a distintas velocidades**, y de ellos depende cuánto siguen la forma del vehículo. De ese seguimiento salen los datos de arrastre y carga.

### 4.2 Dos versiones del sistema

- **Versión estática:** vive junto al plano (en la fase de diseño/construcción) y trabaja con la geometría tal como está.
- **Versión en tiempo de ejecución:** verifica que los raycasts y su seguimiento de la forma sigan intactos. Si detecta un cambio, **rehace el cálculo desde el punto de cambio**, no desde cero.

### 4.3 Carga distribuida en el tiempo

Por eso no se calcula todo de golpe: el trabajo se **disipa a lo largo del tiempo**. Al terminar, el juego genera un ladrillo con las estadísticas ya resueltas, lo que mejora mucho el rendimiento.

**Presupuesto autónomo:** el sistema monitoriza los fotogramas por segundo y, por debajo de un umbral de 15, reduce el cálculo poco a poco. **Propuesta:** una cola de trabajos cuyo presupuesto por fotograma se ajusta solo según esa medición.

## 5. Validadores y visualización de raycasts

Cada sección tiene su **propio validador**, independiente de las demás:

- Aerodinámica ≠ hidrodinámica.
- Relación de transmisión ≠ cálculo de la secuencia de marchas.
- Todo ocurre **antes de generar el vehículo**.

La retroalimentación **no es un HUD**: son **líneas o estelas** dibujadas en el espacio 3D que representan dónde está cada raycast y cómo sigue la forma del vehículo. Sirve tanto al jugador como para depuración.

**Memoria del validador:** cada validador recuerda lo ya validado para descartar validaciones redundantes. Por ejemplo, cambiar la pintura no debe recalcular la relación de transmisión.

**Punto de cambio:** lo determina el propio validador. Todos deben tener su versión de cambios mínimos y correcciones mínimas: en una caja de cambios a la que se le cambió un engranaje, no se recalculan los demás.

### Ejemplo: validador aerodinámico

El validador aerodinámico conserva sus **raycasts originales** y una **lista de bloques de mayor impacto**. Al revisar esa lista pasan dos comprobaciones:

1. **Revisión por raycast:** se lanzan los raycasts y, si detectan el mismo bloque que la lista, está bien.
2. **Revisión por entorno:** se revisan los bloques alrededor del raycast y, si coinciden con la lista, se da el visto bueno.

Si alguna comprobación falla, se rehace el cálculo desde ese punto (ver 4.2).

**Propuesta:** una interfaz común de validador (`Validar()`, `Estado`, `Mensaje`, más su versión de cambios mínimos) para que las estelas y cualquier otra herramienta puedan consultar cualquier validador sin conocerlo.

## 6. Factorías como vehículos

El concepto de factoría se toma de **TerraTech**: son casi iguales a sus fábricas. Las factorías (un horno, una fábrica de procesado) se construyen con **exactamente el mismo sistema** que los vehículos: mismos bloques, mismas entradas, mismas reacciones, mismos validadores y mismo precálculo. La diferencia es solo la configuración, no el motor del sistema.

**Papel en el juego:** las factorías son el **núcleo de la manufactura** y parte del **ciclo de juego**. Internamente se representan como un vehículo.

## 7. Sistema de entradas

Las entradas pueden provenir de:

- El **jugador** (teclas, controles).
- **Sensores**: altímetro, velocímetro.
- **Puertas lógicas** (fase posterior).

Todas se tratan igual: una fuente de valores que se asigna a puertos.

## 8. Mejoras de calidad de vida

- **Modo espejo** al construir (simetría automática).
- **Movimiento con WASD** dentro del modo construcción.
- **Asignar entradas específicas a cada bloque** que lo permita.

## 9. Hoja de ruta sugerida

1. **Núcleo:** modelo de entradas/reacciones y bloque básico.
2. **MVP del screwdriver:** construcción, ruedas con dirección explícita, tren motriz como simple cadena de entradas.
3. **Precálculo:** raycasts estáticos, luego versión en ejecución con recálculo parcial.
4. **Validadores y estelas de raycasts** por sección.
5. **Sensores y puertas lógicas.**
6. **Factorías** sobre el mismo sistema.
7. **Integración** con la visión Trailmakers + Screwdriver + GearBlocks.

## 10. Puntos abiertos

Los tres puntos abiertos anteriores quedaron resueltos y se integraron arriba (secciones 2, 5 y 6). Sin puntos abiertos por ahora.
