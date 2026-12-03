# RSD — Road Screw Drivers (Godot 4.6+)

Prototipo modular de ingeniería vehicular, tren motriz físico por micro-voxeles, factorías móviles y editor procedural de carreteras y terreno en **Godot 4**.

## Características Principales (Etapas 1–7)

- **Taller de Micro-Voxeles (`building/`):** Sistema espacial $3\times 3\times 3$ por bloque, herramientas **Extensor** y **Cincel**, modo **Espejo bilateral** (`[M]`), menú radial (`[R]`), historial **Undo/Redo** (`Alt+Z` / `Alt+Y`) y guardado de planos `.rsd` v2.
- **Tren Motriz Cinemático y Físico (`core/`):** Transmisiones con engranajes rectos y cónicos a 90°, reparto de par $T/N$, límites de fatiga y rotura mecánica, más cableado desacoplado de entradas y sensores (`InputBus`).
- **Túnel de Viento Virtual y Fluidos:** Precálculo aerodinámico ($C_d$, downforce $C_l$), estelas turbulentas y flotabilidad hidrostática.
- **Factorías Integradas en Vehículos (`factory/`):** Extractores minerales, cintas transportadoras con anclaje físico, hornos, prensas 2:1, silos y zonas de venta.
- **Editor de Terreno y Carreteras Desacoplado (`map_editor/`):** Conmutación limpia vía `ModeSwitchMenu` (`[F5]`), generador vial con inercia cinemática ($R_{min} \ge 25\text{m}$, peralte $\pm 8^\circ$), malla procedural anti Z-fighting, chunks $64\text{m}\times 64\text{m}$ con `FastNoiseLite`, terraplenes automáticos, empalmes **T/X**, vetas minerales y fricción diferenciada por superficie (`SurfaceMaterialDetector`).

## Flujo de Trabajo con Ramas (Git Flow)

- **`main`:** Rama estable con todas las suites automatizadas en verde.
- **`feature/*` / `fix/*`:** Ramas de desarrollo para nuevas mecánicas, fusionadas a `main` tras validación empírica.

## Pruebas Automatizadas

Ejecutar todas las suites headless del proyecto (41 suites):

```powershell
powershell -File tests/run_all_tests.ps1
```
