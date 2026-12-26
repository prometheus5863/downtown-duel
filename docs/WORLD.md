# The living world

Haldwani and the country around it, with about 270 simulated people who work, trade, marry, quarrel, move, have children and
die whether you look or not. One month passes every 45 seconds. Everything below is in the game now.

## Where it is
The map is built from open data by `tools/geo/` and `tools/terrain.py`:
- **Heights:** Copernicus GLO-30 elevation model, squeezed to 1.2 km across (about 1 : 50) and flattened under towns and roads.
- **Rivers, roads, forests, settlements:** an OpenStreetMap extract of the region.
- **Where things grow or lie:** rain, slope, height, springs and river gravel are computed from the two, and decide what each
  town can grow, cut or dig (`land` in `data/world.json`). 165 deposits and 2,900 trees follow from that.

Towns: Haldwani (with Kusumkhera, Purani Mandi, Bhotia Bazaar, Gaulapar), Kathgodam, Nainital, Bhimtal, Kaladhungi, Fatehpur,
Motahaldu (with the farm, between the university campus and the highway), Lalkuan, Pantnagar, Chorgalia.

**No Google images or map tiles are in the game.** Google's terms don't allow tracing or reusing them. Own photos of the farm
could be used, e.g. for the house, the fields and the pump.

### Real and invented
| Real | Invented |
|---|---|
| The lie of the land, the Gaula and the smaller streams that vanish into the Bhabar gravel and come back as springs | Distances (about 1 : 50) and building shapes |
| Mandi founded in 1834, railway in 1884, Bhotia traders bringing salt and wool in winter, limestone and river stone, paper at Lalkuan, the farm university at Pantnagar, litchi and mango orchards, Bal Mithai | Copper, silver, gold and crystal deposits and all amounts |
| How MBTI types are shared out in a population (roughly) | Every person, every family, every story; all dates of the later "ages" |

The simulation starts in 1834 and is run to 2026 once (`tools/build_history.gd` → `data/history.json`); the game starts from there.

## People (`scripts/sim/minds.gd`)
- A person is four numbers from −1 to 1: outgoing, imaginative, head over heart, orderly. The **MBTI letters are their signs**.
- **Every choice is made by forces.** Each option (a job, a town, a partner, a plot for the house, a chair, where to walk next)
  pulls with some strength; the chance of taking it is `exp(force / temperature)`, the standard discrete-choice (logit) model.
  Orderly people have a low temperature and take the strongest pull; spontaneous ones often don't.
- **Children** take about half of their nature from the average of their parents, the rest is chance. Age makes people calmer and
  more settled; being cheated hardens them, help softens them. If a letter flips, it's in their diary.
- MBTI is used because it reads well in a game. As psychology it is weak; the numbers behind it behave like the better-supported
  trait models.

## Homes and things (`scripts/sim/homes.gd`, `data/assets.json`)
- **87 kinds of things**, each with what it needs to be made, how long it lasts, the ages it exists in, the need it serves and
  whom it appeals to. Rebuild the list with `python tools/make_assets.py .`.
- A family buys what pulls on it: need, taste, job, what friends have, against the price and the wish to save. The reason is kept
  ("Usha: a friend has one") and can be read by looking at the home.
- Things wear out, get mended or fall apart. People take their favourites along when they move. When someone dies the closest
  child keeps up to three things, which carry the name from then on. A tree is planted for each child and grows with it.
- **Yards arrange themselves:** things push each other apart while the owner's nature pulls: outgoing people put them by the
  path, private ones at the back, orderly ones in line. Houses are in the style of the age and place (mud and thatch, slate in
  the hills, brick and tile, painted plaster, concrete with a black tank).

