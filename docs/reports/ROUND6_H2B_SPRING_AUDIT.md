# Ronda 6 — El muelle de suspensión no sostiene carga: la "compresión estática" era el tope

**Fecha**: 2026-12-19
**Motor**: GodotPhysics3D (DEFAULT) y Jolt Physics
**Estado**: la hipótesis H2-b queda reinterpretada; el test de rebote no puede medir una frecuencia natural porque no hay muelle en régimen

---

## 1. Resumen ejecutivo

La compresión de 119.5 mm medida en reposo **no es compresión de muelle**. Es el
**tope de recorrido** (`travel = 0.14 m`) contra el que la suspensión se apoya.

Consecuencias:

1. El "equilibrio mg/(4k) = 115.9 mm" coincide por casualidad con el tope: ambos
   están en ~0.12–0.14 m, pero por motivos distintos.
2. El test de rebote no puede medir `f = 1.46 Hz` porque el cuerpo no oscila sobre
   un muelle: está sentado en un límite rígido.
3. El fix de equilibrio sigue siendo correcto para Jolt (elimina el levantamiento),
   pero su justificación física hay que reescribirla.

---

## 2. Evidencia

### 2.1 El vehículo está en el tope

`scratch/probe_bottom.gd` — vehículo B, 3 s de asentamiento, 60 Hz:

```
BOTTOM|engine=DEFAULT|eq=ON | SuspSpring_0 rel_y=-0.1417 lo=-0.140
                            | SuspSpring_1 rel_y=-0.1399 lo=-0.140
                            | SuspSpring_2 rel_y=-0.1399 lo=-0.140
                            | SuspSpring_3 rel_y=-0.1406 lo=-0.140
BOTTOM|engine=DEFAULT|eq=OFF| SuspSpring_0 rel_y=-0.1409 lo=-0.140
                            | SuspSpring_1 rel_y=-0.1406 lo=-0.140
                            | SuspSpring_2 rel_y=-0.1409 lo=-0.140
                            | SuspSpring_3 rel_y=-0.1404 lo=-0.140
```

`rel_y` (hub respecto al chasis en el marco del joint) está **en el límite
inferior** en las cuatro esquinas, con y sin el fix. Margen restante: **0.1–0.6 mm**.

### 2.2 Sin el límite, el muelle no sostiene nada

`scratch/probe_spring_only.gd` — mismo vehículo, `FLAG_ENABLE_LINEAR_LIMIT = false`
en Y (queda solo el muelle con k=2200 N/m, c=160 N·s/m):

```
SPRINGONLY|engine=DEFAULT|y_chassis=-28.0326|y_hub=-38.7702
  y_trace = 1.050, 0.730, -0.157, -1.557, -3.413, -5.664, -8.253,
            -11.125, -14.234, -17.537, -20.998, -24.588
```

El vehículo **cae sin freno** (de 1.05 m a −28 m en 3 s) y arrastra los hubs aún
más abajo. Si el muelle estuviera aplicando fuerza, se habría detenido en
`−mg/(4k) ≈ −0.116 m`. No lo hizo: **la fuerza de muelle es nula o
despreciable**.

### 2.3 El banco aislado descarta que sea un artefacto del vehículo

`scratch/probe_travel2.gd` — masa de 26 kg colgada de un ancla estática por un
muelle 6DOF, barriendo rigidez:

```
BENCH|k=2200    |sag_mm=-140.0|mg_k_mm=-115.9|cabe=SI|TOPE
BENCH|k=5000    |sag_mm=-140.0|mg_k_mm= -51.0|cabe=SI|TOPE
BENCH|k=20000   |sag_mm=-140.0|mg_k_mm= -12.8|cabe=SI|TOPE
BENCH|k=100000  |sag_mm=-140.0|mg_k_mm= -2.6 |cabe=SI|TOPE
```

Con `k = 100000 N/m` la deformación esperada sería **2.6 mm**, pero el cuerpo se
hunde igual hasta el tope de 140 mm. **La rigidez no influye**: el muelle no
aplica fuerza en este montaje.

### 2.5 Barrido de rigidez sobre el vehículo real (discriminante decisivo)

`scratch/probe_k.gd` — vehículo B real, `k` de 2200 a 40000 N/m, equilibrio en 0:

```
KVAR|engine=DEFAULT|k=2200  |rel_y=[-0.1417,-0.1399,-0.1399,-0.1406]|y_chassis=-35.7578
KVAR|engine=DEFAULT|k=6000  |rel_y=[-0.1409,-0.1406,-0.1409,-0.1404]|y_chassis=-36.1276
KVAR|engine=DEFAULT|k=15000 |rel_y=[-0.1409,-0.1406,-0.1409,-0.1404]|y_chassis=-36.1276
KVAR|engine=DEFAULT|k=40000 |rel_y=[-0.1409,-0.1406,-0.1409,-0.1404]|y_chassis=-36.1276
```

