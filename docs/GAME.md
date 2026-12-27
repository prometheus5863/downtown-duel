# Haldwani: Worlds of Karma (the game)

*This is the open-world game that this repository grew out of. The repository's main program is now the
[Haldwani Crowd Planner](PLANNER.md); start with the [README](../README.md). The first game, Downtown Duel, is this code up to commit `cfcd74a`.*

An open-world creature RPG in Godot 4.7, set in **Haldwani and the hills around it**. The land is built from open elevation and
map data, and about 270 simulated people live on it: they work, trade, marry, quarrel, move, have children and die while you play.
What you do to them is passed on from person to person and changes how the world turns out. Forward+ with ray-traced reflections
on desktop, the Compatibility renderer in the browser and on phones, from one project.

How the living world works, what is real and what is invented, and all sources: [WORLD.md](WORLD.md).

## Controls
**Desktop**
| Input | Action |
|---|---|
| Click | Grab mouse for mouse-look (Esc releases) |
| Mouse | Look around (yaw + pitch) |
| W A S D | Move (relative to camera) |
| Shift | Sprint |
| Mouse / wheel | Look / zoom (Esc frees the mouse). Locked on: flick sideways to switch target |
| Space | Dodge roll (i-frames 0.04–0.42 s, 0.7 s cooldown) |
| LMB / J | Strike — melee, 10 dmg, 0.4 s cooldown (jab/cross combo) |
| RMB / K | Ember — projectile, 15 dmg, 1.0 s cooldown |
| Tab | Lock on to nearest monster (25 m) / release |
| F | Talk to a monster / shop / open a chest (1–9 pick options, Esc leave) |
| Wheel | Zoom · Q / E turn camera |
| R / T | Use tool (mine a block, chop a tree, gather; hold to keep going) / place a block in a mine |
| 1 2 3 4 5 | Party orders: Attack my target · Follow · Hold position · Return · Work (harvest nearby) |
| H | Controls screen (every control + tips; a welcome card points at it on a new game) |
| M | Atlas: map, how the world is doing, people and families, karma, time travel |
| G | Eat the best food in your bag |
| C | Character menu: your hero in 3D, stats, equipment, party and bag (pauses the game) |
| F2 | Graphics quality (also a button on the controls screen) |
| F5 / F9 | Save now / reload the last save (the game also autosaves every 2 minutes and when you leave the window) |

**Phone / tablet** (landscape): left thumb = floating joystick, drag anywhere else = camera,
on-screen STRIKE / EMBER / DODGE / LOCK buttons, TALK appears near monsters/NPCs (true multi-touch). Shadows off + 75 % render scale on touch devices.

## World
1.2 km across, 22 zones, 14 towns: Haldwani with Kusumkhera, Purani Mandi, Bhotia Bazaar and Gaulapar; Kathgodam, Nainital and
Bhimtal up the hill roads; Kaladhungi and Fatehpur in the forest; Motahaldu with its farm, Lalkuan and Pantnagar in the plains;
Chorgalia in the east. The Gaula and its side streams run where they really do.

- **165 deposits and 2,900 trees** placed by the lie of the land: river stone along the Gaula, limestone in the hills, litchi and
  mango in the Bhabar, wheat and cane in the plains.
- **People** have a personality (four traits, shown as MBTI letters), a job, a family tree, friends, rivals, a diary and a home
  they furnish themselves from 87 kinds of things. Things wear out and are handed down.
- **Markets** in every town sell food, goods and gear at prices that follow what the town has. Deals run against a clock and can be
  haggled over; cheating pays once.
- **12 storylines** you can help with, and six ages from 1834 on that change houses, goods and buildings.
- **Time travel:** skip years ahead, or open a past age as a dimension of its own and compare them.
- City, village and sci-fi buildings can be entered; the corner **minimap** and the atlas show where you are.

## Graphics
F2 cycles the quality; the choice is remembered.

| | Low | Medium | High | Ultra |
|---|---|---|---|---|
| **Desktop (Forward+)** | FXAA, 77 % scale | + ambient occlusion, soft shadows, subsurface scattering | + indirect light, screen-space reflections, volumetric fog, TAA | + global illumination (SDFGI), **ray-traced reflections** (needs a GPU with ray-tracing pipelines) |
| **Web / phones (Compatibility)** | no shadows, 75 % scale | | soft sun shadows, glow, grass, MSAA | |

Ground, water, grass and sky are procedural-noise shaders (`shaders/`, noise baked by `tools/make_noise_tex.py`).
Windows builds: `godot --headless --path . --export-release "Windows" export/haldwani-windows/Haldwani.exe`.

## RPG systems
- **Levels & XP** — from defeating *or* sparing monsters; each level +12 max HP, +2 Strike/Ember.
- **Coins** — dropped only when you defeat monsters (sparing pays XP, not money — routes have a cost).
- **Gear** — weapon (+Strike), armor (flat damage reduction), charm (Ember / speed / dodge / regen).
  **8 armors that change your look**: Cloth Tunic → Traveler's Garb → Leather Vest → Ranger Kit (hood) → Shadow Cloak →
  Iron / Obsidian / Royal Plate. Three shops: Oakvale (starter gear ≤ 160 coins), Neon Bazaar (weapons + charms), Old Quarter (armor).
