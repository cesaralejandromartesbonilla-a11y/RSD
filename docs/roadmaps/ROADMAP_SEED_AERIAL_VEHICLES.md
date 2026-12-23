# 🌱 Hoja de Ruta Semilla: Vehículos Aéreos (Referencia: *Trailmakers*)

> **Estado:** Semilla inicial / Documento vivo (**NO es un contrato cerrado**).  
> **Punto de partida en `main`:** Commit `e0fc815` (`Water F2–F4` + `Arcade A4` integrados).  
> **Rama sugerida:** `feature/aerial-vehicles-trailmakers` (creada desde `main`).  
> **Nota de planificación:** Reemplaza temporalmente en prioridad a [`ROADMAP_SEED_MAIN_MENU_B_AND_ROUND2.md`](ROADMAP_SEED_MAIN_MENU_B_AND_ROUND2.md), que queda **postergada** sin iniciar.  
> **Referencia de diseño:** ***Trailmakers*** (solo principios físicos, ergonomía de vuelo y taxonomía de bloques — sin copiar assets comerciales).

---

## 1. Qué Ya Existe en `main` (Base Reutilizable)

Los tracks `T1–T5` (`380..399`) ya dejaron construida buena parte de la infraestructura aérea sobre `ForceProvider` + `BlockRegistry`:

| ID | Bloque | Estado Actual | Rol Aéreo |
| :---: | :--- | :--- | :--- |
| `380` | `PART_JET_ENGINE` | ✅ `jet_engine_provider.gd` | Empuje axial continuo (`-Z`). |
| `381` | `PART_JET_GIMBAL` | ✅ `jet_gimbal_provider.gd` | Empuje vectorial 2 ejes (base VTOL/hover). |
| `382` | `PART_ROCKET_ENGINE` | ✅ `rocket_engine_provider.gd` | Empuje alto / curva de combustión. |
| `383` | `PART_PROP_BLOCK` | ✅ `propeller_provider.gd` | Hélice: empuje proporcional al paso/velocidad relativa. |
| `384` | `PART_THRUSTER_SPACE` | ✅ `thruster_provider.gd` | Thruster ligero de maniobra. |
| `386` | `PART_AIR_BALLOON` | ✅ `balloon_provider.gd` | Sustentación estática tipo dirigible. |
| `388` | `PART_AILERON` | ✅ `aileron_provider.gd` | Par de **alabeo (`roll`)** escalado por `v²`. |
| `389` | `PART_WING_FIN` | ✅ `wing_fin_provider.gd` | Par de **guiñada (`yaw`)** escalado por `v²`. |
| `390` | `PART_SPOILER` | ✅ `spoiler_provider.gd` | Downforce + drag que siempre opone el movimiento. |
| `391` | `PART_GYRO_STABILIZER` | ✅ `gyro_stabilizer_provider.gd` | Auto-enderezado como bloque (`up.y < 0.9`). |
| `392` | `PART_AIR_CONTROL` | ✅ `air_control_provider.gd` | Par aéreo `yaw`/`pitch` cuando no hay contacto con el suelo. |
| `394..396` | Sensores (`Speed`/`Angle`/`Altitude`) | ✅ `driving/blocks/logic/` | Telemetría base reutilizable en HUD/lógica. |

### Brecha Real para Poder Volar como en *Trailmakers*
1. **No existe ala sustentadora real (`LIFT` por velocidad y ángulo de ataque):** `388` (`Aileron`) solo genera par de *roll* y `389` (`WingFin`) solo genera par de *yaw*; ninguna superficie levanta el peso del avión al acelerar.
2. **No existe estabilizador horizontal / elevador (`pitch` aerodinámico):** Falta una superficie dedicada al cabeceo controlado por velocidad relativa (`v²`).
3. **Conflicto de controles entre tierra y aire:** En `DriveController` hoy solo existen `W/S` (`throttle`), `A/D` (`steer`) y `Space` (`brake`). En un avión, `W/S` debe poder controlar **cabeceo o acelerador** sin mezclar con las ruedas ni pelear con `air_control_provider.gd`.
4. **No existe rotor / hélice vertical de helicóptero** con control de empuje/sustentación.
5. **Falta cámara de vuelo + HUD aéreo básico** (velocidad aérea `km/h` / `m/s`, altitud `m`, ángulo de cabeceo/alabeo e indicador de sustentación).
6. **Faltan mallas animadas/FX aéreos** (hélices girando, llama/estela en jets y cohetes) y **planos de ejemplo** `.rsd` (avión básico, planeador, VTOL/helicóptero).

---

## 2. Arquitectura Propuesta (Misma Regla: `ForceProvider`, Cero Bloat)

Seguir el patrón probado en `Wave 0/1/2` sin acoplar el vuelo a `ArcadeDriveBackend` ni `SimDriveBackend`:
- **Nuevos IDs sugeridos:** rango **`403..408`** en `core/part_enums.gd`, `core/part_data.gd`, `core/part_registry.gd` y `core/meshes/force_blocks_meshes.gd`.
- **Proveedor reutilizable:** cada superficie/rotor vive en `driving/blocks/aero/` o `driving/blocks/propulsion/`, lee `state` desde `DriveController` y aplica fuerza/par en su punto de montaje (`apply_force_at_mount`).
- **Compatibilidad total:** ambos modos (`Sim` y `Arcade`) heredan los bloques aéreos automáticamente igual que con el agua (`400..402`).

---

## 3. Fases Propuestas (Abiertas a Ajuste)

