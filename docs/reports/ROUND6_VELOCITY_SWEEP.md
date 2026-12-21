# Ronda 6 — Barrido de velocidad: estabilidad en recta a 20–83 m/s

**Fecha**: 2026-12-19
**Motores**: GodotPhysics3D (DEFAULT) y Jolt Physics
**Script**: `tests/physical/test_velocity_envelope.gd`
**CSV**: `tests/physical/out/velocity_*mps_ccd*_*Hz_rep0.csv`

---

## 1. Protocolo

Vehículo A (el de producción: chasis 9×4, motor 260, ejes 15/172, 4 ruedas).
Corredor de 600 m × 16 m con barreras laterales de 1.5 m. El vehículo arranca
asentado y **todos** los cuerpos reciben velocidad inicial −Z de `v0`.
6 s de tick con acelerador a fondo. Un proceso por corrida.

Criterios **pre-registrados** (escritos antes de ejecutar):

| Id | Criterio |
|---|---|
| V1 | Sin atravesado del suelo: ninguna altura de cuerpo < −0.10 m |
| V2 | Sin fuga lateral: `|x|` máx < 8.0 m (corredor de 16 m) |
| V3 | Sin colapso abrupto: ningún tick pierde > 40 % de la velocidad actual |
| V4 | ω de rueda vs límite angular del motor (se reporta) |

**Enmienda de V3 registrada**: en el smoke a 20 m/s, V3 estaba definido como
"conserva ≥ 60 % de v0" y dio 46 %. Se descubrió que mide arrastre, no
estabilidad: la velocidad punta real del vehículo es ~13 m/s, así que arrancar a
83 m/s siempre decae. Se re-registró como detector de colapso **antes** de
ejecutar la matriz completa (solo se había corrido ese smoke).

---

## 2. Resultados

### Jolt Physics

| v0 | Hz | v_fin | keep | caída/tick | min_y | \|x\|máx | ω_rueda máx | guiñada |
|---|---|---|---|---|---|---|---|---|
| 20 | 60 | 7.79 | 39 % | 1 % | 0.308 | 1.17 | 42.35 | 0.038 |
| 20 | 120 | 8.95 | 45 % | 1 % | 0.340 | 1.03 | 41.69 | 0.021 |
| 40 | 60 | 7.87 | 20 % | 1 % | 0.311 | 1.31 | **47.12** | 0.062 |
| 40 | 120 | 8.98 | 22 % | 1 % | 0.340 | 1.43 | **47.12** | 0.060 |
| 60 | 60 | 7.89 | 13 % | 1 % | 0.312 | 1.28 | **47.12** | 0.078 |
| 60 | 120 | 8.99 | 15 % | 1 % | 0.341 | 2.15 | **47.12** | 0.109 |
| 83 | 60 | 7.91 | 10 % | 1 % | 0.313 | 1.19 | **47.12** | 0.088 |
| 83 | 120 | 9.01 | 11 % | 1 % | 0.342 | 1.67 | **47.12** | 0.101 |

### GodotPhysics

| v0 | Hz | v_fin | keep | caída/tick | min_y | \|x\|máx | ω_rueda máx | guiñada |
|---|---|---|---|---|---|---|---|---|
| 20 | 60 | 9.21 | 46 % | 2 % | 0.339 | 2.93 | 38.13 | 0.050 |
| 20 | 120 | 9.28 | 46 % | 1 % | 0.340 | 1.23 | 38.66 | 0.044 |
| 40 | 60 | 8.87 | 22 % | **65 %** | 0.331 | 6.73 | 69.37 | **4.442** |
| 40 | 120 | 8.40 | 21 % | **31 %** | 0.339 | 6.63 | 70.55 | **3.910** |
| 60 | 60 | 2.56 | 4 % | **48 %** | 0.308 | 6.83 | 93.44 | **6.062** |
| 60 | 120 | 9.35 | 16 % | 20 % | 0.339 | 6.66 | 95.84 | **6.868** |
| 83 | 60 | **0.07** | 0 % | **41 %** | 0.290 | 6.73 | 116.58 | **6.225** |
| 83 | 120 | 2.91 | 4 % | 21 % | 0.338 | 6.64 | 120.64 | **7.593** |

---

## 3. Hallazgos

### 3.1 El límite angular de Jolt está confirmado empíricamente

`ω_rueda_max = 47.12 rad/s` **exactamente**, clavado desde 40 m/s en adelante y
en ambos Hz. Coincide con el valor leído en Project Settings:
`physics/jolt_physics_3d/limits/max_angular_velocity = 47.1238899230957`.

