PRUEBA VISUAL DEL MODELO 3D - GODOT 4

IMPORTANTE
Este proyecto es una escena de inspección del archivo tractor-unit.glb. El modelo es un camión genérico de Vinish.Dev, NO una reproducción confirmada de un Scania S 770 V8. No se ha alterado el GLB original.

ABRIR
1. Extrae toda la carpeta SCANIA_S770_TEST.
2. Abre Godot 4.3 o posterior.
3. Pulsa Importar y selecciona el archivo project.godot de esta carpeta.
4. Espera a que Godot importe models/tractor-unit.glb.
5. Ejecuta el proyecto con F6/F5 o el botón Play.
6. Arrastra con el ratón o el dedo para girar la cámara. Usa la rueda del ratón para acercar/alejar.

CONTENIDO
- models/tractor-unit.glb: modelo original recibido.
- audio/: sonidos recibidos en mejoras.zip, copiados sin modificar.
- textures/: selección de mapas PBR extraídos del ZIP. Son recursos candidatos; todavía no están asignados automáticamente al camión porque no se ha comprobado la correspondencia UV/material.
- Main.tscn: escena de inspección con suelo, iluminación y cámara.
- scripts/orbit_camera.gd: cámara orbital para ratón y pantalla táctil.

LIMITACIONES
- Esta no es todavía una escena de conducción ni un camión Scania auténtico.
- No se han sustituido materiales del GLB ni se ha afirmado que todas las texturas del ZIP encajen con sus UV.
- Los audios son fuentes de trabajo; antes de integrarlos al motor hay que escucharlos, clasificarlos y ajustar bucles/mezclas.
- Comprueba y conserva la licencia CC BY 4.0 del modelo original y las licencias individuales de los recursos del ZIP.

RENDIMIENTO
La escena usa el renderizador Mobile, pero no se ha ejecutado un benchmark en el Infinix GT30 Pro. El rendimiento debe comprobarse en el teléfono.
