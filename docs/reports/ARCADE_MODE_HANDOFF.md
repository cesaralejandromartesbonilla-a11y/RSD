# 📦 Guía de Comprensión y Continuación: Modo Arcade (*Trailmakers*)

> **Última actualización:** 2026-12-20  
> **Estado en `main`:** Commit `0c4c1d8` (Fases **A1**, **A2** y **A3** completadas y verificadas).  
> **Motor físico del proyecto:** `Jolt Physics` (`project.godot`).  
> **Documentos relacionados:**
> - [`ROADMAP_SEED_ARCADE_MODE.md`](../roadmaps/ROADMAP_SEED_ARCADE_MODE.md) — Hoja de ruta viva.
> - [`SIM_VS_ARCADE_CONTRACT.md`](../roadmaps/SIM_VS_ARCADE_CONTRACT.md) — Matriz de interpretación de bloques por modo.
> - [`PHYSICS_TRACTION_JITTER_ISSUE.md`](PHYSICS_TRACTION_JITTER_ISSUE.md) — Reporte de *tick* direccional en Simulación.

---

## 1. Arquitectura en 30 Segundos

El jugador construye **un único plano (`VehicleGraph` / `.rsd`)**. Al entrar en `DRIVE`, `VehicleSpawner` lee `physics_mode` (`"sim"` o `"arcade"`) y elige cómo generar el vehículo y qué backend asignar a `DriveController`:

```text
VehicleGraph (.rsd)
        │
        ▼
VehicleSpawner (physics_mode: "sim" | "arcade")
   ├── "sim"    ──► HingeJoint3D + Generic6DOFJoint3D + Knuckle + SuspHub
   │                  └──► DriveController + SimDriveBackend
   │
   └── "arcade" ──► SpawnerArcadeBuilder (RigidBody3D único, 0 Joint3D)
                      └──► DriveController + ArcadeDriveBackend (+ ArcadeDriftFX)
```

### Mapa de Archivos del Modo Arcade

| Archivo | Líneas | Responsabilidad |
| :--- | ---: | :--- |
| `driving/backends/drive_backend.gd` | 32 | Contrato base (`get_backend_id`, `on_ready`, `apply_steering`, `apply_traction_and_brakes`). |
| `driving/backends/sim_drive_backend.gd` | 155 | Implementación histórica por `HingeJoint3D` (requiere cadena mecánica). |
| `driving/backends/arcade_drive_backend.gd` | 278 | Física Arcade: raycast `F = k·x - c·v`, agarre lateral/longitudinal, giro 4WS, cardán, `is_drifting`, `is_airborne`, auto-enderezado y control aéreo. |
| `driving/backends/arcade_drift_fx.gd` | 55 | Partículas `CPUParticles3D` por rueda al derrapar/frenar, coloreadas por superficie. |
| `driving/spawner/spawner_arcade_builder.gd` | 204 | Construye chasis único, masa/CoM real, pool global de motores, despeje para ruedas S/M, fricción baja en vientre (`0.12`), audio, cadenas, combustible y aero. |
| `driving/drive_controller.gd` | 392 | Orquestador compartido: input, combustible, RPM, curvas, visuales, aero, superficie y delegación al backend. |
| `core/user_preferences.gd` | 23 | Persiste `physics.mode` (`"sim"` / `"arcade"`) en `user://settings.cfg`. |
| `ui/main_menu.gd` | 263 | Selector **`Física: Simulación (Joints) / Arcade (Trailmakers)`**. |
| `scenes/scene_setup.gd` | 392 | Carga preferencia al iniciar y la guarda/aplica al cambiar el selector. |

---

## 2. Decisiones Técnicas Críticas (No Romper)

1. **Escala de par en Arcade (`arcade_force_scale = 28.0`):**
   - `PartData.get_props(pt).torque_output` está calibrado en RSD como impulso **por tick de 60 Hz** para `HingeJoint3D` (ej. motor eléctrico `23` = `20.0`).
   - En `ArcadeDriveBackend`, `apply_force()` recibe **Newtons continuos**, por lo que sin `arcade_force_scale` los vehículos reales (`01_Coche_Basico`, `mi_carrito_1`, `terreneitor`) apenas se mueven (`0.1–0.8 m/s`).
2. **Pool global de potencia (Sin cadena mecánica obligatoria):**
   - En `SpawnerArcadeBuilder`, si hay al menos un motor, **todas las ruedas son motrices** (`is_driven = true`) y `powertrain_res.total_torque` conserva al menos la suma de todos los motores instalados (`arcade_pool_torque`) incluso si el plano tiene overdrive (`0.33:1`) o el motor no está unido por ejes/engranajes.
   - En `DriveController`, `is_disconnected` se ignora cuando `backend.get_backend_id() == "arcade"`.
3. **Anti-rebote al aterrizar (`_was_grounded`):**
   - En el primer tick de contacto tras caer, `comp_vel` no debe usar `(compression - 0) / delta` sin clamp o el amortiguador catapulta el vehículo hacia arriba. Se usa `_was_grounded` + `clampf(comp_vel, -4.0, 4.0)`.