## Trade (`scripts/sim/sim.gd`)
- 35 goods. Prices follow what a town has against what it uses. Traders carry goods where they're dearer.
- Gains are split by **Rubinstein's bargaining model**: patience is power. Whether someone deals straight is a **repeated prisoner's
  dilemma** with memory (friendship) and reputation (your name reaches people you've never met).
- In the market (talk to a town's merchant): food, goods, selling, **deals with a clock** you can haggle over, and gear. Shorting
  people pays now and costs you prices, patience and honesty everywhere later.

## Stories, creatures, ages
- 12 storylines in chapters, cast with people who fit; a "!" marks someone in the middle of one. Help changes how it ends, and
  the ending changes the town.
- Every species has a number, strength, speed and calm that drift by selection: hunted kinds get rarer, wary and harder; spared
  and befriended ones calmer. Towns get milk, wool, honey, wood or stone from the creatures living there. Companions evolve.
- Six ages (Clearings, Rails, Motors, Power, Circuits, Neon) open with what people know. Buildings, lamps, houses, goods and the
  sky change with them; towns grow and shrink; forests thin where they're cut.

## The atlas (M)
Map · World (eight benchmarks since 1834, and what they'd be **if you had never come**: a second world without you runs alongside)
· People (nature, family tree, diary, home) · Karma (what you did, and how it was passed on) · Time (go ahead 1, 5 or 25 years, or open a
past age as a **dimension of its own**; up to six are kept and compared).

The two worlds roll the same dice (chance is a hash of seed, month and person), so the difference between them is your doing.

## Checks and tools
`tests/test_sim.gd` (rules, 22 checks), `tests/test_living.gd` (the running game). `godot --headless --path . -s tools/build_history.gd -- dry`
prints 192 years in about a minute without writing anything.

## Not in yet
Playable building mini-games and caravans (`docs/SUPPLY_CHAIN.md`), crafting, a day and night cycle, interiors for family houses.

## Data credits
- Terrain: Copernicus DEM GLO-30, © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018, provided under COPERNICUS by the
  European Union and ESA; all rights reserved.
- Map data: © OpenStreetMap contributors, Open Database Licence (openstreetmap.org/copyright).
- Models: Quaternius and Kenney (CC0).

## Sources
Region: [Haldwani](https://en.wikipedia.org/wiki/Haldwani) · [Kathgodam](https://en.wikipedia.org/wiki/Kathgodam) · [Lalkuan](https://en.wikipedia.org/wiki/Lalkuan) ·
[Motahaldu](https://www.wikipedia.com/wiki/Motahaldu) · [Gaula River](https://en.wikipedia.org/wiki/Gaula_River_(India)) · [Bhabar](https://en.wikipedia.org/wiki/Bhabar) ·
[village statistics](https://villageinfo.in/uttarakhand/nainital/lalkuan/himmatpur-motahaldu.html) · [riverbed mining](https://dialogue.earth/en/water/riverbed-northern-india-being-hollowed-mining-concrete/) ·
[Bhabar springs](https://meetingorganizer.copernicus.org/EGU25/EGU25-533.html) · [agro-climatic zones](https://svpuat.edu.in/research-agro-climatic.php) ·
[Udham Singh Nagar farming](https://udhamsinghnagar.kvk4.in/district-profile.html) · [Uttarakhand minerals](https://www.ibm.gov.in/writereaddata/files/04262019123232Uttarakhand.pdf)
Data: [Copernicus DEM](https://registry.opendata.aws/copernicus-dem/) · [OpenStreetMap](https://www.openstreetmap.org/copyright) ·
[Google's rules for map images](https://about.google/brand-resource-center/products-and-services/geo-guidelines/)
Models: [Rubinstein bargaining](https://en.wikipedia.org/wiki/Rubinstein_bargaining_model) · [Nash and Rubinstein in economic modelling](https://economics.mit.edu/sites/default/files/publications/nashrubinsteinEL.pdf) ·
[central place theory](https://en.wikipedia.com/wiki/Central_Place_Theory) · [metal deposits](https://opentextbc.ca/geology/chapter/20-1-metal-deposits) · [deposit sizes](https://link.springer.com/article/10.1007/s11053-019-09460-1)
