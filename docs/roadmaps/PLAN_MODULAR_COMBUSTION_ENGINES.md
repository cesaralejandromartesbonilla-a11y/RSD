# 🔧 Plan de Arquitectura: Motores de Combustión Modulares por Partes y Síntesis Matemática de Audio

> **Estado:** Planificación aprobada pendiente de ejecución  
> **Rama:** `feature/blocks-engines-chains-hoses`  
> **Restricción Modular:** Todos los scripts nuevos $\le 300$ líneas, desacoplados por responsabilidad (`PartEnums`/`PartData`, `ModularEngineSolver`, `ModularEngineMeshBuilder`, `EngineAudioSynth`).

---

## 1. Catálogo de Piezas Modulares (`core/part_enums.gd` — Rango `370..374`)

| ID | Enum | Nombre | Función Física y Regla de Armazón |
| :--- | :--- | :--- | :--- |
| `370` | `PART_ENGINE_CRANKCASE` | **Base Cárter / Cigüeñal** | **Armazón cúbico con hueco pasante de lado a lado (Z)** para el eje motriz (`cell_size / 3.0`). Contiene muñequilla giratoria visible. Puede encadenarse en línea para motores multicilíndricos. |
| `371` | `PART_ENGINE_CYLINDER` | **Bloque Cilindro** | Se acopla sobre una cara del `CRANKCASE`. Incluye camisa con aletas y **pistón interno animado** sincronizado con la fase angular del cigüeñal. |
| `372` | `PART_ENGINE_HEAD` | **Culata / Cubierta** | Se coloca encima del `CYLINDER`. Contiene válvulas, bujía y puertos de admisión/escape. **Requisito obligatorio:** sin culata, el cilindro no sella compresión ni genera par. |
| `373` | `PART_ENGINE_EXHAUST` | **Colector / Escape** | Pieza auxiliar en puerto de culata. Modifica la resonancia y filtro paso-bajo del sintetizador de audio (escape libre vs silenciado). |
| `374` | `PART_ENGINE_FLYWHEEL` | **Volante de Inercia** | Pieza coaxial al cigüeñal. Incrementa la inercia rotacional (ralentí estable y respuesta progresiva de RPM). |

---

## 2. Arquitectura de Módulos (Separación Estricta)

```
VehicleGraph (PartConfig[])
   ├──► ModularEngineSolver (core/modular_engine_solver.gd)
   │       • Agrupa CRANKCASE conectados coaxialmente en EngineAssembly
   │       • Empareja pares CYLINDER + HEAD por normal desde el CRANKCASE
   │       • Clasifica disposición: SINGLE (1), INLINE (L2..L6), BOXER (180°), V_ANGLE (90°)
   │       • Calcula firing_order, phase_offsets[], torque_total, inertia_rate
   │       └──► PowertrainSolver (inyecta assemblies como fuentes de torque)
   │
   ├──► ModularEngineMeshBuilder (core/meshes/modular_engine_mesh_builder.gd)
   │       • Construye mallas detalladas para 370..374 (con hueco pasante en CRANKCASE)
   │       • Expone nodo "Piston" (para oscilación) y "CrankRotator" (para giro)
   │       └──► DriveController anima pistones según crank_angle + phase_offset
   │
   └──► EngineAudioSynth (audio/engine_audio_synth.gd)
           • AudioStreamPlayer3D + AudioStreamGenerator (síntesis PCM en tiempo real)
           • Entrada: rpm, throttle, cylinder_count, firing_phases[], has_muffler
           • Cero WAV comerciales: pulsos de combustión + armónicos + filtro de escape
```

---

## 3. Modelo Matemático del Sintetizador (`EngineAudioSynth`)

Para un motor de 4 tiempos con $N$ cilindros a $\text{RPM}$ actuales:
1. **Frecuencia de cigüeñal y de encendido:**
   $$f_{\text{crank}} = \frac{\text{RPM}}{60}, \qquad f_{\text{comb}} = f_{\text{crank}} \cdot \frac{N}{2}$$
2. **Tren de pulsos por cilindro:**
   Cada cilindro $i \in \{0, \dots, N-1\}$ tiene su ángulo de encendido $\phi_i \in [0, 4\pi)$ según la disposición (ej. `BOXER` o `V_ANGLE` generan cadencias asimétricas frente a `INLINE`). Cuando la fase $(\theta_{\text{crank}} - \phi_i) \bmod 4\pi$ cruza $0$, se dispara una envolvente de combustión (ataque rápido + decaimiento exponencial) que modula una onda fundamental + armónicos ($2\times, 3\times, 4\times$).
3. **Carga y Escape (`throttle` + `PART_ENGINE_EXHAUST`):**
   - `throttle` aumenta la amplitud de armónicos altos y el ruido de admisión filtrado.
   - `has_muffler` (si hay `PART_ENGINE_EXHAUST`) aplica un filtro paso-bajo más suave y grave; sin escape, deja pasar más armónicos agudos (escape libre).

---

## 4. Plan de Implementación Paso a Paso (Fases)

1. **Fase M1 — Catálogo y Mallas Modulares (`370..374`):**
   - Registrar `370..374` en `PartEnums` y `PartData`.
   - Crear `core/meshes/modular_engine_mesh_builder.gd` (cubo `CRANKCASE` con hueco pasante Z + `CYLINDER` con camisa/aletas/pistón + `HEAD` con culata/bujía + `EXHAUST` + `FLYWHEEL`).
   - **Gate M1:** Instanciación visual sin errores y verificación de que el eje pasante atraviesa `CRANKCASE`.
2. **Fase M2 — Ensamblador Lógico (`ModularEngineSolver`) + `PowertrainSolver`:**
   - Crear `core/modular_engine_solver.gd` para detectar `EngineAssembly`, contar cilindros completos (`CRANKCASE` + `CYLINDER` + `HEAD`), calcular par total, disposición y desfase de encendido.
   - Integrar con `PowertrainSolver` y `DriveController` (animación real de pistones con `crank_angle + phase_offset`).
   - **Gate M2:** Test físico empírico verificando que `CRANKCASE + CYLINDER` **sin `HEAD`** da `0 Nm`, y al añadir `HEAD` el vehículo arranca y sube rampa; comparación L1 vs L4.
3. **Fase M3 — Sintetizador Matemático (`EngineAudioSynth`):**
   - Crear `audio/engine_audio_synth.gd` con `AudioStreamGenerator` y conectarlo a `VehicleSpawner` / `DriveController`.
   - **Gate M3:** Test unitario/empírico verificando buffer PCM activo (RMS > 0) y variación de frecuencia/cadencia entre 1 cilindro y 4 cilindros a 800 vs 3200 RPM.
4. **Fase M4 — Integración en Taller (`BuildMode`) y Presets:**
   - Añadir categoría/pestaña o accesos en `BuildMode` para colocar las piezas `370..374` y guardar/cargar en `.rsd`.
   - **Gate M4:** Guardar y recargar vehículo con motor modular en `.rsd` + test de regresión completo.
