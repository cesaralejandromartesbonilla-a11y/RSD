# ⚠️ Reporte de Problema Físico Crítico: Exceso de Potencia, Baja Tracción ("Efecto Hielo") y Vibración a los 3s

> **Estado:** En diagnóstico avanzado — Prototipo de mitigación en `driving/drive_controller.gd:570-593` (pierde potencia máxima) + Auditorías Ronda 6 completadas  
> **Reportado en rama:** `feature/blocks-engines-chains-hoses` (comportamiento estructural en `DriveController` / `VehicleSpawner`)  
> **Informes relacionados:**
> - [`ROUND6_SPRING_JOLT_VS_GODOT.md`](ROUND6_SPRING_JOLT_VS_GODOT.md) — El muelle `Generic6DOFJoint3D` funciona en Jolt (`1/k`), no produce fuerza apreciable en GodotPhysics.
> - [`ROUND6_H2B_SPRING_AUDIT.md`](ROUND6_H2B_SPRING_AUDIT.md) — Reinterpretación de la compresión estática (tope vs muelle).
> - [`ROUND6_VELOCITY_SWEEP.md`](ROUND6_VELOCITY_SWEEP.md) — Barrido 20–83 m/s: Jolt estable pero tope en `47.12 rad/s`; GodotPhysics inestable a ≥40 m/s.

---

## 1. Síntomas Observados
1. **Exceso de potencia vs muy poca tracción ("Efecto Hielo"):** Al acelerar, el vehículo patina como si estuviera sobre hielo en lugar de traccionar con agarre progresivo contra el suelo.
2. **Vibración / oscilación severa tras ~3 segundos:** Después de ~3 segundos de aceleración/marcha, todo el vehículo comienza a vibrar fuertemente.

---

## 2. Hipótesis Técnicas y Puntos de Inspección
1. **Escalado de Par vs Masa y Fricción (`driving/drive_controller.gd` + `driving/vehicle_spawner.gd`):**
   - `Wheel` tiene masa fija (`25.0 kg`), `PhysicsMaterial.friction = 1.2`, y `HingeJoint3D` recibe `PARAM_MOTOR_MAX_IMPULSE` derivado de `torque_output` / `total_torque` sin considerar el radio de la rueda ni el límite real de fricción estática $\mu \cdot N$.
   - Cuando el impulso angular supera el agarre de contacto, la rueda gira libre (*wheelspin*) y `traction_curve` cae al régimen de deslizamiento (`0.60`), amplificando el efecto hielo.
2. **Inestabilidad / Resonancia en Joints a 60 Hz (`HingeJoint3D` + `Generic6DOFJoint3D` + `Knuckle`):**
   - El acoplamiento `Chassis -> (SuspHub) -> Knuckle -> Wheel` con masas dispares (`Chassis` vs `Knuckle=12kg` vs `SuspHub=10kg` vs `Wheel=25kg`) y `PARAM_MOTOR_TARGET_VELOCITY` alto (`max_wheel_speed = 35+ rad/s`) puede inducir resonancia numérica en el solver de Jolt/GodotPhysics al alcanzar altas velocidades (~3s de aceleración).
   - Revisar también la interacción entre `DriveController` (`_physics_process` aplicando `rolling_force` y `aero` al `chassis`) y el giro de `wheel_bodies` con `angular_velocity` elevada.

---

## 3. Hallazgos de Ronda 6 y Prototipo Actual (En Working Tree)

1. **Prototipo y cambios experimentales dejados fuera de `main` (en *working tree*):**
   - `driving/drive_controller.gd` (`L570–L593`): prototipo `use_slip_control` (objetivo de rueda relativo al suelo con radios reales `_wheel_real_radii`) frente al clamp histórico `w_lim`. Mitiga en gran parte el efecto hielo y la vibración, **a costa de perder gran parte de la potencia máxima disponible**.
   - Banderas y logs de diagnóstico en *working tree* (NO commiteadas en `main`):
     - `driving/drive_controller.gd`: `steer_deadzone` (`0.01`), `wheel_radius` (`0.5`), `slip_limit_ms` (`4.0`), `scale_steer_impulse_by_tick` (`false`), y `print()` de telemetría cada `0.25s` en `_physics_process`.
     - `driving/vehicle_spawner.gd`: `fix_susp_linear_limits` (H2-a), `apply_suspension_equilibrium` (H2-b, `true` por defecto), `_vehicle_com_local`, `_compute_suspension_pretension`, `_retune_suspension_equilibrium`, `HUB_MASS` (`10.0`) y `KNUCKLE_MASS` (`12.0`).
     - `driving/surface_material_detector.gd`: `freeze_friction` (`false`).
   - *Nota:* Se dejan apartados del commit de documentación para no introducir ajustes menores (p. ej. equilibrio de mm en Jolt o residuo `0.01 rad`) ni engrosar `vehicle_spawner.gd` / `drive_controller.gd` antes de decidir motor físico y refactorización.