### 🔹 Fase V1 — Sustentación Real: Alas y Elevador (`403..405`)
- **`PART_WING_LIFT (403)`** — Ala sustentadora:
  - Calcula flujo relativo en ejes locales del ala (`airspeed`, ángulo de ataque `AoA` respecto al plano del ala).
  - Genera **Lift** (`L = 0.5 · ρ · S · C_L(AoA) · v²`, con entrada suave en pérdida / *stall* si `|AoA|` supera un umbral amigable estilo arcade) + **Drag inducido** siempre opuesto al movimiento.
- **`PART_ELEVATOR (404)`** — Elevador / timón horizontal:
  - Par de cabeceo (`pitch`) proporcional a `v²` y entrada vertical de vuelo, respetando la orientación de montaje (como `aileron_provider.gd`).
- **`PART_WING_DELTA (405)`** *(opcional)* — Ala delta/ancha para jets rápidos con mayor superficie.
- **Test físico (`test_aerial_lift.gd`):** un avión con `Jet/Prop + Wing + Elevator` acelera desde pista, alcanza velocidad de despegue, **se eleva (`ΔY > 5 m`)** y se mantiene nivelado sin volcar ni generar energía infinita.

### 🔹 Fase V2 — Vuelo Vertical: Rotor / Hélice de Helicóptero (`406`)
- **`PART_HELI_ROTOR (406)`** — Rotor principal / hélice vertical:
  - Empuje a lo largo de `+Y` local del bloque proporcional a RPM/empuje (`Space` o `Shift`/`Ctrl` según esquema elegido), con malla giratoria (`Rotor`) y estabilización suave con `391` (`Gyro`).
- **Test físico:** un chasis con `PART_HELI_ROTOR + PART_GYRO_STABILIZER` despega verticalmente, sostiene vuelo estacionario (*hover*) y desciende suavemente.

### 🔹 Fase V3 — Entradas de Vuelo, Coherencia de Control y `grounded`
- Publicar **`state["grounded"]`** desde `DriveController` (ahora `air_control_provider.gd` ya lo espera como fuente autoritativa).
- Añadir entradas dedicadas de vuelo en `DriveController` / `InputMap`:
  - Esquema sugerido (*Trailmakers*-like, configurable):
    - `W / S`: cabeceo (`pitch`) en aire o acelerador de ruedas en tierra *(o `Shift`/`Ctrl` para empuje de jets/rotores y `W/S` para pitch)*.
    - `A / D`: alabeo/guiñada (`roll`/`yaw`).
    - `Space`: empuje vertical / freno en tierra (según bloques instalados).
- Evitar que `ArcadeDriveBackend._apply_upright_stabilization()` combata un alabeo o cabeceo intencional del jugador cuando hay **alas/elevadores activos** y el vehículo está volando.

### 🔹 Fase V4 — VFX, Audio, Cámara de Vuelo y HUD Aéreo
- **Animación y partículas:** giro de aspas en `383` (`Propeller`) y `406` (`HeliRotor`), chorro/estela emisiva en `380..382` (`Jet`, `Gimbal`, `Rocket`) y estelas de punta de ala opcionales a alta velocidad.
- **Cámara:** seguimiento suave alineado al vector de velocidad / morro en el aire (`scenes/scene_setup_camera.gd`).
- **HUD de vuelo contextual:** se muestra al detectar bloques aéreos instalados (`Altitud`, `Velocidad aérea`, `Cabeceo/Alabeo` y estado de `Pérdida/Stall`).

### 🔹 Fase V5 — Planos de Ejemplo y Validación Completa
- Crear 2–3 planos `.rsd` verificables en `tests/physical/`:
  - Avión básico de hélice (`383 + 403 + 404 + 388 + 389`).
  - Jet rápido / planeador (`380 + 403 + 404 + 391`).
  - Helicóptero / VTOL (`406 + 381 + 391`).
- Validar que **el avión despega, vuela, gira, planea y aterriza** con `exit 0` y 0 `SCRIPT ERROR`/`Parse Error`.

---

## 4. Preguntas Abiertas antes de Implementar

1. **Esquema de controles de vuelo:** ¿Prefieres
   - *Opción A (Trailmakers clásico):* `W/S` = `pitch` en aire (acelerador en tierra), `A/D` = `roll`/`yaw`, `Shift` / `Space` = empuje de jets y rotores, `Ctrl` = descenso / frenado.
   - *Opción B (Simple arcade):* `W/S` = empuje siempre, `↑/↓` = `pitch`, `A/D` = `roll`/`yaw`.
2. **Alcance inicial de la rama:** ¿Hacemos primero **Avión (`403` ala sustentadora + `404` elevador + V3 controles + plano de prueba)** antes de **Helicóptero (`406`)**, o ambos juntos?
3. **Interacción con `ArcadeDriveBackend`:** Cuando el vehículo lleva alas/jets y despega (`is_airborne`), ¿desactivamos el auto-enderezado pasivo global para que el avión pueda hacer loopings/giros inclinados libremente (dejando el auto-enderezado solo al bloque `391` Gyro)?
4. **Orientación y centro de sustentación:** ¿Aplicamos la sustentación en el punto de montaje de cada ala (más realista, requiere equilibrar CoM vs CoL) o con un leve asistente de estabilidad para que los primeros aviones no entren en pérdida fácilmente?

---

## 5. Guía Rápida de Arranque para el Nuevo Chat

```powershell
git checkout main
git pull origin main
git checkout -b feature/aerial-vehicles-trailmakers
powershell -ExecutionPolicy Bypass -File tests/run_all_tests.ps1
```

**Prompt sugerido para iniciar:**
> *"Lee `docs/roadmaps/ROADMAP_SEED_AERIAL_VEHICLES.md`. Crea la rama `feature/aerial-vehicles-trailmakers` desde `main` y alinemos las 4 preguntas abiertas antes de implementar la Fase V1 (Alas sustentadoras + Elevador)."*
