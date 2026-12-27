# Haldwani Crowd Planner: handbook

Plan an event on the real map of Haldwani, let thousands of people walk through your plan, and see where it gets too tight, how
long the queues last and how fast everybody gets out. The map covers 28 by 19 kilometres from Kathgodam to Lalkuan at true size.

It is a **planning aid**. It is not a certificate, not a permission, and it doesn't replace the police, the fire service, a safety
officer or an engineer. What it can't know is listed [further down](#what-it-cant-tell-you).

## In five steps
1. **Go to the place.** Search for a street or place at the top, or drag the map. Then *Plans > New plan here*.
2. **Draw** the event area, the place where people want to be, at least one gate, and the points where people arrive.
3. **Say how many people** come and when (on the right, *Event*). The quick check tells you at once what can't work.
4. **Press Run.** Watch the people, or drag along the timeline.
5. **Change and run again.** The numbers of the run before stay beside the new ones. Then make an evacuation test, try some other days, and
   save the report.

Four examples show how it works. The places are real, **the events are invented and none of them is an official plan**:

| Example | What to try |
|---|---|
| Festival evening at the Ramlila Ground, 2,500 people | Nineteen of twenty people wait less than 4 minutes. Give the West gate four more lanes and run again: little more than 1 minute. |
| Football final at the District Stadium, 5,000 people | The evacuation test takes almost 8 minutes, the most the guide allows, and on other days longer. Draw an emergency exit in the west wall and compare. |
| Bazaar on the evening before Diwali, 9,000 people | An open bazaar without gates. Where does it get too full, and what does a one-way street change? |
| Flood exercise beside the Gaula, 1,400 people | Move the timeline to the siren and press *Evacuation test*: when is everybody behind the line? |

## What you can draw
| Tool | What it does |
|---|---|
| Event area | The ground you plan for. People inside are counted. Its border is a barrier, the walls that are there, or open. |
| Place to be | Where people want to go: audience, food, shopping, rides, prayer, waiting, resting. How many it attracts, how full people like it, how long they stay. |
| Arrival point | Where people come from and go back to: a street, a bus stand, a car park. Its share of all people. |
| Barrier | Nobody gets through. |
| Gate | Way in, way out, both, or emergency only. With lanes and a check: ticket (5.5 s a person), metal detector and bags (8 s), search by hand (12 s). All of them can be changed. |
| Closed to traffic | People may use the whole width of the street. On other streets they keep to the edges. |
| One way | People walk only in this direction. |
| Emergency route | Kept free for ambulance and fire engine. The planner reports whatever stands in it. |
| Stage, row of stalls, tent roof | Stages and stalls block the way. After every five stalls there is a gap to walk through, as the national guide asks for. |
| Service | First aid, ambulance, water, toilets, police, watch tower, control room, information, fire engine, lights, power, assembly point. |
| Note, Measure | Text on the map; distances and areas. |

Corners can be dragged, added and removed. *Undo* goes back 150 steps. Your last plan opens again next time.

| Key | | Key | |
|---|---|---|---|
| Left button | pick, draw, move the map | Right button | turn the view, end a line |
| Wheel | zoom | W A S D, arrows | move the map |
| T | from above and back | V | walk through the plan |
| F | show the whole plan | Q, E | turn the map |
| F5 | run | Space | play and pause |
| R | turn a thing | Del, Ctrl+D | delete, copy |
| Shift | right angles; keep the tool | Ctrl+Z, Ctrl+Y | undo, redo |
| Ctrl+S | save | F1 | help |

**On foot** (V) you see the plan from eye height: W A S D walk, Shift runs, dragging the mouse turns your head, V goes back up. Houses stop
you as they would outside. Things near you carry their name on a board, and the emergency route is painted on the ground in red and white.

## Reading the results
**Crowding** is the number of people per square metre. It is what makes crowds dangerous, not their size.

| People per m² | What it means |
|---|---|
| up to 2 | People walk and stand freely. A usual limit for events. |
| 2 to 4 | Slow, shuffling. Fine for people who stand and watch; people who walk hold each other up. |
| 4 to 5 | The most that may ever be planned for people who stand (Green Guide: 4.7). Too much for people who move. |
| above 5 | **Dangerous.** People can no longer move by themselves. Change the plan. |

- **Fullest spot** and **tight spots**: where and when it was above your limit (4 per m² unless you change it). *Show it* takes you there.
- **Queues and waiting time** at every way in. "One in twenty waits longer" is a better promise to visitors than the average.
- **Ways out**: people per metre of width and minute. 82 is the most a level way out can carry.
- **How many people it can take**: the lowest of four numbers, as the Green Guide says: the room there is, the ways in within one hour,
  the ways out within eight minutes.
- **Evacuation test**: an alarm at the time shown. Everybody notices it after 5 to 45 seconds and leaves by the nearest open way out;
  emergency gates open. The guide wants everybody out within 8 minutes, less where there is a fire risk.
