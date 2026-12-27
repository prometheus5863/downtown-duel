# Haldwani Crowd Planner

Plan an event on the **real map of Haldwani**, let thousands of people walk through your plan, and see where it gets too tight, how long
the queues last and how fast everybody gets out. For Windows, made with Godot 4.7. The map covers 28 by 19 kilometres from Kathgodam to
Lalkuan at true size: 205,000 real building outlines, the real streets with their names, the real lie of the land.

**[Look at it in your browser](https://prometheus5863.github.io/haldwani-crowd-planner/)**: the 3D town with four events already worked out, their reports, and the
download for Windows.

![The festival evening at the Ramlila Ground at its fullest minute](docs/planner/evening.jpg)

- **Draw on the map:** event areas, places people want to be, gates with check lanes, barriers, one-way streets, emergency routes, stages,
  stalls, first aid, water, toilets.
- **Run it:** every person walks, queues, stays and goes home by themselves, up to 100,000 of them. Watch them from above or walk among them.
- **Read it:** people per square metre at every spot and minute, waiting times, how many a gate lets through, how many people the place can take.
- **Test it:** an alarm at any minute. When is everybody out? And the same plan on other days, because one run is only one day.
- **Hand it over:** a report with pictures, charts, positions for phones and India's national checklist, as a page to print or send
  ([an example, 20 pages](docs/planner/example-report.pdf)).

| | |
|---|---|
| ![Evacuation of the stadium](docs/planner/evacuation.jpg) | ![Among the people in the bazaar](docs/planner/street.jpg) |
| ![Drawing a plan](docs/planner/plan.jpg) | ![The report](docs/planner/report.jpg) |

**It is a planning aid, not a certified safety check and not a permission.** The four example events are invented, and so are the people.
How it works, what it was checked against, what is real and what is estimated, and all sources: **[docs/PLANNER.md](docs/PLANNER.md)**.

## Get it running
Finished program for Windows: [download the zip](https://github.com/prometheus5863/haldwani-crowd-planner/releases/latest), unpack it, start it.

From the project folder, with [Godot 4.7.2](https://godotengine.org) and Python 3:

```
godot --path . scenes/planner.tscn
```

Windows program with everything in it (`export/haldwani-crowd-planner-windows.zip`, needs Godot's export templates):

```
python tools/build_windows.py planner
```

It needs 64-bit Windows 10 or 11 and a graphics card with Vulkan. The program isn't signed, so Windows may warn about an unknown publisher.

## The rest of this repository
- **The real-size Haldwani as a game** (`scenes/twin.tscn`): walk, ride and talk on the same map. `python tools/build_windows.py` builds it.
- **Worlds of Karma** (`scenes/arena.tscn`), the smaller open-world game it all grew out of: [docs/GAME.md](docs/GAME.md), [docs/WORLD.md](docs/WORLD.md).
- **Downtown Duel**, the first game, is this code up to commit `cfcd74a`.

Tests: `python tools/run_tests.py` (everything), `python tools/run_tests.py . plan crowd examples report` (the planner).
Notes for working on the code: [CLAUDE.md](CLAUDE.md); what was done when: [docs/PROGRESS.md](docs/PROGRESS.md).

## Credits
Streets, names and places © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) (ODbL). Buildings:
[Google Open Buildings](https://sites.research.google/open-buildings/) (CC BY 4.0),
[Microsoft building footprints](https://github.com/microsoft/GlobalMLBuildingFootprints) (ODbL). Land: Copernicus DEM GLO-30, © DLR e.V.
2010–2014 and © Airbus Defence and Space GmbH 2014–2018, provided under COPERNICUS by the European Union and ESA; all rights reserved. Trees:
canopy heights by Meta and the World Resources Institute (CC BY 4.0). Colours: contains modified Copernicus Sentinel-2 data 2026.
Figures: Quaternius (CC0). Vehicles, animals, trees, sounds and pictures of the real-size map are our own work.
