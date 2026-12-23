# 🌊 Informe de Rama — `feature/water-f2-f4-and-arcade-a4`

> **Base:** `main` @ `377f578` (`2026-12-21`)  
> **Rama:** `feature/water-f2-f4-and-arcade-a4`  
> **Alcance:** Agua F2 (arrastre/corriente), F3 (oleaje), F4 (presentación/peligro) y Arcade A4 (game feel, derrape, engranajes, coherencia aero).  
> **Estado:** Implementado y verificado con la suite completa (`exit 0`). **Pendiente de merge** a `main`.

---

## 1. Resumen Ejecutivo

La rama cierra las cuatro fases del sistema de agua (`F1` ya estaba en `main`) y el pulido Arcade `A4`:

| Bloque | Sistema | Resultado |
| :---: | :--- | :--- |
| **A** | Agua F2 — arrastre y corriente | ✅ `water_forces.gd`, perfil parametrizado, editor `[C]`/`[V]` |
| **B** | Agua F3 — oleaje | ✅ `water_waves.gd` + shader espejo, editor `[O]` |
| **C** | Agua F4 — presentación y peligro | ✅ splash, estela, hélices, aviso/reinicio |
| **D** | Arcade A4 — game feel | ✅ audio/marcas de derrape, panel de ajustes, bonus de engranajes, coherencia aero |

**Verificación global:** `tests/run_all_tests.ps1` → `exit 0`, *"All test suites passed successfully!"*, sin `SCRIPT ERROR` ni `Parse Error`.

---

## 2. Bloques Entregados

### A — Agua F2: arrastre y corriente
- **`water/water_forces.gd`**: aceleración hidrodinámica pura (sin nodos) sobre la velocidad **relativa a la corriente**, descompuesta en ejes longitudinal/lateral/vertical.
- **`water/water_profile.gd`**: `drag_linear`, `drag_quadratic`, `drag_lateral_multiplier`, `drag_vertical_multiplier`, `current_velocity`; defaults calibrados y serializados.
- **`driving/drive_controller.gd`**: sustituye el arrastre fijo `mass·1.8` por `WaterForces`; telemetría `water_drag_newtons`.
- **Editor**: `[C]` cicla corriente, `[V]` cicla viscosidad, con undo y HUD.
- **Efecto:** un bote sin empuje converge a `current_velocity`; el derrape lateral se frena más que el avance.

### B — Agua F3: oleaje
- **`water/water_waves.gd`**: dos senos direccionales (principal + perpendicular al 62 % de longitud) y normal por diferencias finitas de la misma función.
- **`water/water_wave_surface.gdshader`**: réplica GLSL exacta, desplazamiento de vértices y normal.
- **`water/water_volume.gd`**: superficie y paredes separadas; AREA usa `PlaneMesh` subdividido, BASIN su rejilla horneada; `wave_time` compartido entre `query_at()` y el uniform del shader.
- **Perfil/editor**: `wave_direction` serializado; `[O]` alterna oleaje.
- **Efecto:** el vehículo flota y se inclina siguiendo la ola; `waves_enabled = false` mantiene F1 intacto.

### C — Agua F4: presentación y peligro
- **`water/water_splash_fx.gd`**: salpicadura one-shot con audio PCM procedural cacheado, disparada en el cruce `depth <= 0 → > 0`.
- **`water/water_wake_fx.gd`**: estela de espuma continua para `401` y `402` cuando están sumergidos y con empuje.
- **Hélices**: `Rotor` en las mallas de `401/402`; giro proporcional al throttle.
- **Peligro**: `water_is_dangerous` + `water_telemetry_display` en HUD; reinicio al último spawn tras **1,5 s** continuos en agua peligrosa.

### D — Arcade A4: game feel y coherencia
- **`driving/backends/arcade_skid_audio.gd`**: bucle de ruido filtrado procedural; pitch/volumen por superficie.
- **`driving/backends/arcade_skid_marks.gd`**: pool `MultiMesh` de 240 quads en mundo, color por superficie y espaciado por rueda.
- **`core/user_preferences.gd`** + **`ui/main_menu.gd`** + **`scenes/scene_setup.gd`**: panel `🎛️ Game Feel` (dirección, control aéreo, suspensión) persistido en `user://settings.cfg` → `[game_feel]` y aplicado en caliente al backend Arcade.
- **`driving/spawner/spawner_arcade_builder.gd`**: `apply_power_bonus()` — punta ×`ratio^0.35` (0,85–1,25), par ×`ratio^-0.25` (0,85–1,15), nunca por debajo del pool de motores.
- **`core/validators/aerodynamics_validator.gd`**: `388/389/390` dejan de contarse como bloques sólidos planos; `390` con Cd/Cl 0 (autoridad única del provider) y `388/389` como placas delgadas.

