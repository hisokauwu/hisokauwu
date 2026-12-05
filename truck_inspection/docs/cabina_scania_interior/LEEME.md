# Cabina "Scania Truck+Interior": inspección y plantillas UV (fase 1)

Informe completo: `docs/informes/2026-12-05_Cabina_Scania_UV_fase1.md`.
Modelo original sin tocar (copia de seguridad): `source_originals/scania_truckinterior/scania_truckinterior.glb`.
Godot ignora esta carpeta (`docs/.gdignore`) y el APK no la incluye.

## Contenido

| Carpeta / archivo | Qué es | Tamaño |
|---|---|---|
| `identificacion_piezas_3d.png` | La cabina vista por cuatro lados, con cada pieza interior coloreada (la leyenda está abajo) | 1400×1640 |
| `plantillas_uv_4096/uv_<pieza>_4096.png` | **Plantilla UV real** de cada pieza, con fondo transparente y las islas en su posición exacta del atlas `New_Material01`, ampliado ×2 (4096 = atlas 2048 × 2) | 4096×4096 RGBA |
| `plantillas_uv_4096/uv_atlas_completo_interior_4096.png` | Todo el atlas: el interior en colores y el exterior/chasis en gris, con leyenda | 4096×4096 |
| `plantillas_uv_zoom/uv_<pieza>_zoom.png` | Ampliación de las islas de cada pieza sobre la textura original, con cuadrícula en píxeles del atlas 2048 | lado mayor 2048 |
| `sobre_textura_2048/uv_atlas_completo_interior_sobre_textura_2048.png` | Islas interiores dibujadas sobre la textura original, a su resolución nativa | 2048×2048 |
| `volante/volante_uv_original_envuelto_2048.png` | UV originales del volante (nodos 14 y 38) reducidas a 0..1: están en mosaico y **no sirven** para botones | 2048×2048 |
| `volante/volante_uv_propuesta_2048.png` | **Propuesta** de UV nuevas del volante (proyección plana, vista del conductor) con las zonas de los botones que ya están modelados. No se ha aplicado | 2048×2048 |
| `volante/volante_datos.json` | Centro, normal, radio (0.245 m) e inclinación (46.9°) del volante | |
| `cuadro_instrumentos/cuadro_instrumentos_plantilla_propuesta_2048x1024.png` | **Propuesta** de esfera del cuadro de instrumentos (la plantilla son los 2048×1024 de arriba; la franja de abajo es la leyenda). Amarillo = estático, azul = dinámico | 2048×1144 |
| `cuadro_instrumentos/cuadro_instrumentos_uv_quad_2048x1024.png` | Rejilla UV 0..1 del panel propuesto para el cuadro (0.32×0.16 m) | 2048×1024 RGBA |
| `pantalla_gps/pantalla_gps_plantilla_propuesta_1024x600.png` | **Propuesta** de la pantalla GPS (los 1024×600 de arriba; abajo, la leyenda). Se dibujará en tiempo real; no es una imagen fija | 1024×740 |
| `pantalla_gps/pantalla_gps_uv_quad_1024x600.png` | Rejilla UV 0..1 de la pantalla propuesta (0.26×0.152 m) | 1024×600 RGBA |
| `texturas_originales/` | Las 8 imágenes que lleva dentro el GLB, extraídas sin cambiar ningún byte | |
| `lista_materiales.json` | Los 13 materiales: alpha, color, metálico/rugosidad, texturas, nodos, triángulos y rango de UV | |
| `estadisticas_uv_interior.json` | Por pieza: triángulos, caja en el atlas, píxeles, área real, densidad y solapes | |

Las piezas tienen estos nombres en los archivos: `salpicadero`, `cuadro_instrumentos` (el capó o visera sobre el volante), `consola_central`, `puerta_conductor`, `puerta_acompanante`, `pilares_a_marco_parabrisas`, `pared_trasera`, `paneles_interiores_otros`, `asiento_conductor`, `asiento_acompanante` y `litera_y_estante`.

## Cómo pintar sobre una plantilla

1. Abre `texturas_originales/img6_New_Material01.png`, que mide 2048×2048.
2. Pon encima, como capa, `plantillas_uv_4096/uv_<pieza>_4096.png` reducida al 50 % (o trabaja todo a 4096 y reduce al final).
3. Pinta solo dentro de las islas de color y guarda el resultado a 2048×2048.
4. **Ojo:** muchas piezas comparten píxeles. Las dos puertas son la misma imagen, los dos asientos también, y el salpicadero se solapa con el capó del cuadro. Lo que pintes en una aparece también en las demás. Lo explica el informe, apartado 4.

## Materiales

| Material | Textura | Alpha | Nodos | Triángulos | UV |
|---|---|---|---|---|---|
| New_Material01 | img6 PNG 2048×2048 RGB | Opaco (clearcoat + specular) | 28, 30, 32, 34, 36 | 43 938 | 0..1: atlas de la cabina por fuera y por dentro, los asientos y el chasis |
| 0___Default | img0 JPEG 2048×2048 RGB (ruido oscuro repetible) | Opaco (specular) | 14, 38 | 7 019 | −41.8..41.7: mosaico. Es el volante y la columna |
| 2___Default | img7 PNG 128×128 paleta | Opaco | 40–66 | 146 086 | 0..1: ruedas, neumáticos y llantas |
| 3___Default | img1 PNG 256×256 | Opaco | 16 | 3 622 | Espejos exteriores |
| 4___Default | img2 PNG 256×128 | Opaco | 18 | 1 876 | Visera y barra de luces del techo |
| 5___Default | Sin textura (RGBA 0.016, 0.090, 0.129, 0.42) | BLEND | 20 | 216 | Parabrisas y ventanillas tintados |
| 6___Default | img3 PNG 256×512 | Opaco | 22 | 124 | Emblema de la calandra |
| 7___Default | img4 PNG 256×256 | Opaco | 24 | 594 | Piezas laterales de la cabina |
| 9___Default | img5 PNG 256×128 | Opaco | 26 | 837 | Pilotos del paragolpes (UV de 0 a 4.2, repetida) |
| Chrome | Sin textura (gris 0.36) | Opaco | 6 | 180 | Embellecedores |
| HL_Glass | Sin textura (0.196, alpha 0.47) | BLEND | 8 | 336 | Cristal de los faros |
| Material__01 / __02 | Sin textura (gris 0.75) | Opaco | 10 / 12 | 6 / 6 | Placas planas (¿matrículas?) |

Hay un solo sampler para todo: lineal, con mipmaps y repetición en U y V. El modelo solo tiene un juego de UV (TEXCOORD_0), es decir, no tiene UV2.
