# Saved game, economy and ownership (phase B, 14 Dec 2026)

Code: `scripts/game/` (new) plus a small hook in `scripts/world/world_drive.gd`.
No physics, map, control, model or protected file was changed.

## What is saved

`user://savegame.cfg` (ConfigFile text). The settings (`settings.cfg`) and the control layout
(`controls_layout.cfg`) stay in their own files.

| Section | Content |
|---|---|
| `[meta]` | `version` (1), `created`, `saved`, `checksum` (SHA-256 of everything else) |
| `[economy]` | `balance` (int), `ledger` (last 100 operations with unique ids) |
| `[ownership]` | `items`: bought item ids (`id` or `id:variant`, e.g. `paint_cab:#c01010`) |
| `[truck]` | `setup`: slot -> [item id, variant] (the fitted parts) |
| `[position]` | `scene` ("world_drive") and `transform` of the truck |
| `[settings]` | (phase C) `limiter_on` (bool, default true) and `limiter_kmh` (40–180, default 120). A phase-B save without this section, or with values of the wrong type, loads with the defaults |

Phase C: the fitted engine, gearbox and retarder and the limiter are applied to the driving truck
when it is attached (`GameState.attach_truck`) and after every confirmed order
(`GameState.on_purchase` → `Powertrain.apply`). See `docs/POWERTRAIN.md`.

## Rules

- **50 000** only when **no** save file exists at all (`.cfg`, `.bak` and `.tmp` all missing).
  A loaded save keeps its balance, including after a game update.
- Normal economy only: there is no free mode and nothing is unlocked for free. Every part that
  is sold has a price. Only the stock parts and the "original" look of each part are free.
- `PurchaseOrder`: the parts are tried on a copy (preview). `confirm()` charges the total once
  (it checks the money first, the operation id is never charged twice), marks the parts as owned,
  fits them and saves. `cancel()` charges nothing and leaves the truck as it was. Parts that are
  already owned cost 0.
- Saved on exit (tree exit or window close), when Android sends the game to the background,
  after every purchase, and every 2 minutes (`GameState.AUTOSAVE_SECONDS`). The truck's place is
  noted every second while at least 3 wheels are on the ground.
- Safe writing: the new file is written to `.tmp` and read back, the good old file is copied to
  `.bak`, then `.tmp` is renamed over the save.
- Loading uses the main file. If it is damaged (bad syntax or a wrong checksum, e.g. a
  hand-edited balance), the `.bak` is used, then the `.tmp`. If **all** of them are damaged, the
  game is **not** reset: this session writes nothing, the files are left untouched, and the
  player sees a warning.
- A save from a newer version is read. Its unknown sections, keys and slots are written back
  unchanged, and its version number is never lowered.
- A fitted part that is unknown, in the wrong slot, incompatible or never bought (an edited
  save) is replaced by the stock part. The balance is not touched.
- The automated tests never touch the player's save: the world tests run without the game
  state unless `--save-path=` is given.

## Catalogue (`truck_catalog.gd`)

- Generic names only. The reference codes of the owner's specification are kept in
  `specs["ref"]` and never shown.
- Only the stock 4x2 chassis and the current cab are listed. Other chassis and cabs are a future
  update.
- Gear ratios: the 12-speed direct box uses the project's current values. The others are
  estimates (`estimated = true`).
- Phase B only **stores** engines and gearboxes. Nothing applies them to the physics yet
  (phase C).

## Tests

    godot --headless --path truck_inspection --script res://scripts/game/game_save_test.gd
    # restart in the real world: two runs on the same file
    godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --savetest=write --save-path=/abs/dir/savegame.cfg
    godot --headless --path truck_inspection --fixed-fps 60 res://scenes/world_drive.tscn -- --savetest=check --save-path=/abs/dir/savegame.cfg

The `--savetest=write` and `--savetest=check` runs must use the same file. Use an empty folder,
because `write` expects a new game.

## Phase D (15 Dec 2026)

The workshop (`docs/GARAGE.md`) uses this save as it is: no new section. Paint, livery, rims,
extras, interior and accessories are slots of `truck.setup`; bought colours and parts are in
`ownership`. After a load they are shown on the truck again (`GameState.apply_looks`).
