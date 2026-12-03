# Terreno / Escenario
### Documento 4 de la serie — el módulo de mayor divergencia entre linajes

> Este es el módulo que el documento 1 ya señaló como el punto de mayor divergencia estructural entre linajes (sección 3): Linaje A necesita solo una curva de altura, Linaje B necesita un mundo navegable en tres dimensiones. Este documento no diseña terreno desde cero para Linaje B — evalúa, a nivel conceptual, si conviene consumir el ecosistema de Terreno que ya existe como proyecto propio (Diccionario de Sectores, Estructura y Jerarquía, Estados y Aspectos Emergentes, Interfaz con Otros Ecosistemas y Agentes) en vez de reinventarlo.

---

## 0. Qué resuelve este documento y qué reutiliza de otro proyecto

| Resuelve | Reutiliza |
|---|---|
| Qué necesita cada linaje de su terreno, a nivel conceptual | El ecosistema completo de Terreno, ya cerrado en su propia hoja de ruta (Fases 0-4) |
| Si esa necesidad justifica conectarse a ese ecosistema o no | El mismo punto de enchufe (Fase 4, Interfaz) que Botánica ya usa, aplicado ahora a un tercer consumidor |
| Qué rol jugaría un vehículo dentro de esa interfaz | El rol de **Remoción** que la propia hoja de ruta de Terreno dejó abierto para "minería, maquinaria, jugador y (más adelante) fauna" |

---

## 1. Terreno en Linaje A: un dato aislado, no un ecosistema

El terreno de Linaje A es una curva de altura 1D que el vehículo recorre de principio a fin. No hay fragmentación, no hay colapso, no hay sedimento relevante para el gameplay — es geometría estática o generada proceduralmente, consumida únicamente por la física de vehículo restringida ya definida en el documento 3.

**Conclusión para este linaje**: no necesita conectarse al ecosistema de Terreno para funcionar. Podría, en el futuro, derivarse de un corte transversal de un Sector real si algún día se quisiera esa coherencia visual — pero eso es una extensión opcional, no una dependencia de diseño. Se anota y no se desarrolla más en este documento.

---

## 2. Terreno en Linaje B: mundo navegable con potencial de deformación real

Linaje B necesita: terreno navegable en 3D, colisión real por geometría, y —en su rama de tipo Scrap Mechanic— terreno destructible. Esta necesidad coincide, campo por campo, con lo que el ecosistema de Terreno ya resuelve:

| Necesidad de Linaje B | Dónde ya está resuelta en Terreno |
|---|---|
| Geometría navegable con propiedades físicas propias (cohesión, permeabilidad) | Diccionario de Sectores (Material + Sector) |
| Fragmentación al recibir impacto o excavación | Sectores: Estructura y Jerarquía |
| Colapso, saturación, erosión como resultado de cruzar umbrales | Estados y Aspectos Emergentes |
| Un punto de conexión ya pensado para agentes externos | Interfaz con Otros Ecosistemas y Agentes |

**Esto es lo que este documento propone, a nivel conceptual**: en vez de que esta serie diseñe su propio sistema de terreno destructible desde cero, Linaje B se declara como un **tercer consumidor** de la Interfaz de Terreno — el mismo rol que hoy cumple Botánica.

---

## 3. Qué pediría Linaje B de esa interfaz, sin diseñar el contrato todavía

Solo a nivel de intención, no de campos exactos:

- **Lectura (pull)**: geometría y estado actual de un Sector (sólido / fragmentado / colapsado) para generar colisión y decidir si es transitable por un vehículo.
- **Escritura (push)**: un vehículo con una herramienta de impacto, excavación o explosión ejercería el mismo **rol de Remoción** que la Interfaz de Terreno ya reservó para minería y maquinaria — no es un rol nuevo que esta serie deba inventar, es el mismo rol con un agente distinto.

La propia hoja de ruta de Terreno ya dejó anotado que "minería, maquinaria, jugador y (más adelante) fauna" ocuparían ese rol. Un vehículo de Linaje B (o una herramienta que transporta) simplemente se suma a esa lista de agentes candidatos.

---

## 4. Qué no se conecta, para no sobre-prometer

- La rama tipo Screw Drivers de Linaje B (foco en drivetrain, no en destrucción de mundo) no necesita esta conexión con la misma urgencia — su pilar es la simulación mecánica, no el terreno. La conexión queda disponible pero opcional para esa rama.
- Solo la rama tipo Scrap Mechanic la necesita con fuerza, porque su pilar de diseño es precisamente destruir y recolectar terreno.
- No se define acá el contrato de datos exacto (qué campos pide la lectura, qué formato tiene la escritura) — eso es un futuro documento de interfaz propio de esta serie, análogo al documento 5 de Terreno, y se escribe cuando se decida construir esta conexión en firme, no antes.

---

## 5. Dependencia resultante

| Pieza de esta serie | Depende de |
|---|---|
| Terreno de Linaje A | Nada de esta serie ni de Terreno — es geometría aislada |
| Terreno de Linaje B, rama no destructible | Nada externo, puede resolverse con geometría propia simple |
| Terreno de Linaje B, rama destructible (tipo Scrap Mechanic) | Que el ecosistema de Terreno tenga cerrada su Fase 4 (Interfaz con Otros Ecosistemas y Agentes) |

Esto replica exactamente la misma lógica de enchufe que ya usó IA de NPCs con Terreno: no bloquea el desarrollo de esta serie (puede probarse con datos ficticios de terreno), pero si se quiere que la destrucción sea real y no solo aparente, requiere que Terreno haya cerrado esa fase primero.

---

## 6. Qué queda deliberadamente fuera de este documento

- **El contrato de datos exacto** de la interfaz entre esta serie y Terreno — queda para cuando se decida construir la conexión, no antes.
- **La generación procedural del perfil 1D** de Linaje A — es contenido, no arquitectura.
- **El balance de destructibilidad** (vida de un bloque de terreno, qué herramienta rompe qué material) — trabajo de playtesting, como en el resto de la serie.
- **La calibración propia de Terreno** (umbrales de colapso, saturación) — ya está fuera de alcance en su propia hoja de ruta, y sigue estándolo acá.

---

*Con este documento, Linaje A queda resuelto como un dato aislado sin dependencias externas, y Linaje B queda posicionado como un tercer consumidor conceptual del ecosistema de Terreno —junto a Botánica— sin haber diseñado todavía el contrato real que los conecta.*
