# Revisión del plano: remolque de comida rápida (1 operador)

Fecha: 21-12-2026

## Qué se hizo

1. Se revisó el plano original (`plano_original.jpg`): medidas, distribución interior, peso y seguridad.
2. Se dibujó un **plano corregido a escala real** (`plano_corregido.png`) con:
   - vista lateral del lado de atención,
   - corte transversal con el reparto del ancho interior,
   - planta con la distribución corregida,
   - lista de errores del original,
   - tabla de peso estimado y recomendaciones de estructura.
3. El plano se genera con un script (`plano_corregido.py` → `plano_corregido.svg` → `.png`).
   Si cambias una medida en el script, el dibujo se actualiza solo.

## Medidas: qué estaba bien

- Caja exterior 2.00 × 1.25 × 1.90 m.
- Bajo de la caja a 0.35 m del suelo → alto total 2.25 m (0.35 + 1.90). Cuadra.
- Lanza 0.80 m → largo total 2.80 m (0.80 + 2.00). Cuadra.
- Ventana de 1.40 m de largo en un costado de 2.00 m. Cabe.
- Puerta de 0.65 m de ancho, repisa exterior, 4 estabilizadores. Correcto.

## Errores encontrados

| # | En el plano original | Problema | Corrección |
|---|---|---|---|
| 1 | Cocción 0.40 + pasillo 0.45 + mesón 0.45 | Suma 1.30 m, más que la caja (1.25 m). El interior útil es ≈ 1.18 m | Mesón 0.45 + pasillo 0.53 + repisa mural 0.20 = 1.18 m |
| 2 | Pasillo 0.45 m | Muy angosto para trabajar (mínimo 0.50–0.60 m) | 0.53 m a la cadera, 0.73 m a nivel del piso |
| 3 | Mesón "2.00 × 0.45 m" (afuera) y "1.00 m" (adentro) | Se contradice; 2.00 m es el largo exterior | Mesón de 1.93 m útil: pase, despacho 1.35 m y lavamanos |
| 4 | "Puerta trasera" | En la vista 3D está adelante, junto a la lanza | Puerta en la pared trasera |
| 5 | "Altura interior 1.90 m" | 1.90 m es la caja exterior | Interior ≈ 1.80 m (piso y techo de 5 cm) |
| 6 | Ventana 0.85 m de alto, alféizar a 0.98 m | La cota vertical dice 1.40 m, y la ventana queda pegada al techo | Ventana 1.40 × 0.75 m, alféizar a 0.95 m, dintel de 0.15 m |
| 7 | Cilindro de gas dentro de la cabina, en el piso | El gas licuado pesa más que el aire y se acumula abajo | Caja de gas ventilada sobre la lanza, afuera |
| 8 | No aparecen | Campana/extractor, extintor, pasos de rueda | Agregados al plano |
| 9 | "145 kg vacío / 220–240 kg cargado" | Irreal con chasis y jaula de acero | ≈ 205 kg vacío, ≈ 370 kg cargado |

## Distribución corregida (planta)

- **Adelante (pared de la lanza):** plancha y freidora, 0.50 m de fondo, bajo campana con extractor.
  Así quedan lejos de la puerta y del cliente, y el gas llega por una línea corta desde la lanza.
- **Lado de atención (bajo la ventana):** mesón continuo de 0.45 m de fondo: pase junto a la cocina,
  despacho y armado (1.35 m), y el lavamanos al fondo, junto a la puerta. El frigobar va bajo el
  mesón, delante del eje, para no chocar con el paso de rueda.
- **Pared posterior:** solo una repisa mural de 0.20 m sobre 1.00 m de altura, para dejar el pasillo libre.
- **Atrás:** puerta 0.65 × 1.75 m, con el extintor junto a la salida.
- **Eje:** centro a 1.20 m del frente de la caja (60 % del largo).

## Estructura recomendada

- Eje de torsión con capacidad ≥ 500 kg.
- Largueros 50×30×2.0 mm, lanza 60×40×2.0 mm, travesaños cada 0.50 m como máximo.
- Peso en la lanza: 7–10 % del total. El agua y el frigobar van cerca del eje; el gas y la cocina, adelante.
- Una jaula de aluminio 25×25×1.5 ahorra unos 15–20 kg frente al acero.

## Importante: la moto

Con unos 370 kg cargado y 2.25 m de alto, este remolque supera lo que la mayoría de las motos puede
remolcar con seguridad. Revisa el manual de tu moto y la ley de tránsito de tu país. Si no lo
permiten, remólcalo con auto o cuatrimoto, o haz un carro bastante más chico y liviano.

Los pesos son estimaciones a partir de los perfiles del plano. Conviene que un soldador o
fabricante de remolques los confirme antes de construir.

## Archivos

- `plano_corregido.png`: plano corregido (1800 × 2610 px).
- `plano_corregido.svg`: el mismo plano en vectores (se puede ampliar sin perder calidad).
- `plano_corregido.py`: script que genera el plano.
- `plano_original.jpg`: tu plano original, como referencia.
