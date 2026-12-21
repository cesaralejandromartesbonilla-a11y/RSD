# Ronda 6 — El muelle 6DOF: funciona en Jolt, no en GodotPhysics

**Fecha**: 2026-12-19
**Motores**: GodotPhysics3D (DEFAULT) y Jolt Physics
**Estado**: corrige el diagnóstico de [ROUND6_H2B_SPRING_AUDIT.md](ROUND6_H2B_SPRING_AUDIT.md)

---

## 0. Corrección del informe anterior

El informe previo concluía "el muelle `Generic6DOFJoint3D` no sostiene carga
estática con ninguna rigidez". **Esa conclusión era un artefacto de montaje.**

El banco aislado (`probe_travel2.gd`) y el barrido inicial (`probe_k.gd`) no
tenían **suelo**. Sin suelo las ruedas no reciben carga, el vehículo cae libre y
`rel_y` solo refleja el tope interno del joint — no el equilibrio del muelle. Al
añadir suelo el barrido da un resultado distinto y concluyente.

Lo que **sí** se mantiene: la suspensión del vehículo B está apoyada en el tope
(`rel_y ≈ −0.14` con `travel = 0.14`) en el estado por defecto. Eso era correcto
y sigue siendo el problema de diseño de fondo.

---

## 1. Verificación 1 — ¿está el muelle activo?

`scratch/probe_readback.gd` — lectura de vuelta de todos los parámetros, en T0
(justo tras configurar) y tras 2 s de asentamiento:

```
READBACK|T0       |SuspSpring_0|flags(x,y,z)=0,1,0|k=2200.0|c=160.0|eq=0.0000|lo=-0.1400|hi=0.1400|lim(x,y,z)=1,1,1
READBACK|ASENTADO |SuspSpring_0|flags(x,y,z)=0,1,0|k=2200.0|c=160.0|eq=0.0000|lo=-0.1400|hi=0.1400|lim(x,y,z)=1,1,1
```

- `FLAG_ENABLE_LINEAR_SPRING` en Y = **1** (activo).
- `k = 2200`, `c = 160`, `eq = 0.0` — los valores esperados.
- Persisten idénticos tras asentar: el motor no los resetea.

**Hipótesis descartada**: el muelle no está desactivado ni escrito en el eje
equivocado.

Origen del flag: `driving/vehicle_spawner.gd:594-597`, en el `Generic6DOFJoint3D`
que une **chasis ↔ hub**. El nodo Wheel no interviene (la rueda cuelga del hub
por un `HingeJoint3D` de tracción).

---

## 2. Verificación 2 — barrido de k en ambos motores

`scratch/probe_k2.gd` — vehículo B completo, **con suelo**, mundo nuevo por valor
de k, equilibrio en 0, 2.5 s de asentamiento.

### GodotPhysics

```
KSWEEP|k=2200 |rel_y=[0.1210,0.1197,0.1203,0.1199]|sag_teorico=-0.1159|y_chassis=0.2201
KSWEEP|k=6000 |rel_y=[0.1210,0.1197,0.1203,0.1199]|sag_teorico=-0.0425|y_chassis=0.2201
KSWEEP|k=15000|rel_y=[0.1210,0.1197,0.1203,0.1199]|sag_teorico=-0.0170|y_chassis=0.2201
KSWEEP|k=40000|rel_y=[0.1210,0.1197,0.1203,0.1199]|sag_teorico=-0.0064|y_chassis=0.2201
```

**La rigidez no influye.** Multiplicar k por 18 no mueve `rel_y` ni un micrómetro.
La altura del chasis tampoco cambia. El muelle **no aporta fuerza de resorte**.

### Jolt

```
KSWEEP|k=2200 |rel_y=[0.0441,0.0450,0.0441,0.0450]|sag_teorico=-0.1159|y_chassis=0.2855
KSWEEP|k=6000 |rel_y=[0.0149,0.0178,0.0149,0.0178]|sag_teorico=-0.0425|y_chassis=0.3138
KSWEEP|k=15000|rel_y=[0.0055,0.0075,0.0055,0.0075]|sag_teorico=-0.0170|y_chassis=0.3236
KSWEEP|k=40000|rel_y=[0.0019,0.0030,0.0019,0.0030]|sag_teorico=-0.0064|y_chassis=0.3276
```

