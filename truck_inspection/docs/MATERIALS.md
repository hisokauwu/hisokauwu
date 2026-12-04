# Materials and textures

The scene has two material modes, switchable in the **Materials** tab:

* **Original (GLB)** – exactly the 63 materials imported from `tractor-unit.glb` (Godot's glTF importer, clearcoat included).
* **Enhanced PBR** – the default. Built at runtime by `scripts/material_library.gd`:
  originals are *duplicated* and tuned, or replaced by the resources in `materials/enhanced/`.
  The original GLB and its materials are never modified.

## Where the supplied textures went (and why)

A supplied texture is only used where the surface's UVs – or, for surfaces without UVs, a local
triplanar projection – make it fit. Checked with a UV analysis of every primitive (texel density,
UV ranges) and visually in the screenshots.

| Supplied set | Applied to | Mapping | Reasoning |
|---|---|---|---|
| **Fabric049** (folder `cuero`) | `Seat_Insert` (seat centre panels) | Surface UVs, `uv1_scale 0.25` (UVs are ≈ 9.75 units/m → ≈ 2.4 tiles/m, quilting squares ≈ 7 cm) | It is quilted fabric, not leather. The seat **bolsters** (`Seat`) keep the GLB's own leather texture. |
| **Metal055A** (folder `aluminio`) | `Alu` (fuel/air tanks) | Local triplanar, 1.5 tiles/m | Rough aluminium; `Alu` has no UVs. Its normal map is flat → not used. |
| **Metal059A 2K** | `Chrome` (bumper/cab trim, steering-wheel spokes) | Local triplanar, 1 tile/m | Polished metal; `Chrome` has no UVs. Visual change is small (texture is almost uniform). Normal map flat → not used. |
| **Rubber tread block pattern** (folder `caucho`) | `Tread_Drive` (rear drive-axle tread) | Surface UVs (u 0..8 around the tyre, v 0..1 across) | A block pattern suits a drive tyre. Front `Tread_Steer` keeps the GLB's rib (steer) pattern. ORM rebuilt with the real AO (the delivered ORM's R channel is blank). |
| **Fingerprints007** (folder `glaas`) | **not used** | – | It is a smudge overlay, not a glass material, and the glass has no UVs. Kept in `source_originals/`. It can be added later as a detail layer if wanted. |

No other textures were added: paint, plastic, glass base and most metals use the GLB's own materials.

## Per-category settings (Enhanced mode)

| Category | Materials | Settings |
|---|---|---|
| Paint | `Paint_Blue` | Original colour, metallic 0.35, roughness 0.32, clearcoat 1.0 / 0.08 |
| Rubber | `Tyre`, `Sidewall`, `Tread_Steer`, `Rubber`, `Seal`, `Wiper`, `Hose_Black` | metallic 0, roughness 0.75–0.92, specular 0.3–0.35 (tyres keep GLB textures, `Tread_Drive` uses the supplied set) |
| Metal | `Steel`, `Rim`, `Mirror`, `Lamp_Chrome`, `Chrome`, `Alu` | metallic 0.85–1, roughness 0.02–0.38 (`Chrome`/`Alu` with supplied textures) |
| Plastic | `Plastic`, `Trim`, `Skin`, `Grille`, `Mirror_Case` | metallic 0, roughness 0.45–0.7, specular 0.45–0.5 (GLB textures kept) |
| Leather | `Seat` | GLB leather texture, roughness 0.55, specular 0.45 |
| Fabric | `Seat_Insert` | Supplied Fabric049 |
| Glass | `Glass` (windshield + side windows), `Glass_Dark` (tinted) | `materials/enhanced/glass_clear.tres`: alpha blend, alpha 0.16, roughness 0.03, double-sided; `glass_dark.tres`: alpha 0.72. The GLB's glass (alpha 0.44) looked almost opaque from outside; the enhanced one shows the interior. |

Everything else (lights, lenses, screens, chassis parts, hoses…) keeps the original material.

## Android memory / performance

| | Originals | Used in the game |
|---|---|---|
| Supplied texture files | 19 files, 29.4 MB PNG/JPG, up to 2048², 16-bit normals | 10 files, 1.7 MB PNG, 64–512², 8-bit, AO/rough/metal packed into ORM |
| GPU format | – | VRAM compressed (ETC2/ASTC on Android, S3TC/BPTC on desktop) with mipmaps; normal maps imported as normal maps |
| GLB textures (21) | 256–1024² JPEG | VRAM compressed, mipmaps, max 1024 |

Derived textures are produced by `tools/prepare_textures.py` (resample + channel packing only, no
colour edits). Import options are written by `tools/configure_imports.py`.

Triplanar projection costs 3 texture fetches per map; it is only used on two small surfaces
(`Alu`, `Chrome`) with 512²/256² textures.

## Material inspection

Pick a material in the list (or *Prev / Next*): its surfaces pulse orange (an additive overlay pass,
`materials/enhanced/highlight_pass.gdshader`) and the panel shows nodes, surface and triangle counts,
whether it has UVs, metallic/roughness/alpha, textures and their resolution, projection and source.
*Focus camera* frames the selected surfaces.