2. **Divergencia de Motor de Física (GodotPhysics vs Jolt):**
   - Según [`ROUND6_SPRING_JOLT_VS_GODOT.md`](ROUND6_SPRING_JOLT_VS_GODOT.md), el muelle de `Generic6DOFJoint3D` **no aplica fuerza elástica apreciable en GodotPhysics** (varía de `k=2200` a `40000` con `rel_y` clavado en ~120.4 mm), mientras que en **Jolt** escala correctamente con `1/k` (`44.1 mm` → `1.9 mm`).
   - Según [`ROUND6_VELOCITY_SWEEP.md`](ROUND6_VELOCITY_SWEEP.md), a `≥ 40 m/s` **GodotPhysics** entra en inestabilidad severa (guiñada `3.9–7.6 rad/s`, colapso de velocidad), mientras que **Jolt** es estable pero está saturado por `physics/jolt_physics_3d/limits/max_angular_velocity = 47.12 rad/s` (~16.5 m/s con `r=0.35 m`).
3. **Conclusión Estratégica:**
   - Intentar resolver **todo** el vehículo mediante cadenas rígidas multi-joint (`Chassis -> SuspHub -> Knuckle -> Wheel`) expone al juego a resonancias, topes del solver y divergencias entre motores de física.
   - De aquí nacen dos líneas de trabajo: (a) **refactorización modular** para eliminar duplicación/código espagueti y (b) la rama semilla de **modo de conducción Arcade** ([`ROADMAP_SEED_ARCADE_MODE.md`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md)) coexistiendo con el modo de simulación física.

---

## 4. Plan de Resolución Aislado
1. Decidir el motor físico objetivo (Jolt con `max_angular_velocity` revisado) para el modo simulación.
2. Completar el test empírico reproducible (`tests/physical/test_traction_and_stability.gd`) que mida `slip_ratio`, velocidad lineal vs $\omega \cdot r$ y vibración vertical/angular durante `5.0s` de aceleración continua.
3. Recuperar la potencia máxima útil sin sacrificar estabilidad sobre el prototipo de `drive_controller.gd:570-593`.
4. Desarrollar la alternativa desacoplada en la rama semilla [`feature/arcade-driving-mode`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md).

---

## 5. Observaciones de Prueba Manual (`feature/arcade-mode-trailmakers`, 2026-12-20)

Tras fijar **Jolt Physics** en `project.godot` y modularizar `driving/` (`SimDriveBackend` + primer prototipo `ArcadeDriveBackend`):

1. **Modo Simulación — "Tick" en ruedas direccionales:**
   - **Síntoma:** Las ruedas delanteras direccionales presentan un pequeño *tick* / oscilación visible al conducir en modo Simulación bajo Jolt Physics.
   - **Sospechosos directos en código:**
     - `SimDriveBackend.apply_steering()` (`driving/backends/sim_drive_backend.gd:55-68`): el auto-centrado aplica `vel = angulo_actual * return_speed` (`8.0`) con `PARAM_MOTOR_MAX_IMPULSE = 1500.0` sin escalado por `delta` ni amortiguamiento, y con zona muerta fija de `0.01 rad` (~`0.57°`).
     - En Jolt Physics, un impulso máximo de `1500.0` constante por tick de `60 Hz` sobre la mangueta (`Knuckle_mass = 12 kg`) puede sobrecorregir el ángulo alrededor de `±0.01 rad` generando un *tick* cíclico (coincide con la hipótesis histórica `#1` de `scale_steer_impulse_by_tick` resguardada en el stash `round6-experimental-driving-flags`).
     - También revisar la interacción del `basis.get_euler().y` local cuando la suspensión `SuspHub` oscila verticalmente.
   - **Estado:** Documentado para aislar y corregir sobre `SimDriveBackend` con medición de oscilación angular en el test físico.