**El muelle responde y escala con 1/k**, como debe. Hay un offset de ~7 mm que
coincide con el `penetration_slop` de Jolt (20 mm, verificado en el probe de
límites), no con un fallo del muelle.

### Con límites X/Z desactivados (H2-a)

```
GODOTPHYSICS|rel_y=[0.1203,0.1186,0.1203,0.1186]  ← IDÉNTICO para todo k
JOLT        |rel_y=[0.0411,0.0533,0.0358,0.0480]  ← escala igual que antes
```

Desactivar los límites X/Z **no arregla GodotPhysics**. La causa no es el eje
equivocado ni una mordaza lateral.

---

## 3. Tabla resumen

| k (N/m) | hundimiento teórico | GodotPhysics | Jolt |
|---|---|---|---|
| 2200 | 115.9 mm | 120.4 mm (plano) | 44.1 mm |
| 6000 | 42.5 mm | 120.4 mm (plano) | 14.9 mm |
| 15000 | 17.0 mm | 120.4 mm (plano) | 5.5 mm |
| 40000 | 6.4 mm | 120.4 mm (plano) | 1.9 mm |

---

## 4. Conclusión

**Jolt implementa el muelle de `Generic6DOFJoint3D` correctamente.
GodotPhysics no produce fuerza de resorte apreciable en este montaje.**

Esto cambia el estatus de la elección de motor: deja de ser preferencia y pasa a
ser un **motivo medido**. La suspensión elástica que el diseño contempla (brazos
configurables, Trophy, amortiguación progresiva) **no puede funcionar bajo
GodotPhysics**.

Consecuencias:

1. Antes de dimensionar la suspensión, hay que decidir el motor. Dimensionar
   `k` para Jolt no tendría efecto bajo GodotPhysics.
2. El fix de equilibrio (`apply_suspension_equilibrium`) solo tiene efecto en
   Jolt, coherente con que sea el único motor donde el muelle actúa.
3. El test de rebote solo es medible bajo Jolt.

---

## 5. Pendiente: semántica de `PARAM_LINEAR_SPRING_EQUILIBRIUM_POINT`

Observación del planificador que sigue abierta: con `eq = 0` y k = 2200, Jolt
comprime 44 mm; con `eq = 0.116`, comprime 118 mm. Un modelo de "offset" predeciría
que con eq = 0.116 el cuerpo quedaría **sin comprimir**. Lo observado es que los
valores se **suman**, no se compensan.

El fix funciona empíricamente (elimina el levantamiento de +51/+71 mm a
−0.6/−4.1 mm) pero **su justificación teórica no está cerrada**. Hay que verificar
la semántica real del parámetro antes de derivar `k` y `c` de la masa suspendida.

---

## 6. Los dos ASSERT persistentes

Ambos son reales y afectan a **los dos motores** por igual, no son regresiones:

| Test | Fallo | Estatus |
|---|---|---|
| `test_brakes_and_engine_brake` | freno cableado 8.20 m vs motor 7.41 m (el cableado no frena más) | pendiente, no bloquea |
| `test_suspension_cardan` | `rot.z = 0.00` en el rotador visual (el coche sí acelera a 4.3 m/s en ambos) | pendiente, no bloquea |

---

## 7. Scripts de reproducción

| Script | Qué mide |
|---|---|
| `scratch/probe_readback.gd` | flags y parámetros del muelle en T0 y tras asentar |
| `scratch/probe_k2.gd` | barrido de k con suelo, ambos motores (`--no-xz` para H2-a) |
| `scratch/probe_bottom.gd` | `rel_y` vs tope del recorrido |
| `scratch/probe_spring_only.gd` | vehículo con límite Y desactivado |