Con `r = 0.35 m`, 47.12 rad/s equivalen a **16.5 m/s** de velocidad de rueda.
Por encima de 40 m/s la rueda está **saturada**: la velocidad del vehículo queda
topada por el límite global del proyecto, no por la física del coche. Esto
responde la pregunta del planificador: **la sospecha era correcta y es
medible**.

### 3.2 Ningún motor atraviesa el suelo

`min_y ≥ 0.29 m` en **todas** las celdas de ambos motores. V1 pasa en todas.
El corredor con barreras no registra penetración.

### 3.3 El CCD no cambió nada — y hay que investigar por qué

Las columnas de `ccd=0` y `ccd=1` son **byte-idénticas** en ambos motores, a
todos los Hz y velocidades. El script sí lo aplica (`CCD activado en 7/7
cuerpos`). Dos explicaciones posibles:

1. **No hay nada que CCD evite**: como no hay penetración (3.2), no hay túnel
   que detectar. Sería consistente con los datos.
2. **`set("continuous_cd", true)` no surte efecto** en 4.7.2 headless. El probe
   de ClassDB confirmó que la propiedad existe y es la única (`continuous_cd`,
   sin `ccd_mode` en 4.7.2), pero no que el servidor la honre.

No se puede distinguir con los datos actuales. Queda como pendiente: montar un
caso de penetración **forzada** (pared fina a alta velocidad) donde CCD sí
debería marcar diferencia; si tampoco cambia, es la opción 2.

### 3.4 GodotPhysics es inestable a partir de 40 m/s

Diferencias cualitativas con Jolt, no de grado:

- **Guiñada**: 3.9–7.6 rad/s contra 0.02–0.11 en Jolt. Son dos órdenes de
  magnitud; el coche gira sobre sí mismo.
- **Deriva lateral**: `|x|` llega a 6.7 m (casi las barreras) contra 1.2–2.2 m.
- **Colapso**: a 83 m/s 60 Hz el vehículo queda en **0.07 m/s** (parado). A
  60 m/s 60 Hz, 2.56 m/s. No es arrastre: los picos de caída/tick de 41–65 %
  indican impactos o correcciones bruscas del solver.
- A 20 m/s ambos motores se comportan casi igual, lo que confirma que el
  problema aparece con la velocidad, no con el montaje.

### 3.5 Jolt es estable pero está tope

Jolt no pierde el control en ninguna celda (caída/tick 1 %, guiñada < 0.11
rad/s, sin fuga lateral), pero su velocidad queda **limitada a ~8–9 m/s** por la
saturación de la rueda. Subir `max_angular_velocity` a 400 rad/s (como propuso
el planificador) es condición necesaria para validar alta velocidad de verdad;
con el valor por defecto, este barrido mide el límite del proyecto, no el del
vehículo.

---

## 4. Qué queda probado y qué no

| Pregunta | Respuesta |
|---|---|
| ¿Algún motor atraviesa el suelo a 83 m/s? | **No**, ninguno (min_y ≥ 0.29 m) |
| ¿Se satura la ω de rueda en Jolt? | **Sí**, exactamente en 47.12 rad/s desde 40 m/s |
| ¿El CCD aporta algo en estas condiciones? | **No**, resultados idénticos — falta un caso que lo exija |
| ¿GodotPhysics es estable a alta velocidad? | **No** a partir de 40 m/s (guiñada 4–8 rad/s, colapso a 83 m/s) |
| ¿Jolt es estable a alta velocidad? | **Sí**, pero topado por el límite angular del proyecto |
| ¿La velocidad punta del vehículo es 83 m/s? | **No**: ~8–9 m/s efectivos con el límite actual |

---

## 5. Pendiente

1. **Subir `max_angular_velocity`** (a 400 rad/s para 500 km/h de diseño) y
   repetir el barrido. Es la prueba de alta velocidad real; con el valor por
   defecto no se está midiendo el vehículo.
2. **Caso de CCD forzado**: pared fina a alta velocidad para verificar que el
   parámetro surte efecto antes de descartarlo.
3. El problema de suspensión (ver `ROUND6_SPRING_JOLT_VS_GODOT.md`) sigue
   abierto y bloquea dimensionar `k`, no este barrido.

---

## 6. Nota sobre la estabilidad de ejecución

5 de las 16 corridas terminaron en segfault **después** de escribir el CSV y las
líneas `VE|`/`[TEST-FISICO]`. Es el flake conocido del proyecto; los datos se
recuperaron completos en todos los casos.
