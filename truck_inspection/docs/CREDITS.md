# Credits and licence status

## 3D model of the driving truck (with the driver's cab) – licence known

This work is based on **"Scania Truck+Interior"**
(https://sketchfab.com/3d-models/scania-truckinterior-61fb8e301ea34f92a0b7e8bfc38ed7b4) by
**jsa201077** (https://sketchfab.com/unityjsa7) licensed under **CC-BY-4.0**
(http://creativecommons.org/licenses/by/4.0/). Title, author and licence as written in the original
file's metadata (`asset.extras`).

* Original file, unmodified: `source_originals/scania_truckinterior/scania_truckinterior.glb`
  (SHA-256 `03c40dce…94bbcb7`, not exported to the APK).
* Game copy: `assets/models/scania_interior/` – `scene.gltf`, `scene.bin`, `textures/` (the 8
  original images, byte-identical) and `license.txt` (credit + list of changes).
* Changes (CC BY asks to indicate them): regrouped by `tools/cabina/build_scania_interior.py` – the
  same triangles, UVs and images; the 4 wheels, the steering wheel and 11 interior parts are separate
  nodes; the interior parts and the steering wheel use non-metallic copies of the original materials
  (same texture, same UVs); headliner and floor (UVs collapsed to one point in the original) use
  plain colours. At run time the model is scaled (× 0.0746, tyre radius 0.52 m) and fitted to the
  physical wheels like the S730.
* The attribution is shown on screen in the driving scene (bottom centre).
* Trademark note: as below – "Scania" names and logos are trademarks of Scania CV AB.
* **Cab Textures V2** (2026-12-05, `assets/models/scania_interior/textures_v2/`, package kept as
  received in `source_originals/scania_cabin_textures_v2/`): the interior atlas is **derived from this
  model's atlas** (darker tint inside the interior UV islands only, 2.3 % of the pixels), so the
  CC BY credit above covers it; the instrument cluster, GPS screen and control-panel images are new
  artwork supplied by the project owner. Model changes for them (listed in `license.txt`): three
  dashboard panel meshes, steering-wheel pivot on the rim centre, wheel and column tilted 7° down.
  The original atlas is unchanged and still used by the exterior.

## 3D model of the driving truck until 2026-12-05 (now the backup) – licence known

This work is based on **"Scania S730 2-Axle 2016"**
(https://sketchfab.com/3d-models/scania-s730-2-axle-2016-891ee120d3734b439a9a5e63eaa10a4c) by
**Asadawut.Kaewma** (https://sketchfab.com/Asadawut.Kaewma) licensed under **CC-BY-4.0**
(http://creativecommons.org/licenses/by/4.0/).

* Files: `assets/models/scania_s730/` – `scene.gltf`, `scene.bin`, `textures/` and the original
  `license.txt`, byte-identical to the supplied ZIP (SHA-256 checked).
* Changes: none to the files. At run time the driving scene scales the model (× 1.2287, so its
  tyres have the 0.52 m radius of the physics), places it on the physical wheels and moves the
  four wheel nodes (steering, rolling, suspension). Materials are the model's own.
* The attribution is shown on screen in the driving scene (bottom centre).
* Trademark note: the CC BY licence covers the 3D model only. "Scania" and the Scania logos on the
  model are trademarks of Scania CV AB; the licence gives no right to them. Before any public or
  commercial release, check whether the badges have to be removed or permission obtained.

## 3D model of the inspection scene (and backup of the driving truck) – licence known

**"Tractor Unit" by vinish.dev** (https://vinish.dev/free-3d-models/), licensed under
**CC BY 4.0** (https://creativecommons.org/licenses/by/4.0/). Stored in the GLB's `asset.copyright`
and `asset.extras` fields, which are kept intact. The attribution is shown permanently in the scene
(bottom-left) and in the Info tab. Changes made for this project: none to the file; materials are
overridden at runtime in "Enhanced" mode (indicated in the UI).

This model is a generic tractor unit. It is **not** a Scania product, and nothing in this project
should present it as a Scania S 770. It is still used by the inspection scene and kept, hidden, in
the driving scene as the backup model (`VehicleConfig.visual_model = "tractor_unit"`).

## 3D building models of the master map (2026-12-05) – licence known

All three are licensed under **CC BY 4.0** (http://creativecommons.org/licenses/by/4.0/). The files
in `assets/models/buildings/` are byte-identical to the supplied ZIPs (SHA-256 checked); each folder
keeps a `creditos.txt` with the original credit line.

* **"Realistic building"** (https://skfb.ly/pEHYE) by **Katydid** – `realistic_building/`
  (SHA-256 `47f36e13…`). Used as `brick_mid`.
* **"Low-poly City Buildings"** (https://skfb.ly/oMrLu) by **smooth998** – `low_poly_city/`
  (SHA-256 `65bac40b…`). Each tower is used on its own (`tower_00…`).
* **"City_building"** (https://skfb.ly/pzGon) by **Blender Studio™** as stated in the supplied
  credit (the GLB metadata names BlenderMaster) – `city_building/` (SHA-256 `0e533cd5…`). Used as
  `brick_block`.
* Changes (made at load time by `scripts/world/master_sector/building_models.gd`, files untouched):
  scaled to metres, split into separate buildings (low-poly set), centred, ground floor at y = 0,
  the ground plate / slab posts / helper faces left out, "City_building" turned 180°, alpha
  blending changed to alpha scissor. Texture imports use VRAM compression (smaller APK).

## Textures – licence NOT supplied

| Set | Likely origin | Status |
|---|---|---|
| Metal055A, Metal059A, Fabric049, Fingerprints007 | Naming matches ambientCG (published as CC0) | **Unverified** – no licence/source file in the archive |
| rubber-tire-tread-block-pattern-black-matte | Unknown | **Unknown** |

## Audio – licence mostly NOT supplied

| File | Status |
|---|---|
| `Aceleración de motor diésel.wav` | Metadata: BigSoundBank.com, ref. 1147, **CC0 / WTFPL / Public domain** |
| All other 16 files | **No source or licence information** (only `Lavf59.8.100` encoder tags). The "… Truck 01–10" names look like one sound pack. |

**Before any public release**, obtain and store the licence for every texture and sound marked
unverified/unknown above, or replace them. Nothing was downloaded or added from outside.
