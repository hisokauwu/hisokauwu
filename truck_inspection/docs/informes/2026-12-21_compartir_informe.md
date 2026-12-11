# Botón «COMPARTIR INFORME COMPLETO» en la prueba de rendimiento

Fecha: 21-12-2026 · Rama: `ccr-1eff2db8-f8t7ff`

## 1. Qué hay nuevo

El botón **COMPARTIR INFORME COMPLETO** está en dos sitios:

1. **En la pantalla de resultados**, al terminar la prueba, entre **COPIAR** y **CERRAR**.
2. **En el menú de pruebas** (Menú → PRUEBA DE RENDIMIENTO…). Aparece cuando ya hay algún informe guardado y comparte **el último TXT guardado**, aunque hayas cerrado el juego después de la prueba.

El botón **COPIAR** sigue igual.

## 2. Qué hace al pulsarlo

1. **Abre el archivo TXT guardado** (`Imágenes/TruckDrive/rendimiento_….txt`, o la carpeta interna del juego si no se pudo guardar ahí) y lee **todo** su contenido.
2. **Abre el menú de compartir de Android** con:
   - **el texto completo** del informe: para pegarlo directamente en **ChatGPT**, WhatsApp, Telegram, correo…;
   - **el propio archivo TXT** adjunto: para **guardarlo** en Drive o en Archivos, o enviarlo como archivo.
3. Tú eliges la app en el menú de Android.

Si algo falla, el botón cambia su texto y dice qué pasó. Por ejemplo: «NO HAY INFORME GUARDADO».

En el PC (no Android), el botón abre el TXT con el visor de textos del sistema.

## 3. Cómo funciona por dentro

- No hace falta ningún plugin nuevo, ni cambiar `export_presets.cfg` ni `project.godot`.
- Usa lo que ya trae Godot 4.5 para Android:
  - `AndroidRuntime` y `JavaClassWrapper`, para llamar a las funciones de Android desde el juego;
  - el `FileProvider` de Godot, que crea el enlace seguro al archivo.
- Envía un `Intent.ACTION_SEND` de tipo `text/plain`, con el texto (`EXTRA_TEXT`), el archivo (`EXTRA_STREAM`) y permiso de lectura para la app que elijas. Lo muestra con el selector de Android (`createChooser`).
- Si el enlace al archivo no se pudiera crear, comparte igualmente el texto completo.

## 4. Archivos modificados

| Archivo | Cambio |
|---|---|
| `scripts/world/phone_benchmark.gd` | botón en resultados; `share_report()` (lee el TXT y abre el menú de Android); `latest_report()` (último TXT guardado); texto del menú más corto («Al final: COPIAR o COMPARTIR») |
| `scripts/world/world_drive.gd` | opción «COMPARTIR INFORME COMPLETO» en el menú de pruebas |
| `scripts/world/swiss_world_test.gd` | test nuevo + captura del menú después de la prueba |

## 5. Pruebas

| Prueba | Resultado |
|---|---|
| worldtest | **94/94** ✅ (1 nueva) |
| drivetest | **199/199** ✅ |

El test nuevo comprueba:

- que el TXT se guarda y se vuelve a encontrar como el último informe, con el mismo contenido;
- que en los resultados están **COPIAR**, **COMPARTIR INFORME COMPLETO** (activo) y **CERRAR**;
- que el menú de pruebas tiene la opción;
- que sin archivo dice «NO HAY INFORME GUARDADO».

⚠️ **El menú de compartir de Android solo se puede ver en el teléfono.** Aquí no tengo Android: el código sigue la API de Godot 4.5.1, que he revisado en su código fuente, pero **no lo he podido probar en tu Infinix**. Si al pulsarlo no se abre el menú, dímelo y lo cambio.

## 6. Capturas (`docs/informes/capturas_2026-12-21_compartir/`)

- `01_menu_pruebas_con_compartir.jpg`: el menú de pruebas con la opción nueva.
- `02_resultados_copiar_y_compartir.jpg`: resultados con COPIAR, COMPARTIR INFORME COMPLETO y CERRAR.

## 7. APK

APK con el botón nuevo (CI correcto, run 48811262879): https://github.com/hisokauwu/hisokauwu/actions/runs/48811262879/artifacts/16535613906
