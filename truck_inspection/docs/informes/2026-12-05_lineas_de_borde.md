# Informe – Líneas de borde más cerca del borde (5 de diciembre de 2026)

Rama: `ccr-1eff2db8-f8t7ff`. Opción aprobada: **B**.

## 1. Qué cambió

Solo cambia el valor `shoulder` (arcén pintado fuera de la línea blanca) en `scripts/world/road_profile.gd`.

| Clase (carreteras) | Arcén fuera de la línea | Carril | Ancho asfaltado |
|---|---|---|---|
| Secundaria (Calle Industrial, Acceso Parador, Rotonda Este; en Valle Alto: Camino Los Álamos) | 1,25 → **0,40 m** | 3,50 → **4,35 m** | 9,5 m (sin cambio) |
| Rural (Calle Mayor, Camino del Río, Camino del Mirador) | 0,75 → **0,40 m** | 3,25 → **3,60 m** | 8,0 m (sin cambio) |
| Ruta Central | 2,5 m (sin cambio) | 3,65 m | 12,3 m |
| Autopista del Valle | 3,0 m (sin cambio) | 2 × 3,65 m | 21,8 m |

- La línea queda simétrica a ambos lados del eje.
- Entre la línea y el borde del asfalto quedan unos 0,34 m.

**Lo que no cambió:**
- Las líneas centrales siguen en el eje.
- No cambian el ancho de la carretera, la geometría, la colisión, el terreno, las alturas ni las cunetas.
- No se tocó la cámara ni la física del camión.

**Los datos de carril también se actualizan, no solo la pintura.** El ancho de carril sale del mismo perfil, así que se ajusta solo:
- la colocación del camión en su carril (recuperación tras vuelco, pruebas);
- las rodadas pintadas;
- las pruebas de carriles despejados.

**Curvas, pendientes, puentes y cruces.** La línea se pinta sobre la propia superficie de la carretera, así que no puede flotar, atravesar el asfalto ni desaparecer. En la boca de los cruces sigue cortándose, igual que antes, para dejar entrar a los vehículos que giran.

## 2. Pruebas (en el contenedor)

| Suite | Resultado |
|---|---|
| WORLDTEST | **114/114 OK** (113 + 1 nueva) |
| DRIVETEST | **150/150 OK** |
| VIEWTEST | **79/79 OK** |
| Capturas | 6/6 OK |

**Cambios en las pruebas**
- **Rango de ancho de carril:** pasa de 3,2–3,75 m a **3,2–4,35 m**, como aprobaste.
- **Comprobación nueva:**
  - los anchos asfaltados siguen siendo 21,8 / 12,3 / 9,5 / 8,0 m;
  - la línea queda a 0,40 m del borde en secundarias y rurales;
  - la Ruta Central y la autopista conservan sus arcenes de 2,5 m y 3 m.

  Si algo cambiara el ancho por error, esta prueba fallaría.
- **Recorridos:** las 6 rutas automáticas recorren todas las carreteras (curvas, pendientes, 10 puentes, 5 túneles y todos los cruces) en el carril nuevo. Resultado: desvío máximo de 0,42 m en carretera (límite 0,45 m), 0 ruedas en el aire y 0 contactos.
- **Superficie y bordes:** la colisión bajo todo el asfalto, los carriles despejados y los bordes sin escalones siguen en OK.

## 3. Capturas

En `docs/screenshots/lineas_borde_2026-12-05/`:

| Captura | Lugar |
|---|---|
| `g10_industrial.jpg` | Calle Industrial, recta: el mismo sitio que tu captura |
| `g11_hairpins.jpg` | Curvas del Mirador |
| `g12_viewpoint.jpg` | Llegada al mirador |
| `g13_river_bridge.jpg` | Bajada hacia el puente del río |
| `g02_truck_stop_entry.jpg` | Acceso Parador |
| `g03_village.jpg` | Calle Mayor |

## 4. Problemas pendientes

- Los carriles de las secundarias miden ahora 4,35 m: es más ancho de lo normal en una carretera real. Es la consecuencia aceptada de mantener el ancho y el eje.
- **No he medido el rendimiento en el Infinix GT30 Pro.** Este cambio no añade geometría: solo mueve líneas pintadas.
- La cámara y el zoom con dos dedos siguen pendientes de tu autorización para tocar `driving_camera.gd`.

## 5. Mensaje listo para copiar en Claude

> He probado el APK: las líneas de borde [están bien / tienen este problema: ___]. Autorizo modificar `driving_camera.gd` para la cámara cercana y el zoom con dos dedos.
