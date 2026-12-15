# Workshop (garage), money on screen and truck looks (phase D, 15 Dec 2026)

## Where it is

- **Money on screen**: `scripts/game/money_hud.gd` (`MoneyHud`). Top centre, under the clock,
  clear of every driving control (tested). It reads `GameState.economy.balance` every frame and
  never shows a number of its own: `$ 50 000` on a brand-new game, the saved balance after a load,
  the new balance right after a purchase (also while the game is paused).
- **Workshop**: (phase E) only in the truck workshop's hall near Lüen, with the truck parked over
  the inspection pit or in the flat service bay: the **ABRIR TALLER** button at the top of the
  screen (`WorkshopBay`, see `docs/WORLD.md` → Truck workshop). It is no longer in the pause menu.
  World scene with a saved game only. `scripts/game/garage_ui.gd` (`GarageUi`). The game stays
  paused; EXIT (or Android back) closes it and the truck is driven on from where it stands. While it is open the world behind it is not drawn
  (`Viewport.disable_3d`), so it costs only the small preview.
- **3D preview**: `scripts/game/garage_preview.gd` (`GaragePreview`). A truck of its own
  (`TruckModel.build`, the same model and fit as the driving truck) in a `SubViewport` with its own
  world. Drag to turn round the truck, pinch / wheel / − + to zoom, views 3/4, FRONT, SIDE, REAR,
  TOP, CAB (from the passenger's place). Built when the workshop opens, freed when it closes.
- **Looks on the model**: `scripts/game/truck_looks.gd` (`TruckLooks`) and
  `scripts/game/truck_accessories.gd` (`TruckAccessories`), shader
  `materials/garage/truck_paint.gdshader`. Used by the preview and by `GameState.apply_looks()`
  (driving truck: at start, after each purchase, after a load).

Nothing of the truck model, `truck_model.gd`, the physics, the camera, the controls or the CI
files was changed. A changed part gets a material override of its own; the original override is
kept on the node and put back for "original".

## Categories (only what the catalogue has and the model can show)

| Category | Catalogue slots | What changes |
|---|---|---|
| Engines | `engine` (10) | hp, N·m, family; compatibility with the chosen gearbox |
| Gearboxes | `gearbox` (4) | gears, first → last ratio, every ratio, max N·m, retarder built in |
| Retarder | `retarder` | refused with the 12-speed direct (it has one built in) |
| Cab paint | `paint_cab`, `skin` | 12 colours + original; stripes (4 colours), flames (2) |
| Chassis paint | `paint_chassis` | frame, fenders, fifth wheel (dark parts of the chassis mesh) |
| Wheels | `paint_rims` | the rim surfaces of the 4 wheels (not the tyres) |
| Interior | `int_dashboard`, `int_seats`, `int_trim`, `int_wheel`, `int_screens`, `int_cab_light` | INT_* parts, steering wheel, the V2 screens (only offered with the V2 cab), cab light colour |
| Accessories | 10 accessory slots | procedural parts on fixed mounts (light bar, spoiler, beacon, horns, spot lights, bull bar, side skirts, LED markers, mudflaps, exhaust stacks) |
| More parts | `grille_finish`, `lower_grille`, `visor`, `window_tint`, `headlight_tone`, `chassis`, `cabin` | grille / lower grille finish, visor colour, window tint, headlamp glass and beam colour; chassis 4x2 and high cab shown as the only ones (stock) |

Model parts used (node names of "Scania Truck+Interior"): cab `Exterior_28/30/32`, chassis
`Exterior_34`, bumper / lower grille `Exterior_36`, visor `Exterior_18`, windows `Exterior_20`,
headlamp glass `Exterior_8`, wheels `WHEEL_*` (rim surfaces: radius < 5 model units), interior
`INT_*`, `VolanteCabina`, `PANEL_gps`, `PANEL_cuadro`, `CabFillLight`. The grille and its badge
keep their own look under the paint (zone `GRILLE_MIN..MAX`).

## Purchase

Every change goes on a `PurchaseOrder` (phase B). The bottom bar shows the balance, the price of
the changes and the balance after. **BUY AND FIT** (or **FIT (FREE)** when everything is owned)
opens a confirmation with each change and its price, the balance now, the total and the balance
after; **CONFIRM** charges once (`Economy` refuses the same order id twice), adds the parts to
`Ownership`, fits them to the driving truck (powertrain + looks) and saves. With too little money
CONFIRM is disabled and an order confirmed anyway returns `INSUFFICIENT_FUNDS` with nothing
changed. Incompatible engine / gearbox / retarder choices are refused when picked (with the
reason on the row and in the message bar) and again by `PurchaseOrder.confirm`. EXIT and back
cancel: nothing charged, nothing changed.

## Save

No new save data: the setup, ownership and balance of phase B already hold every slot. After a
restart `GameState.attach_truck` → `apply_to_truck` → `apply_looks` puts them back on the truck.

## Tests

- `world_drive.tscn -- --garagetest=<shots dir> --save-path=<abs>/savegame.cfg` (with a display;
  `xvfb-run` on a server): 77 checks, `GARAGETEST: PASS|FAIL`. Money on screen, new game 50 000,
  every category, prices, compatibility, preview vs driving truck, cancel, not enough money,
  charge once, owned parts free, Android back, screenshots.
- The world restart test (`--savetest=write` then `--savetest=check`) also checks the looks and
  the money on screen after the restart.

## Limits

- The model's own texture has the maker's name on the grille badge, in the atlas (unchanged, as
  before phase D).
- Only one cab and one chassis exist; other cabs, chassis and multi-axle versions are not offered.
- Paint keeps the shading of the model's texture: very dark colours look less glossy than the
  original metallic white.
