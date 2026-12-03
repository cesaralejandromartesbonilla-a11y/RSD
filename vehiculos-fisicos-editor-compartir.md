# Editor / Compartir
### Documento 6 de la serie

> A diferencia de los cinco módulos anteriores, este no se divide entre los dos linajes — vive por completo en Linaje B. El documento 1 ya lo dejó anotado: ausente en referencia y evolución de Linaje A, presente desde la referencia de Linaje B y profundizado en su evolución. Este documento explora distintas formas concretas que puede tomar el editor y el sistema de exportación/importación de planos, sin cerrar en una sola.

---

## 0. Por qué este módulo vive solo en un linaje

| Linaje | Referencia | Evolución |
|---|---|---|
| A | Ausente — no hay editor de pista ni de vehículo más allá de selección de piezas | Ausente — la evolución agrega combate y multijugador (doc. 5), no un editor |
| B | Presente como pilar (taller/Workshop de la referencia) | Se profundiza: editor de pistas propio, sistema de blueprints/sub-ensamblajes |

No se dedica una sección a "cómo lo consume Linaje A de forma restringida" como en los documentos 3 y 4, porque no hay nada que consumir — Linaje A no tiene una versión reducida de este módulo, simplemente no lo tiene.

---

## 1. Qué es un "plano" en términos del modelo ya construido

Un plano no es un concepto nuevo — es la serialización del grafo de conectividad ya definido en el documento 3: los nodos (piezas concretas del documento 2, con su categoría y configuración) y las aristas (conexiones entre puntos declarados), sin el estado físico de tiempo real (velocidad, posición en el mundo). Guardar un plano es congelar ese grafo; cargarlo es reconstruirlo e inicializar la física desde cero sobre él.

Esto tiene una consecuencia directa: **cualquier forma de exportación/importación que se explore en este documento transporta el mismo dato de fondo**, no datos distintos según el método elegido.

---

## 2. Formas distintas que puede tomar el editor mismo

| Forma | Cómo funciona | Cuándo tiene sentido |
|---|---|---|
| Editor en vivo, dentro del mundo | Se construye directamente sobre el vehículo en el espacio de juego, con física activa mientras se edita | Favorece iteración rápida y feedback inmediato; es el modelo de la referencia (Trailmakers) |
| Editor independiente (taller/garage) | Se construye fuera del mundo, sin física en tiempo real interfiriendo, con vista técnica (ejes, medidas) | Favorece precisión; útil para ensamblajes complejos de resolución simulada (doc. 2) donde la física en vivo estorbaría más que ayudaría |
| Editor de pista, separado del editor de vehículo | Mismo principio de grafo (documento 3), pero el "nodo raíz" ya no es un chasis sino un punto de partida de circuito, y las piezas son tramos de pista en vez de piezas de vehículo | Es la profundización propia de la evolución (rama tipo Screw Drivers); no reemplaza al editor de vehículo, coexiste con él como un segundo dominio de contenido |

Ninguna de las tres formas es excluyente entre sí — un mismo juego de Linaje B puede ofrecer editor en vivo para iteración rápida y taller independiente para ajustes finos, sin contradecir el modelo de datos subyacente.

---

## 3. Formas de facilitar exportación/importación de planos

| Forma | Fricción de construcción | Fricción para el jugador | Nota |
|---|---|---|---|
| Archivo local serializado | Baja — es solo volcar el grafo a un formato propio | Media — el jugador debe gestionar archivos, compartirlos manualmente | Útil como base técnica incluso si se ofrece otro método por encima |
| Código compartible en texto | Media — requiere codificar el grafo en una cadena compacta | Baja — se copia y pega en cualquier chat, foro o red social, sin gestión de archivos | Es el método de menor fricción para compartir fuera del juego mismo |
| Repositorio en línea integrado (tipo Workshop) | Alta — requiere backend, moderación, versionado remoto | Muy baja — subir/bajar planos sin salir del juego, con búsqueda y miniaturas | Mayor alcance y descubribilidad, pero es la opción más costosa de construir |
| Metadato visual junto al plano (miniatura, nombre, etiquetas, piezas usadas) | Baja — se genera junto con la serialización | Ninguna — mejora la experiencia sin importar qué método de transporte se use | No es un método de transporte en sí, es una capa que mejora a cualquiera de los tres anteriores |

**Estas cuatro formas no son mutuamente excluyentes ni jerárquicas**: un archivo local serializado puede ser la base técnica que tanto el código de texto como el repositorio en línea codifican o suben por debajo. La decisión de cuál ofrecer al jugador (una, dos o las tres) es de producto, no de arquitectura — este documento deja las tres disponibles como opciones válidas sobre el mismo dato de fondo.

---

## 4. Validación al importar, sin importar el método de transporte

Un plano importado tiene que pasar las mismas verificaciones sin importar si llegó por archivo, código de texto o repositorio:

- **Compatibilidad de piezas**: ¿existen todas las piezas referenciadas en la versión actual del catálogo (documento 2)? Un plano viejo puede referenciar una pieza que cambió de categoría o fue retirada.
- **Regla de convivencia**: el plano no puede mezclar piezas de linaje/resolución incompatibles salvo piezas puente (documento 2, sección 3) — esta regla se verifica también al importar, no solo al construir en vivo, porque un archivo editado a mano podría violarla.
- **Validez estructural**: el plano debe seguir cumpliendo la condición de nodo raíz único y conectividad transitiva (documento 3, sección 4). Si no la cumple, el sistema debe decidir entre rechazar la importación o intentar una reparación automática — ambas son opciones válidas, no se cierra cuál acá.

---

## 5. Sub-planos como unidad reutilizable

El sistema de blueprints/sub-ensamblajes que la evolución de Linaje B agrega no necesita un concepto nuevo: un sub-plano es simplemente un subgrafo del modelo del documento 3, con la particularidad de que expone sus puntos de conexión no usados internamente como "puntos de conexión externos" del conjunto. Insertar un sub-plano en un vehículo mayor es el mismo problema de conectividad de la sección 2 del documento 3, aplicado a un nodo compuesto en vez de a una pieza individual.

---

## 6. Qué queda deliberadamente fuera de este documento

- **El formato de archivo exacto** (JSON, binario, códec propio) — decisión de implementación técnica.
- **La UI del editor** (paneles, atajos de teclado, manejo de cámara) — capa de interacción, no de arquitectura.
- **La moderación de contenido compartido** (planos ofensivos, sistema de reportes) en la opción de repositorio en línea — es política de producto, candidata a su propio documento si se decide construir esa opción.
- **El versionado profundo de piezas** (cómo migrar automáticamente planos viejos cuando una pieza cambia de propiedades entre versiones del juego) — se anota como problema real en la sección 4, pero su solución completa es candidata a un documento propio.

---

*Con este documento, Editor/Compartir queda definido como el módulo exclusivo de Linaje B, con tres formas de editor y cuatro formas de exportación/importación disponibles sin haber cerrado cuál combinación usar — y con la confirmación de que un plano, un sub-plano y una pista no son tres conceptos distintos, son la misma serialización de grafo aplicada a distintos dominios de contenido.*