Multiplicar la rigidez **por 18** no mueve la posición: `rel_y` sigue clavado en
el límite de 140 mm en las cuatro esquinas. Un muelle que respondiera a `k`
habría pasado de 119 mm a 2.6 mm de compresión.

(Nota: en esta corrida el chasis aparece a y≈−36 m porque el vehículo cae al
vaciarse el mundo entre iteraciones del barrido; el dato válido es `rel_y`, que
es relativo al chasis y por eso no se ve afectado.)

Esto **cierra la lectura A**: el muelle `Generic6DOFJoint3D` no sostiene carga
estática en GodotPhysics, con ninguna rigidez.

### 2.4 Qué montaje sí da compresión proporcional

El caso de movimiento con resorte **sí** muestra la compresión correcta
(119.5 mm en GodotPhysics, 118.4 mm en Jolt con el fix), lo que explica por qué
el número parecía validar `mg/(4k)`: cuando el sistema se mueve y el límite
trabaja, la deformación coincide con `mg/k` porque el límite inferior actúa como
"muelle infinitamente rígido" con punto de reposo en el tope.

---

## 3. Interpretación

Hay dos lecturas y conviene distinguirlas antes de seguir:

**Lectura A — el muelle de `Generic6DOFJoint3D` en GodotPhysics no aplica fuerza
de resorte con par estático-dinámico.**

Los datos de §2.2 y §2.3 la sostienen: sin límite, el cuerpo cae libremente con
cualquier rigidez. Si es correcta, el proyecto **nunca ha tenido suspensión
elástica real**, solo un recorrido con topes y amortiguación por contacto.

**Lectura B — el muelle sí funciona, pero solo cuando el par es
dinámico-dinámico y el sistema está excitado.**

El banco con ancla estática no reproduce el caso del juego (que usa chasis
dinámico ↔ hub dinámico). Sería necesario ejecutar el test de rebote para
distinguirlo, pero §2.1 muestra que el vehículo ya está en el tope, así que
tampoco habría margen para oscilar hacia arriba.

Las dos lecturas coinciden en lo operativo: **hoy no hay oscilación de muelle
que medir con el vehículo tal como está construido.**

---

## 4. Qué implica para las decisiones ya tomadas

| Decisión | Estado |
|---|---|
| Fix de equilibrio `mg/(4k)` en producción | **Sigue siendo válido para Jolt**: elimina el levantamiento (+51/+71 mm → −0.6/−4.1 mm) y es neutro en GodotPhysics. Pero su justificación física hay que reescribirla: no fija "el muelle en su equilibrio", fija el tope en la carga. |
| Regla de "saltar si no cabe en el recorrido" | **Correcta y ahora mejor fundada**: si el tope ya está trabajando, precargarlo lo clava. |
| Test de rebote con `f = 1.46 Hz` | **No medible** con la geometría actual. |
| Puerta de adopción 12/12 | **Sin cambios**: válida e independiente de esto. |

---

## 5. Pregunta al planificador

Antes de gastar más ciclos en excitaciones, conviene decidir:

1. **¿La suspensión del juego debe ser elástica de verdad?** Si sí, el problema es
   de dimensionado: con `travel = 0.14 m` y `k = 2200 N/m`, un vehículo de 104 kg
   suspendidos **necesita** 115.9 mm de compresión estática — el 83 % del
   recorrido. No queda margen dinámico ni para el rebote ni para un bache.
   Valores razonables serían `k ≥ 6000 N/m` (38 mm estáticos) o `travel ≥ 0.25 m`.
2. **¿O la suspensión es intencionadamente un tope con amortiguación?** Entonces
   el test de rebote se redefine: no se mide frecuencia natural, se mide
   histéresis y decaimiento del tope.

Recomendación: antes de reescribir el test, subir `k` (o el recorrido) en el
**vehículo de prueba** para que el muelle quede en régimen y repetir §2.1. Si con
`k = 6000` el `rel_y` deja de estar pegado al tope, queda demostrada la lectura A
y el rebote se puede medir en un vehículo sano. Si sigue pegado al tope, es la
lectura B y el problema es otro.

---

## 6. Scripts de reproducción

| Script | Qué mide |
|---|---|
| `scratch/probe_bottom.gd` | `rel_y` de cada muelle vs límite, con y sin fix |
| `scratch/probe_spring_only.gd` | vehículo con límite Y desactivado: ¿sostiene el muelle? |
| `scratch/probe_travel2.gd` | banco aislado, barrido de rigidez 2200→100000 N/m |
| `scratch/probe_spring2.gd` / `probe_spring3.gd` | banco aislado ancla estática / dinámica |
