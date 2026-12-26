# Trade network: supply chain + building mini-games (design proposal)

Status: **partly built.** Markets, prices, traders and deals exist since the living world (`WORLD.md`); the building mini-games and
your own caravans below are still a proposal, and the region table predates the Haldwani map. It would take the place of M4 (crafting) and M4.5 (estate) in `PLAN.md`, because it
does both jobs with a stronger reason to play.

## The idea in one line
Fifteen regions that each lack something. You learn a trade by hand in a building, then your creatures run it for you, and
the caravans you send between regions bring the world back to life.

## Why it fits this game
The game has creatures, fights, gathering and 41 enterable buildings, but the systems don't need each other yet. This makes
each one feed the next:

```
gather / mine  ->  make goods in a building (mini-game)  ->  caravan along the roads  ->  sell where it's scarce
     ^                                                                                          |
     |                                                                                          v
 more creatures  <-  better treats, tools, gear  <-  the region grows: new stock, people, buildings
```

## The one rule that makes it fun: play it once well, then hand it over
- The first time, **you** play the building's mini-game (60-90 s). Your best score is saved as 1-3 stars.
- Then you assign a befriended creature. It repeats **your** star level by itself.
- You only come back to beat your score, unlock a better recipe or handle an event. The game never asks for the same
  mini-game twice to earn the same thing.

This avoids the usual failure of both genres: mini-games that turn into chores, and automation with nothing left to do.

## Regions: what each makes and needs
Resources marked * already exist in the world.

| Region | Buildings | Makes | Needs |
|---|---|---|---|
| Pebble Hill Quarry | - | copper ore*, iron ore*, stone* | food, tools |
| Stonefields | - | iron ore*, silver*, crystal* | food, timber |
| Wild Grove | - | wood*, mushrooms* | tools |
| Oakvale Village | 6 | berries*, herbs*, bread, treats | tools, timber |
| Old Quarter | 4 | tools, ingots | ore, wood |
| Ivy Ruins | 3 | cut stone, relics | food |
| Abbey Hollow | 5 | potions, rare treats | herbs, glass |
| Mirror Lake | 2 | fish, ice | timber, tools |
| Research Lab | 1 | recipes, tool upgrades | crystal, relics |
| Reactor Flats | 3 | power cells | crystal, ice |
| Neon Bazaar | 3 | gadgets; buys anything at a swing price | power cells, ingots |
| Downtown | 8 | demand: food, gadgets, gear | nearly everything |
| Uptown | 6 | demand: luxury goods at high prices | potions, relics, fish |
| Skyport | - | exports: a bulk contract every few minutes | whatever the contract says |
| Training Grounds | - | trains caravan guards | food, treats |

## Prices
One formula per good and region, no hidden rules:

`price = base x clamp(sqrt(target / stock), 0.5, 2.5)`

- `target` is the stock a region wants, `stock` is what it has. Selling raises stock, so your own deliveries lower the price.
- Regions use up stock slowly, so a neglected route recovers.
- Example: tools, base 40, target 20. With 5 in stock they sell for 80. After you deliver 15 they sell for 40.
- The board shows the price **and** why: "Mirror Lake: tools 5 / 20, short, x2.0".

## Caravans
- A route = from, to, cargo, up to two companions (a hauler and a guard). It walks the real roads, so you can meet it.
- Safe zones are free passage. Hostile zones have an ambush chance, lowered by the guard's level. If you're near you can join in.
- A lost fight costs part of the cargo, never the creature.
- Every creature gets a use: *hauling* is new, *mining / lumber / gathering* exist already (50 species have one).

## Mini-games: 6 templates, not 41 one-offs
Each building picks a template, a recipe list and a skin. All are playable with one thumb or mouse + one key.

| Template | How it plays | Where | Stars come from |
|---|---|---|---|
| **Forge** | Strike when the glow is in the band; it cools faster each hit | Old Quarter, Oakvale | timing |
| **Kitchen** | Orders slide in, tap ingredients in order, don't burn anything | Oakvale, Downtown | orders served |
| **Packing** | Fit crates into a cart; heavy at the bottom | Downtown, Uptown, Mirror Lake | space used |
| **Brewing** | Keep three dials in the green while they pull on each other | Abbey Hollow, Lab | time in the green |
| **Haggling** | Raise your offer or stop; the buyer's mood is a creature's face | Neon Bazaar, Uptown | margin kept |
| **Power** | Turn pipe tiles so coolant reaches the core before it overheats | Reactor Flats | time left |

Six templates x recipes x speed gives 41 buildings that feel different at the cost of six. If two templates turn out
dull in testing, cut them and reuse the good ones.

## What you see change
Each region has a prosperity level 0-3, raised by filling its needs: lamps come on and stalls open (1), more residents and new
shop stock (2), a banner, a better recipe and a rare creature that only visits thriving regions (3).

## Left out on purpose
- Conveyor belts and factory layouts: a different game, and poor on a phone.
- Feeding and resting workers: the most common complaint about creature-worker games is upkeep and lack of control.
- Real-time waiting: nothing takes hours; offline earnings are capped at 10 minutes' worth.

## Build order
1. **One chain, start to finish.** Quarry copper -> Old Quarter forge -> Downtown shop. The Forge mini-game, assigning one creature,
   one caravan route, prices in three regions, saved. *Go on only if you want to play it again after ten minutes.*
2. Packing and Kitchen; the trade board (map with prices and routes) on desktop and phone.
3. All 15 regions as data (`data/regions.json`, `goods.json`, `recipes.json`), prosperity levels.
4. Ambushes, Skyport contracts, the last three templates.
5. Balance pass with a script that simulates an hour of trading and flags goods nobody should bother with.

## Smaller ideas that would add interest by themselves
- **Weather and time of day** that change prices and which creatures are out (rain: fish up, fire creatures hide).
- **Rival trader** who runs the same routes; race, undercut or befriend them.
- **Region bosses hold a trade permit**: beating or befriending the Alpha opens its region for caravans.

## Open choices (defaults in bold)
- Buildings: **unlocked by helping the owner**, or bought with coins?
- Can caravans lose cargo? **Yes, part of it**, or never.