- **Talking to monsters (F)** — peaceful monsters: pet / snack → they ask to join your **party**.
- **Party** — up to 3 companions fight beside you with their own element moves; order them with 1–4 (or the
  ATK / FLW / HLD / RET buttons on phones). Extra friends wait at the **Creature Ledger** in Oakvale, where you can
  also rest to heal and revive exhausted companions. Companions level up with the XP you earn.
- **Treats & bond** — give treats (bought in Oakvale and the Neon Bazaar) to raise a creature's bond; its
  favourite flavour counts double. At 60 / 100 it asks to join. Hostile creatures must be weakened or calmed first.
- **Alphas** — one crowned Alpha per wild zone: tougher, angrier below half HP, only Mythic treats win them over,
  and they drop rare materials. Beating or calming an Alpha for the first time also earns a Mythic treat. 1 in 200 creatures is a gold **Lustre** variant with +10 % stats.
- **Gathering & mining** — chop trees, break rocks and ore veins, pick berries / herbs / mushrooms (R). In
  **Pebble Hill Quarry** dig into a hill of blocks: ores get richer the deeper you go, and better pickaxes are needed
  for them. Companions with Mining / Lumber / Gathering skills harvest for you on the Work order.
- **Elements** — Ember › Verdant › Stone › Gale › Shade › Tide › Ember: 1.5× damage forward, 0.67× backwards.
  Hostile monsters: *Fight*, *Calm it down* (works below 50 % HP, or after a snack; boss below 30 %), *Snack (10 coins)*.
  Failing to calm one makes it attack immediately.
- **Route** — HUD tracks defeated / spared / friends → **Pacifist**, **Balanced** or **Hunter**.

## Tech
- `tools/gen_world.py` — **procedural scene generator**. Builds `scenes/arena.tscn` from the asset packs:
  houses assembled from wall/roof modules, forest scattering, lab from floor/wall tiles,
  colliders computed from glTF mesh bounds. Edit the zone sections and re-run.
- `scripts/enemy.gd` — monster brain: idle → wander → chase → telegraphed wind-up ("!") → lunge → recover (punish window);
  passive monsters fight back only when provoked; leash + heal on return; max 2 simultaneous attackers (attack tokens);
  boss ground-slam with AoE ring. Hit/death animations
  resolved by clip name so any Quaternius monster works without per-model setup, respawn.
- `scripts/player.gd` — camera-relative movement, nearest-target lock-on, melee + projectile,
  hit-stop, screen shake. The hero is a Universal Base Character head + hair wearing Modular Character Outfits
  pieces, all skinned onto the Universal Animation Library rig (`scripts/avatar.gd`); armor `look`s in items.gd pick the parts,
  texture variant, tint and metalness. `tools/cut_head.py` cuts the head out of the base body so outfits don't clip.
- `scripts/items.gd` — item database (add gear here). `scripts/menus.gd` — dialogue + shop panel. `scripts/npc.gd` — dressed shopkeepers
  (per-shop stock / price cap). `scripts/chest.gd` — treasure chests. `scripts/minimap.gd` — corner map.
- `scripts/touch_controls.gd` — virtual joystick, camera drag, TouchScreenButtons, portrait warning, mobile graphics preset.
- `scripts/game.gd` + `scripts/save_game.gd` — save / load / autosave (schema in `docs/PLAN.md`).
- `tests/` — headless tests; run `python tools/run_tests.py`.
- `scripts/hud.gd` — target HP bar, cooldowns, zone banners. `scripts/intro_camera.gd` — Catmull-Rom flyover.
- Textures capped at 1024 px for the web build (≈62 MB game data).

## Roadmap
- [x] Movement, lock-on, two attacks, hit feedback
- [x] Multi-zone world, animated monsters with wander AI, animated player, boss
- [x] Dodge roll with i-frames, player HP / regen / death & respawn
- [x] Monsters fight back (chase → wind-up → lunge), attack tokens, leash, boss ground-slam
- [x] XP & levels, gear, coins & shop
- [x] Talk-to-monster dialogue with pacifist routes (spare / befriend / followers)
- [x] Dressed hero + visible armor tiers, hybrid districts, non-linear road network, minimap, chests
- [x] Save game (`user://save.json`, browser storage on the web), autosave
- [x] Party of 3 companions that fight beside you, storage at the Creature Ledger, 6-element wheel, shared XP
- [x] Treats & bond meter, favourite flavours, crowned Alphas with phase 2 and drops, rare Lustre variants
- [x] Gathering (trees, rocks, ore veins, berries, herbs, mushrooms) and block mining in Pebble Hill Quarry, tool tiers
- [x] Presentation: cinematic talk camera, petting close-ups with hearts, redesigned menus with 3D item previews, level-up celebration, character menu
- [x] Living world: Haldwani terrain from open data, simulated people with families and homes, markets, deals, stories, ages, dimensions
- [ ] Building mini-games and caravans (`docs/SUPPLY_CHAIN.md`), crafting, Sanctuaries — see `docs/PLAN.md` and `docs/PROGRESS.md`
- [ ] Capture / party system, 2D overworld ↔ 3D battle transition

## Credits
Terrain: Copernicus DEM GLO-30, © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018, provided under COPERNICUS by the
European Union and ESA; all rights reserved. Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) (ODbL).
Block textures: Kenney Voxel Pack (CC0, kenney.nl). All other art CC0 by Quaternius: Downtown City, Medieval Village, Modular Sci-Fi, Stylized Nature,
Fantasy Props MegaKits, Ultimate Monsters, Universal Animation Library, Universal Base Characters,
Modular Character Outfits – Fantasy.
