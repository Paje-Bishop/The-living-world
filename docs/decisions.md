# Design choices as built (through Build 6)

All **provisional**: nobody has agreed to them yet. Numbers live in `scripts/sim/tuning.gd` unless noted. Camera limits (`god_camera.gd`) and camp clearing (`scenery.gd`) are not there yet.

| Choice | Now | Alternatives | Claude's view |
|---|---|---|---|
| Speed of time | 1 game minute per second; a day is 24 real minutes | 48 or 72 minute days | keep, revisit with sleep |
| Time speeds | x1, x5, x20, stop, step | x1 to x3 only | keep |
| Year and age | 365 days; Mara turns 25 on day 2 (staged so ageing can be seen) | 28 or 40 day years | **change**: a year is now 146 hours of play, so ageing is invisible. Affects saves |
| Sunrise, sunset | 05:30 and 20:00, about 2 game hours of orange light | seasons | keep |
| Night | dim blue, always walkable | truly dark with fire or torches | keep until there is fire |
| People walking | 1.6 m per game minute | slower, more deliberate | judge in play |
| Thirst | +1 per 10 min, acts at 60, drink -45 over 3 min | faster rhythm | keep |
| Hunger | +1 per 20 min, acts at 60, meal -50 over 10 min | meal times | keep until there is a daily routine |
| Priority | thirst before hunger; a started errand is finished | urgency scoring | keep while there are two needs |
| Water and food | unlimited | runs out, regrows | change later, after sleep |
| Choosing a place | shortest reachable walk | habit, preference | keep |
| After drinking or eating | walks home | wander, work | placeholder |
| Sleep | none | sleep at night | **next** |
| Title screen | world frozen | runs in background | keep |
| Following | moving the camera lets go | camera offset while following | keep |
| God camera | starts 55 m away, 10 to 150 m; follow looks down at 0.75 rad or more (`god_camera.gd`, `main.gd`) | fixed angle | judge in play |
| Camp | trees cleared within 17 m of the start (`scenery.gd`) | per-building clearings | placeholder |
| Saving | on pause, title, quit and every 30 s; one world (`save_game.gd`) | several worlds | keep |