---

## 3. Decisiones de Diseño

| Tema | Decisión | Motivo |
| :--- | :--- | :--- |
| Unidades del arrastre | `WaterForces` devuelve **aceleración** (m/s²); el controlador multiplica por masa | Testeable en headless sin `RigidBody3D` y reutilizable por Sim y Arcade |
| `drag_quadratic` por defecto | `0.05` (antes `0.35`) | Con 0.35 una entrada a 30 m/s producía ~315 m/s² y desestabilizaba Jolt |
| Corriente | Arrastre sobre velocidad relativa | Deriva natural a `current_velocity` sin una fuerza extra |
| Oleaje | Dos senos, **sin** `FastNoiseLite` | `wave_noise` no se serializa; el ruido rompería la sincronía física↔shader |
| Reloj del oleaje | `wave_time` propio del volumen | Evita el desfase entre `TIME` del shader y el acumulador de física |
| Splash | Emitir **después** de posicionar el nodo | Las partículas con `local_coords=false` congelan su posición al emitirse |
| Agua peligrosa | Aviso + reinicio al spawn (1,5 s) en vez de vida | El proyecto no tiene sistema de salud; el contrato permitía daño *o* reinicio |
| Coherencia aero | El spoiler aplica fuerzas en su provider; el validador sólo aporta silueta | Evita doble drag/downforce y conserva el punto de aplicación |
| Engranajes Arcade | Bonus suave con exponentes y clamps | Se nota el overdrive/reducción sin romper la paridad ni desconectar ruedas |
| Preferencias | `user://settings.cfg` sección `[game_feel]` | Convive con `[physics]`; sin archivos nuevos |

---

## 4. Hallazgos y Observaciones

1. **Splash en sitios aleatorios (corregido):** `_ready()` emitía la ráfaga con el nodo aún en `(0,0,0)`; como `local_coords=false`, las partículas quedaban congeladas lejos del vehículo. Ahora `spawn()` posiciona y luego llama a `start()`. Hay test de regresión con padre rotado/desplazado.
2. **Doble drag aero (corregido):** `388/389/390` caían en la rama genérica de “bloque plano” del validador (`Cd≈1,05`), mientras el spoiler ya aplicaba su propio drag/downforce. Se detectó con el test de coherencia y se corrigió con autoridad única.
3. **Getters de `MultiMesh` en headless:** `get_instance_transform()`/`get_instance_color()` devuelven defaults con el renderizador dummy. Las marcas exponen `last_transform`/`last_color` para poder verificarlas sin GPU.
4. **`class_name` y `--check-only`:** los identificadores nuevos no están en la caché global hasta que el editor escanea. Los scripts que se auto-instancian usan `load("res://...")` (splash/wake/skid marks); el resto usa `preload` como ya hacía el proyecto.
5. **`powf()` no existe en GDScript:** se usa `pow()`.
6. **Indentación frágil al editar bloques largos:** dos ediciones en `arcade_drive_backend.gd` perdieron tabs; se detectó con `--check-only` y se corrigió antes de la suite.
7. **Curva de audio del derrape:** el volumen se interpola en dB (`move_toward`) y el player nunca se detiene; a `-80 dB` es inaudible y evita gestión de estado frágil.
8. **Paredes del oleaje:** las paredes quedan verticales a `y=0`; con amplitudes grandes puede verse una discontinuidad en el borde del volumen AREA. Aceptado para F3.

---

## 5. Lo Que Se Dejó De Lado (Backlog)