4. **Despeje y vientre deslizante para ruedas S/M:**
   - Con ruedas S (`r = 0.19 m`), el `BoxShape3D` del chasis puede rozar el suelo; por eso `SpawnerArcadeBuilder` aplica `belly_mat.friction = 0.12` y calcula `rest_len = maxf(0.28, cell_size * 0.48 - wheel_r + 0.12)`.
5. **Exclusivos de Simulación en el MVP Arcade:**
   - `gear_fatigue` (`ctrl.wear_enabled = false`), pistones lineales (`92, 139, 140`) y puente de datos entre islas (`376`).
6. **Herencia GDScript headless:**
   - `SimDriveBackend` y `ArcadeDriveBackend` usan `extends "res://driving/backends/drive_backend.gd"` (no `extends DriveBackend`) para que los tests `--headless --script` resuelvan la clase base sin depender del caché del editor.

---

## 3. Evidencia Empírica Verificada (`main` @ `0c4c1d8`)

### Planos Reales en Modo Arcade (1.5 s acelerando con `W`)
| Plano | Masa | Ruedas | Desplazamiento | Velocidad |
| :--- | ---: | ---: | ---: | ---: |
| `01_Coche_Basico.rsd` | 53.2 kg | 4 | `11.10 m` | `10.74 m/s` |
| `mi_carrito_1.rsd` (overdrive `0.33:1`) | 72.2 kg | 4 | `10.50 m` | `12.10 m/s` |
| `terreneitor.rsd` (overdrive `0.67:1`) | 131.2 kg | 8 | `5.76 m` | `6.67 m/s` |

### Comparativa Fase A3 (`test_sim_vs_arcade_comparison.gd`)
| Caso | Simulación (`Joints`) | Arcade (`Trailmakers`) |
| :--- | :--- | :--- |
| `v0 = 20 m/s` | `min_y=+0.34`, `max_x=0.00`, `v_end=3.0` | `min_y=+0.23`, `max_x=0.02`, `v_end=11.7` |
| `v0 = 40 m/s` | `min_y=+0.34`, `max_x=0.04`, `v_end=5.8` | `min_y=+0.23`, `max_x=0.08`, `v_end=19.3` |
| `v0 = 60 m/s` | `min_y=+0.35`, `max_x=0.06`, `v_end=8.6` | `min_y=+0.23`, `max_x=0.16`, `v_end=24.6` |
| `v0 = 83 m/s` | `min_y=+0.33`, `max_x=0.20`, `v_end=11.3` | `min_y=+0.23`, `max_x=0.30`, `v_end=29.0` |
| Barro (`μ = 0.35`) | `Δz = 3.22 m` | `Δz = 6.68 m`, `yaw = 0.01 rad` |
| Rampa Arcade | — | `aire_detectado=true`, `max_y=3.57 m`, `final_up_y=1.00` |

### Paridad y Estabilidad (`test_arcade_mode_trailmakers.gd`)
- **4x4 conectado:** `joints=0 | grounded=4/4 | Δz=18.88m | yaw_recta=0.04 rad | pico_ω=0.09 | freno 16.65→1.39 m/s | yaw_giro=2.18 rad`.
- **Motor `23` aislado (sin cadena mecánica):** `Sim = desconectado | Arcade Δz=5.22m | reversa v=-3.41 m/s`.

---

## 4. Cómo Verificar Todo en un Comando

```powershell
# Suite completa (unitarios + tests físicos excluyendo diagnóstico Ronda 6 en stash)
powershell -ExecutionPolicy Bypass -File tests/run_all_tests.ps1

# Solo tests del Modo Arcade
$godot = "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe"
& $godot --headless --script tests/physical/test_arcade_mode_trailmakers.gd
& $godot --headless --script tests/physical/test_sim_vs_arcade_comparison.gd
```

---

## 5. Pendientes y Deuda Conocida (Para Futuras Ramas)

- ***Tick* en ruedas direccionales (solo Simulación):** documentado en [`PHYSICS_TRACTION_JITTER_ISSUE.md`](PHYSICS_TRACTION_JITTER_ISSUE.md#L50-L72). No afecta al modo Arcade.
- **Stash resguardado:** `stash@{0}` (`round6-experimental-driving-flags`) conserva las banderas experimentales de Ronda 6 usadas por `test_traction_diagnosis.gd` y `test_velocity_envelope.gd`.
- **Próximas mejoras recomendadas para Arcade (Fase A4+):**
  1. Audio de derrape/neumático vinculado a `backend.is_drifting` y marcas de goma (*decals* o cinta).
  2. Ajustes de *game feel* configurables (sensibilidad de dirección, fuerza de control aéreo, rigidez de suspensión).
  3. Bonus suave de engranajes conectados (aceleración vs velocidad punta) sin volver a desconectar ruedas.
  4. Evaluar integración opcional de pistones (`92, 139, 140`) y puente de datos (`376`) en Arcade.
- **Archivos ajenos no commiteados:** mantener fuera de commits de feature los cambios del plugin/editor (`addons/godot_ai/*`, `.zcode/`, `.gitignore`).
