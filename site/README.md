# Haldwani Crowd Planner: the page

**[Open the page](https://prometheus5863.github.io/haldwani-crowd-planner/)** · [the 3D town](https://prometheus5863.github.io/haldwani-crowd-planner/app/) ·
[download for Windows](https://github.com/prometheus5863/haldwani-crowd-planner/releases/latest)

Four invented events on the real map of Haldwani, worked out person by person and shown in 3D in the browser, with their reports. With the free
program for Windows you can plan your own. It is a planning aid, not a certified safety check and not a permission; none of the events is an
official plan.

This repository only holds the finished page. The program, its source code, the handbook and the tools that build all this are in
[downtown-duel](https://github.com/prometheus5863/downtown-duel) (`scripts/plan/`, `site/`, `tools/build_site.py`).

## Whose work is in it
- Streets, names and places © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright),
  [Open Database Licence](https://opendatacommons.org/licenses/odbl/1-0/) (ODbL)
- Buildings: [Google Open Buildings](https://sites.research.google/open-buildings/) (CC BY 4.0),
  [Microsoft building footprints](https://github.com/microsoft/GlobalMLBuildingFootprints) (ODbL)
- Land: Copernicus DEM GLO-30, © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018, provided under COPERNICUS by the European Union
  and ESA; all rights reserved
- Trees: canopy heights by Meta and the World Resources Institute (CC BY 4.0)
- Colours: contains modified Copernicus Sentinel-2 data 2026
- Figures: [Quaternius](https://quaternius.com) (CC0)
- Made with [Godot](https://godotengine.org/license/) (MIT)

The map files (`app/centre.town`, `app/all.town`) are made from these data and may be used under the ODbL.
