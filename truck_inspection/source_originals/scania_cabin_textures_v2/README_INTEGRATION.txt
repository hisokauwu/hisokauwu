SCANIA CABIN TEXTURE PACKAGE — V2

Files:
1. scania_interior_atlas_materials_2048.png
   - Derived from the model's original New_Material01 atlas.
   - Uses the supplied UV masks for the named interior parts.
   - Applies a restrained dark interior material tint while preserving source detail.
   - This is a visual material pass, not a complete dashboard/button UV painting.

2. scania_dashboard_controls_decal_2048x1024.png
   - A separate dashboard controls decal concept.
   - Must be mapped to an appropriate dashboard surface/mesh or adapted to the actual dashboard UVs.
   - It is NOT safe to assign blindly to the entire original atlas.

3. scania_instrument_cluster_texture_2048x1024.png
   - Visual instrument cluster layout.
   - Dynamic speed, RPM, gear, fuel, air pressure, temperature and warnings must be drawn by Godot.

4. scania_gps_screen_shell_1024x600.png
   - GPS screen shell only.
   - The actual map, truck position, route and navigation instructions must be rendered by the game.

IMPORTANT INTEGRATION NOTES:
- The provided report says the original model has one UV set (TEXCOORD_0).
- Dashboard and instrument hood overlap in UV space; both doors share pixels; both seats share pixels.
- The steering wheel original UVs are tiled and unsuitable for placing individual button artwork. The proposed new steering-wheel UV layout has not been applied to the model.
- The proposed instrument cluster and GPS UV quads are for new geometry and have not been applied.
- Therefore Claude must inspect the GLB, apply the atlas only to the matching original material, and create/UV-map separate screen/decal meshes before assigning the separate panel textures.
- Do not replace the source atlas permanently until the model has been checked in Godot.
- Buttons in these images are visual artwork only. Functional interaction must be implemented in Godot and connected to existing systems.
- Keep creator attribution for the model according to its CC BY license.