- **On other days**: *Try 4 other days* works the same plan out with four more chance numbers, with the evacuation too if you have tested
  it, and shows the lowest and the highest value of each number. See [chance](#how-far-the-numbers-swing).
- **Nobody gets through this gate**: it stands in front of a wall, or leads into a closed yard. The planner looks at the real walls and buildings.
- **What this many people need**: toilets, water and first aiders from the British event guide, compared with what you have drawn.

**The report** is a folder in *Documents/Haldwani Crowd Planner/reports*: one page to read, print or send (pictures, charts, tables, the
checklist of India's national guide as far as a plan can answer it, the method and its limits), the numbers minute by minute and the
positions for spreadsheets (`.csv`), the plan for phone maps and Google Earth (`.kml`), and the plan itself (`plan.json`), which the
planner opens again. Everything stays on your computer; the planner never goes online by itself.
[An example, printed as a PDF](planner/example-report.pdf).

## How it is worked out
Every person is worked out one by one, ten times a second, on the graphics card (`scripts/plan/engine.gd`, `shaders/plan/`).

- **Where they go.** Everybody has places they like and picks one that attracts them and isn't full. For every place and every way home
  there is a map of the walking time from each half metre of ground, around all walls (eikonal equation). It is renewed while people walk:
  whoever knows about a jam takes another way. *People know about jams* sets how many do.
- **How they walk.** Each looks in 13 directions, sees how far each one is free, and takes the one that gets them on best
  (Moussaïd, Helbing and Theraulaz 2011). How fast depends on how full it is around them (Weidmann 1993). Healthy adults walk 1.27 m/s on
  average, as measured in India; children and older people are slower. Families stay together at the pace of their slowest.
- **At a gate** they queue. Each lane lets one person through and then needs its seconds for the next. A narrow opening can't carry more
  than people really get through one.
- **Chance.** When somebody comes and which way they turn is partly chance. The same plan with the same *chance* number gives the same day
  again, to the last person, on the same computer (another graphics card may round the last digit differently, and then it is another day).

### How far the numbers swing
One run is one day. These are the four examples on ten days each (chance numbers 1 to 5 and 7 to 11):

| Example | Fullest spot, people per m² | 19 of 20 wait less than | After an alarm everybody is out in |
|---|---|---|---|
| Ramlila Ground, 2,500 people | 4.0 to 4.4 | 2:35 to 4:13 min | 3:00 to 3:50 min |
| District Stadium, 5,000 people | 4.7 to 5.3 | 10 to 14 s | 7:10 to 8:30 min |
| Bazaar, 9,000 people | 5.5 to 5.9 | no gates | 5:20 to 6:40 min |
| Beside the Gaula, 1,400 people | 2.1 to 2.7 | no gates | 3:40 to 4:40 min |

The stadium is "tight" on some days and "dangerous" on others, and on four of the ten days not everybody is out within the 8 minutes the guide
allows. So don't trust a number that is close to a limit after one run: press *Try 4 other days*, and plan for the highest numbers.

### Checked against measurements
| Situation | This model | Should be |
|---|---|---|
| One person walks 40 m along a corridor | 31 s | 26 to 34 s (RiMEA test 1) |
| Through an opening, 1 to 5 m wide | 77 to 82 people per metre and minute | at most 82 (Green Guide) |
| Out through a gate after an alarm, 3 and 5 m wide | 72 to 76 | at most 82 (Green Guide) |
| Walking in a crowd of 1.8 per m² | 0.74 m/s | 0.70 m/s (Weidmann) |
| Walking in a crowd of 2.4 per m² | 0.47 m/s | 0.48 m/s (Weidmann) |
| Walking in a crowd of 3.4 per m² | 0.20 m/s | 0.25 m/s (Weidmann) |
| 1,000 people leave a room by two doors instead of four | 1.8 times as long | about twice as long (RiMEA test 9) |
| Ten people with reaction times of 10 to 100 s | each starts at their own time | the same (RiMEA test 5) |
| Twenty people round a corner of a corridor | nobody goes through a wall | the same (RiMEA test 6) |
| 150 people through a corridor 1 m wide | the jam is before it, not behind it | the same (RiMEA test 12) |
| 170 people round a corner of a corridor 6 m wide | 96 s | 80 to 96 s (RiMEA test 15) |
| Three check lanes, 8 seconds a person | 21 people a minute | at most 22.5 |
| 200 people from each side through a lane 4 m wide, 14 different crowds | 98 of 100 are through after 150 to 196 s | they must not lock up |

These are checks by the program's author with the program's own tests (`tests/test_crowd.gd`, `tests/test_plan.gd`), not an
independent validation. It has not been compared with filmed crowds in Haldwani.

## What is real, what is estimated, what is invented
| | |
|---|---|
| **Real** (open data) | Streets, their names and places (OpenStreetMap); outlines of 205,000 buildings (Google, Microsoft); the lie of the land (Copernicus); where trees stand and how tall they are (Meta and WRI) |
| **Estimated** | How wide a street is where the map doesn't say so; the walls around plots; storeys, colours and faces of houses; which ground is grass, crop or gravel (satellite picture, 10 m) |
| **Invented** | The people, the shops without a mapped name, the four example events with their gates and numbers |

## What it can't tell you
- **Your numbers are the beginning of everything.** If half as many people again could come, run the plan with them too, and once with
  the widest gate closed.
- People push, stop, turn back for a child, climb over a barrier, follow a rumour. In a real crush, pressure runs through the crowd in
  waves; the model doesn't show that. Treat every spot above 5 people per m² as dangerous.
- Buildings can be missing or some metres off. Steps, open drains, poles, wires and parked vehicles are mostly not in the map. **Walk the
  ground and measure every gate and every lane.**
- Traffic, rain, heat, fire, smoke and what a loudspeaker says are not in the calculation. Slopes and stairs don't slow anybody down.
- Work the plan out with the police, the fire service, the hospital and the event's safety officer.

## In the browser
[The page](https://prometheus5863.github.io/haldwani-crowd-planner/) shows the four examples in 3D with nothing to install: the same town, people and results,
from any side, at any minute and on foot. A browser can't do the calculation, so they were worked out beforehand with this program and written down every two
seconds. That means: nothing can be changed there, and the alarm goes at one hour only (Ramlila Ground 20:00, bazaar 19:00, stadium 17:00, Gaula 05:20).
It loads about 26 MB, needs WebGL 2 and is best on a computer. The numbers are those of the program; the picture is a little simpler.

To plan something of your own you need the program for Windows, which the page offers too.

## Size and speed
Up to 100,000 people on up to 2 by 2 kilometres; how fast depends on the graphics card. Tried on a laptop with an RTX 4060: the 2,500
people of the festival evening take half a minute for five hours, 20,000 people on 2 km about two and a half minutes for three hours, and
100,000 people on an open field about a millisecond for every tenth of a second. If the map moves jerkily, choose *Picture: fast* at the
bottom left; it also gets simpler by itself when the picture is slow. The numbers stay the same.

It needs 64-bit Windows 10 or 11 and a graphics card with Vulkan (integrated graphics work, only slower).

## Sources
- [Guide to Safety at Sports Grounds (Green Guide), 5th edition 2008](https://www.jesip.org.uk/uploads/media/incident_reports_and_inquiries/Guide%20to%20Safety%20at%20Sports%20Grounds.pdf): widths, flows, evacuation time, capacity
- [Managing Crowd at Events and Venues of Mass Gathering, NDMA, Government of India, 2014](https://sdma.goa.gov.in/sites/default/files/2022-05/managingcrowdsguide.pdf): the checklist
- [The event safety guide (HSG195), HSE, 1999](https://www.huntingdonshire.gov.uk/media/2746/hse-event-safety-guide.pdf): room per person, toilets, water, first aid
- [IRC:103-2012 Guidelines for Pedestrian Facilities, Indian Roads Congress](https://law.resource.org/pub/in/bis/irc/irc.gov.in.103.2012.pdf): walkways
- G. Keith Still: [static](https://gkstill.com/Support/crowd-density/CrowdDensity-1.html) and [moving crowd density](https://gkstill.com/Support/crowd-density/CrowdDensity-2.html)
- [Seyfried and others: the fundamental diagram of pedestrian movement revisited](https://arxiv.org/abs/physics/0506170) (with Weidmann's formula)
- [Chattaraj, Seyfried, Chakroborty: pedestrian fundamental diagram across cultures](https://arxiv.org/pdf/0903.0149) (walking speed in India)
- M. Moussaïd, D. Helbing, G. Theraulaz: How simple rules determine pedestrian behavior and crowd disasters, PNAS 2011
- [RiMEA guideline 3.0.0](https://rimea.de/wp-content/uploads/2016/06/rimea_richtlinie_3-0-0_-_d-e.pdf): tests for crowd models

Map: streets, names and places © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) (ODbL). Buildings:
[Google Open Buildings](https://sites.research.google/open-buildings/) (CC BY 4.0) and
[Microsoft building footprints](https://github.com/microsoft/GlobalMLBuildingFootprints) (ODbL). Land:
[Copernicus DEM GLO-30](https://registry.opendata.aws/copernicus-dem/), © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018,
provided under COPERNICUS by the European Union and ESA; all rights reserved. Trees:
[canopy heights by Meta and the World Resources Institute](https://registry.opendata.aws/dataforgood-fb-forests/) (CC BY 4.0). Colours:
contains modified [Copernicus Sentinel-2](https://registry.opendata.aws/sentinel-2-l2a-cogs/) data 2026. Figures: Quaternius (CC0).
