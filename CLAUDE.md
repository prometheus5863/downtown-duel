# Haldwani: Worlds of Karma — project notes for Claude Code

Working title. A separate game from **Downtown Duel** (the first itch.io page; this repo up to `cfcd74a`): keep its builds
(`export/downtown-duel-web.zip`, `export/windows/`) and its save folder (`Arena Proto`) untouched.

Godot **4.7.2**, GDScript, **two renderers**: Forward+ on desktop, Compatibility on web/phones (must stay exportable to Web).
Open-world creature RPG on the real terrain of Haldwani (22 zones, 14 towns) with ~270 simulated people; lock-on combat, desktop + touch controls.

## Layout
- `scenes/arena.tscn` — **GENERATED** by `tools/gen_world.py`. Do not hand-edit; change the generator and re-run:
  `python tools/gen_world.py .`
- `scenes/player.tscn` — player (CharacterBody3D, CamPivot → SpringArm3D → Camera3D, MeleeHitbox). `wardrobe` /
  `wardrobe_tex` list every head/hair/outfit glTF and texture that armor looks use (keeps them export deps).
- `scripts/player.gd` — movement, lock-on, attacks, hit-stop, anims; `rotate_camera` / `zoom_camera` pass on to the camera rig
- `scripts/follow_cam.gd` — the gameplay camera (`player.rig`), see "Camera"
- `scripts/enemy.gd` — monster brain + damage. Origin on the floor; `height`/`radius` size the collider;
  animations found by clip name (IDLE/WALK/HIT/DEATH/REACT lists)
- `scripts/hud.gd` — HP bar, cooldowns, zone banners (ZONES must match gen_world.py), spawns touch controls
- `scripts/touch_controls.gd` — joystick / camera drag / TouchScreenButtons, mobile graphics preset
- `scripts/intro_camera.gd` — Catmull-Rom flyover; `scripts/projectile.gd` — Ember
- `scripts/avatar.gd` — moves skinned parts (head, hair, outfit pieces) onto the UAL rig's Skeleton3D; restyles outfit
  materials (texture swap / tint / metal) and hair colour. Used by player.gd (`refresh_look`) and npc.gd.
- `scripts/chest.gd` (one-time loot, talk_* protocol), `scripts/minimap.gd` (reads the "road" group + HUD ZONES)

