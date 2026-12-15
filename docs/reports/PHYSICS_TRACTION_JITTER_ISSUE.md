# ⚠️ Reporte de Problema Físico Crítico: Exceso de Potencia, Baja Tracción ("Efecto Hielo") y Vibración a los 3s

> **Estado:** Abierto — Pendiente de investigación y resolución aislada (en solitario)  
> **Reportado en rama:** `feature/blocks-engines-chains-hoses` (comportamiento estructural en `DriveController` / `VehicleSpawner`)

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

## 3. Plan de Resolución Aislado
1. Crear escena de test físico controlado (`tests/physical/test_traction_and_stability.gd`) que mida `slip_ratio`, velocidad lineal vs $\omega \cdot r$ y amplitud de vibración vertical/angular durante `5.0s` de aceleración continua.
2. Calibrar la relación fuerza-velocidad en `DriveController` (límite de tracción $\mu N$, amortiguación angular y masas de `Knuckle`/`SuspHub`/`Wheel`) hasta eliminar el efecto hielo y mantener `0` vibración tras `3s+`.