| Tema | Estado | Nota |
| :--- | :--- | :--- |
| Corriente orbital horizontal de la ola | ⏳ Pendiente | `current_at()` sólo devuelve `current_velocity` |
| `wave_noise` (`FastNoiseLite`) | ⏸ Reservado | Sustituido por dos senos para sincronía exacta |
| Drenaje de vida en agua peligrosa | ⏸ No aplica | No existe sistema de salud; se cubre con reinicio |
| Puerto `steer` personalizado para `402` | ⏳ Pendiente | El fuera de borda sigue respondiendo a `A/D` |
| Estela para otros bloques de propulsión | ⏳ Pendiente | Sólo `401/402` la generan |
| Decals reales (textura) | 🔁 Alternativa | Se eligió `MultiMesh` por coste y soporte headless |
| Audio de derrape con mezcla por rueda | ⏳ Pendiente | Hoy hay un único emisor 3D por vehículo |
| Ajustes de game feel en Sim | ⏳ Pendiente | Sólo Arcade los consume; se guardan para el próximo spawn |
| Sombreado/niebla bajo el agua | ⏳ Pendiente | Fuera del alcance de F4 |
| Wakes/foam con textura | ⏳ Pendiente | Partículas de quad sin textura |
| Panel de game feel ampliable | ⏳ Pendiente | 3 parámetros; sin presets ni reset a defaults |

---

## 6. Verificación

| Test | Comprobaciones | Resultado |
| :--- | :---: | :---: |
| `tests/physical/test_water_f2_drag.gd` | 28 | ✅ |
| `tests/physical/test_water_f3_waves.gd` | 32 | ✅ |
| `tests/physical/test_water_f4_presentation.gd` | 41 | ✅ |
| `tests/physical/test_arcade_a4_game_feel.gd` | 45 | ✅ |
| `tests/physical/test_water_volume.gd` (regresión F1) | — | ✅ |
| `tests/test_aerodynamics_and_fluids.gd` (regresión) | — | ✅ |
| `tests/physical/test_blocks_aero.gd` (regresión) | 20 | ✅ |
| `tests/physical/test_arcade_mode_trailmakers.gd` (regresión) | — | ✅ |
| `tests/physical/test_sim_vs_arcade_comparison.gd` (regresión) | — | ✅ |
| **Suite completa** (`tests/run_all_tests.ps1`) | 75 suites | ✅ `exit 0` |

Además: `--check-only` limpio en todos los scripts modificados y shader validado por Godot (7 uniforms con tipos correctos).

---

## 7. Cómo Probar Manualmente

1. **Agua F2:** en el editor de terreno (`F5`), colocar un volumen de agua, `[C]` hasta una corriente y conducir un bote sin acelerar → debe derivar.
2. **Agua F3:** `[O]` sobre un volumen y mirar la superficie; el vehículo debe oscilar/inclinarse con la ola.
3. **Agua F4:** entrar al agua desde una rampa → splash en el punto de contacto; con `401/402` sumergidos → estela y hélices girando.
4. **Agua peligrosa:** marcar `is_dangerous` en el perfil/JSON → HUD `⚠️ PELIGRO` y reinicio al spawn a los 1,5 s.
5. **Arcade A4:** menú principal → `🎛️ Game Feel`; derrapar en asfalto/tierra/barro → audio y marcas con color distinto.
6. **Engranajes:** comparar un vehículo Arcade con overdrive vs reducción; la punta y el par cambian suavemente sin perder tracción.

---

## 8. Riesgos y Notas de Integración

- **Balance del agua:** el `drag_quadratic` y el empuje base de Arquímedes pueden hacer que un coche de ruedas frene muy brusco al hundirse; los perfiles son editables por volumen.
- **Rendimiento del oleaje:** AREA subdivide hasta 64×64; BASIN usa su rejilla horneada. Con `waves_enabled=false` no hay coste extra.
- **Marcas de derrape:** el pool es compartido por vehículo (240 marcas); en flotas grandes el coste crece linealmente con vehículos derrapando.
- **Coherencia aero:** cambiar la autoridad de `388..390` altera el Cd global de vehículos que los monten; es intencionado, pero conviene revisar el balance en mapas existentes.
- **Persistencia:** los ajustes nuevos viven en la misma `settings.cfg`; un archivo antiguo carga defaults sin error.

---

## 9. Estado de Git

- Todos los cambios de la rama están en un único commit (`feat(water+arcade): …`).
- `main` no se ha modificado.
- No se han incluido cambios ajenos (addons/imports/ruido de fin de línea) en el commit.