## Conventions & gotchas
- Godot strips `_Loop` from glTF clip names on import (`Idle_Loop` → `Idle`).
- Quaternius models face +Z; the player moves along -Z (model rotated PI).
- Asset packs (all CC0, Quaternius) live in `assets/`. Only glTF is imported — FBX/OBJ/Blends folders carry `.gdignore`.
- glTFs reference textures by bare filename: textures must sit next to the .gltf (copied from each pack's Textures/).
- Characters: `assets/characters` (Universal Base Characters, Superhero bodies) + `assets/outfits` (Modular Character
  Outfits – Fantasy, Standard = Peasant + Ranger only, cut for the *Regular* body). All share the UAL 65-bone skeleton.
  Outfits replace the body, so only `*_Head.gltf` (made by `tools/cut_head.py` from `*_FullBody.gltf`) is worn.
  The FullBody .gltf files are git-ignored: re-running cut_head.py needs the pack zip extracted into assets/characters.
  Hair/eyebrow textures are greyscale — avatar.gd tints MI_Hair_* materials. `T_Ranger_Plate_BaseColor.png` is
  generated (`tools/make_armor_tex.py`); `tools/shrink_textures.py` downscales source PNGs to 1024 px.
- Asset whitelist: `.gitignore` lists only used assets — run `python tools/used_assets.py . --write` after world changes.
- Texture imports capped at 1024 px (`process/size_limit`) to keep the web build ~62 MB.
- Web export preset "Web": scenes filter + `include_filter="scripts/*.gd, data/*.json"` (preloaded scripts and
  JSON read at runtime aren't detected as deps).
- Input actions: move_*, lock_on, attack_strike (J/LMB), attack_ember (K/RMB), dodge (Space), interact (F), cam_left/right (Q/E).
- HUD `ZONES` must match the zone centres in gen_world.py (incl. the 4 diagonal districts).
- No `class_name` globals; scripts are preloaded.

## Graphics, buildings, animation
- `scripts/graphics.gd` (group "graphics"): quality tiers per renderer, `cycle()` / `set_tier()` / `changed`; stored in
  `user://graphics.cfg`. Tests and tools set the static `forced_tier`. Compatibility gets its own tonemap and flat ambient.
- `scripts/rt_reflections.gd`: ray-traced reflections (CompositorEffect, raytracing pipeline). Godot 4.7.2 quirks it works around:
  hit shaders read zeros from buffers/textures (all lookups are in the raygen shader; the payload only says what was hit), and
  `blas_create` rejects indexed geometry in RELEASE builds (geometry is un-indexed). Always run the exported exe after touching it.
  "OpTypeAccelerationStructureKHR is not supported yet" in the log is harmless. New static meshes added at runtime aren't reflected.
- `scripts/surface_fx.gd` upgrades shared imported materials by name (emissive windows, skin/creature SSS, leaf backlight).
- Ground is one plane painted by `assets/generated/splat.png` (written by gen_world.py; `road()`, `plane()`, `paint_*`).
  `assets/generated/detail.png` / `cobble.png` come from `tools/make_noise_tex.py`.
- Buildings: `building()` / `house()` / `sci_hall()` in gen_world.py → `interior.gd` (group "interior", `contains(p)`),
  `door.gd` (group "door"). New decoration uses the `deco` random stream; the main stream must not shift (save paths).
  Water shores collide on layer 3 (mask 4) only, so the camera ignores them.
- `scripts/hero_anim.gd`: the hero's AnimationTree. Use `act(clip, speed, moving)`, `use(tool)`, `roll`, `die`, `revive`;
  don't call the AnimationPlayer directly. The body snaps to its facing; only the model turns smoothly.
- Looks/perf check: `SHOTDIR=<dir> TIER=3 VIEWS=plaza,lake godot --path . -s tools/shots.gd [--rendering-method gl_compatibility]`.
  Don't start several windowed runs at once when reading fps.

## Camera
- `player.rig` (follow_cam.gd) drives CamPivot (yaw) and SpringArm3D (pitch, wanted distance = `spring_length`) every rendered
  frame. SpringArm3D's own collision is off; don't turn it on (it treats creatures as walls). Use `rig.shake()`, `look()`,
  `recentre()`, `snap()` after teleports over < 3 m (longer jumps snap by themselves).
- Only world geometry blocks it: characters and single-shape colliders narrower than 1.1 m are skipped, characters in the way
  are dithered (`_see_through`; `GeometryInstance3D.transparency` does nothing in Compatibility, don't use it).
- `physics_interpolation` is on in the project but off at the root; creatures opt in (enemy.gd), the hero's model is
  interpolated by the rig. Call `reset_physics_interpolation()` after teleporting a creature.
- Companions stand beside the player as seen by the camera (`companion.gd` SLOTS), never behind them.
- `CROWD=1` with tools/shots.gd puts creatures in the camera's way. Options live in `user://camera.cfg`.

## Combat model
- Player: `hp`, `take_damage(amount, dir) -> bool` (false when dodged / i-frames), signals hp_changed/hurt/dodged/died.
- Enemy states: idle, walk, chase, windup, lunge, recover, return. `aggressive=false` → only fights once `_provoked`.
  MAX_ATTACKERS = 2 attack tokens (boss exempt). Zone temperament set in gen_world.py `ZONE_HOSTILE`.

## RPG layer
- Player progression lives on player.gd: level/xp/coins/gear/owned/route/followers; `reward(xp, coins, kind)`,
  `buy(id)`, `equip(id)`, `spend(n)`, `add_follower(e)`, stat getters strike_power()/ember_power()/defense().
- Items: scripts/items.gd `DB` (slot weapon/armor/charm; keys atk/def/ember/speed/dodge_cd).
- Dialogue protocol (enemy.gd → menus.gd): talk_begin() / talk_choose(option) / talk_end(result) returning
  {title, text, options, end}. Results: fight | spared | friend | leave. Anything in group "interactable" with
  can_interact(); NPCs implement open_shop().
- Friends: `friend=true`, removed from "enemy" group, collision_layer=2 (projectiles/melee/player ignore them).
- Mouse attacks are handled in code only while the mouse is captured (input map has keys only) so GUI clicks and
  touch→mouse emulation never trigger attacks. `pointing/emulate_mouse_from_touch=true` (needed for menu buttons on phones).
- project.godot input entries are hand-edited sometimes: InputEvent objects contain nested parens (Vector2(...)) — never
  strip them with a naive regex.

## Roadmap
The game is being grown into an open-world creature RPG: spec `docs/FABLE_BRIEF.md`, per-milestone plan
`docs/PLAN.md`, trade-network proposal `docs/SUPPLY_CHAIN.md`, status + decisions `docs/PROGRESS.md` (update it every milestone). M0-M3, the presentation and realism passes and the living world are done.
Separate, unrelated: Merkur-targeted slot prototype + RTP simulation (casino studio lead).

## Creatures & party (M1)
- Data: `data/creatures.json` (species id = `"Blob/GreenBlob"`, from the model path), `data/moves.json`,
  `data/elements.json`, loaded via `scripts/data.gd`. New monster models → `python tools/sync_creatures.py .`
- `enemy.gd` is every creature. `take_damage(amount, dir, source, element)` (element wheel applied there).
  `_current_foe()` = companion it's angry at, else the player. Befriended: `adopt(player, record, origin)` →
  `friend`, `brain` = `companion.gd`, `record` = save record; `exhausted` at 0 HP instead of dying.
- Player: `party` (nodes, max 3), `storage` (records), `party_command`, `befriend/deposit/withdraw/rest`.
  `scripts/creature_factory.gd` spawns a companion from a record. `scripts/ledger.gd` + menus.gd = storage UI.
- Projectiles never hit the player or friends (`body.is_in_group("player")` / `friend`).
- Runtime-added input actions: `scripts/input_setup.gd` (cmd_attack/follow/hold/return = 1-4).

## Treats, bond, Alphas (M2)
- `data/treats.json` (tier, flavour, bond, price), `data/alphas.json` (zone → species, name, drop, optional pos/hp;
  the generator places them and asserts all are placed), `data/materials.json`. Species `flavour` in creatures.json.
- enemy.gd: `bond` (0-100, JOIN_BOND 60), `treat_bond(id)`, `is_alpha` / `alpha_drop` / `_phase2`, `lustre`
  (`set_lustre`, hash of scene path % 200). Tinted materials are cleared in NOTIFICATION_PREDELETE (else the
  renderer logs "material is null" at teardown — same trap as avatar.gd).
- Player `inventory` (id → int; JSON loads floats, Game.apply casts back), `add_item/remove_item/item_count`.
- Shops sell treats when their `stock` includes "treat".

## Gathering & mining (M3)
- `data/blocks.json`, `data/tools.json`, `data/resources.json` (all have a `_doc` key: iterate with `Data.rows()`).
- `scripts/mine.gd`: GridMap hill, `generate()` deterministic per `seed_value`, `hit(cell, tier)`, `place(cell, id)`,
  `diff` saved in `world.mines[mine_id]`. Node origin = hill corner; `cell_center()` / `world_to_cell()`.
- `scripts/resource_field.gd`: MultiMesh field, `nearest()`, `hit(i, tool_kind, tier)`, `available()`, respawn.
- Player: `best_tool(kind)`, `tool_target()` (camera-centre ray for blocks, nearest node in front otherwise),
  `use_tool()`, `place_block()`. Companion "work" order uses creature `skills` + `work_tier()`.
- Generator: `field(parent, kind, pts)` + `cluster()`; the Mine node lists block textures in blocks.json order.

## Menus & presentation
- `scripts/ui_style.gd`: shared look (panel/card boxes, buttons with key chips, chips, stat rows with deltas, bars,
  icon tiles, slide_in). Use it for any new UI so menus stay consistent.
- `scripts/menus.gd`: talk / shop / ledger panel. Keeps `_buttons` (option buttons, text includes the label),
  `_choose(option)`, `_buy_treat/_buy_tool/_buy`, `_select(i)` + `_buy_selected()` for shops, `_text`.
  `cam` = `scripts/talk_cam.gd` (focus / close_up / relax / release). Creatures react via `enemy.react_affection()`.
- `scripts/preview_3d.gd`: SubViewport turntable (`show_look(armor_id)` for the hero, `show_model(scene, height)`).
- `scripts/character_menu.gd` (child of the HUD, process ALWAYS, pauses the tree; action `character_menu` = C).
- `scripts/controls_menu.gd`: controls screen (H / ?; pauses) + a once-per-save welcome card (Game flag `seen_controls`).
  There is no always-on hint line any more: add new controls to its KEYS / TOUCH tables.
- `scripts/fancy_bar.gd`: every bar (glossy fill, damage trail, low pulse, optional "a / b" text); `UI.bar()` returns one.
  `scripts/ability_pill.gd`: HUD cooldown pills (read `player.cooldowns` via a callable).
- Player helpers for UI: `look_for(armor_id)`, `stats_with({slot: id})`, `icon_for(name)` (`ui_icons` on player.tscn).
- Phones: `touch_controls.gd` sets root `content_scale_factor` (`ui_scale_for()`), so the canvas can be ~480 design px
  tall. Menus check `menus.compact()` (< 600 tall) for the phone layouts; touch pads scale by height / 720.
  Check phone layouts with `--resolution 844x390` and `HUD.force_touch = true` before the arena enters the tree.
- itch.io: `python tools/make_itch_zip.py .` after the Web export; settings + page text in `docs/ITCH.md`.

## Living world (docs/WORLD.md)
- `scripts/sim/sim.gd`: the simulation, no nodes; state is the plain dict `s`. One `step()` = harvest, eat, prices, trade, life,
  homes, stories, nature. **All chance goes through the hash of seed, month and person**, never `randf()`: the shadow world
  ("if you had never come") must roll the same dice. `minds.gd` = traits and the logit `choose()`; `homes.gd` = households and things.
- `scripts/world_state.gd` (`Game.world`, group "world_state"): runs the sim (one month per 45 s, spread over frames) and its shadow,
  markets (`buy`, `sell`, `haggle`, `close_deal`), dimensions (`hop_to`, `hop_dim`, `hop_ahead`), saved in `d.world.living`.
- `data/history.json` is generated by `tools/build_history.gd` (1834-2026, about 100 s). Rebuild it after any change to sim rules, person
  fields, `goods/people/assets/world.json`; check that 2026 is still the Age of Circuits with ~270 people.
- `residents.gd` / `citizen.gd` (people in the streets, 12 at most, 7 on web), `yards.gd` / `yard.gd` / `hut.gd` (family homes),
  `trade_menu.gd` (market panel), `atlas_menu.gd` (M). News records are `{m, t (text), k (kind), town}`.
- Terrain: `tools/geo/` + `tools/terrain.py` → `tools/outer_world.py` (exec'd by gen_world.py, shares its globals: use full paths, names
  like `FR` are reused). `since(age, fn)` marks buildings that don't exist before an age (`eras` in world.json).
- After the generator writes PNGs run `godot --headless --path . --import`, or the painted ground is stale.
- No Google map imagery, ever (terms). Copernicus and OpenStreetMap credits must stay visible (atlas map, README, itch page).

## Save / load
- `scripts/save_game.gd` (file I/O, `VERSION`, `migrate()`), `scripts/game.gd` (`Game` node, last in arena.tscn, group
  "game"): `collect()` / `apply()` turn world state into the save dict. World objects are keyed by node path relative
  to the scene root, so generator node names must stay stable.
- Anything new that must persist: add it to `SaveGame.blank()`, `Game.collect()`, `Game.apply()` and `tests/test_save.gd`.

## Testing
`python tools/run_tests.py` runs every `tests/test_*.gd` headless (PASS/FAIL lines; any engine `ERROR:` fails the run).
Test files run in parallel, each with its own save file. `test_world.gd` walks through every door and up every staircase.
Tests use `tests/harness.gd` (`world()`, `ok()`, `eq()`) and a redirected save path. Run them before every commit.
Single test: `godot --headless --path . -s res://tests/test_save.gd` (SceneTree script).
Web check per milestone: `godot --headless --path . --export-release "Web" export/web/index.html`, then
(a) check the pack: `godot --headless --main-pack export/web/index.pck -s <abs path>/tools/check_pack.gd` must print
`PACK OK` (loads the world from the pack; catches files missing from the export. Don't pipe the export command
through `head`: it ends the shell command while Godot is still writing, so the pack looks truncated (0.2 MB)), and (b) serve it with the `web-build` config in `.claude/launch.json` (port 8060)
and load it in a browser. Log the result in docs/PROGRESS.md "Web export checks". Touch input needs a real window
(e.g. xvfb) — a 0×0 headless window scales event positions to garbage.
