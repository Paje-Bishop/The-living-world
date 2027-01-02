class_name Tuning
extends RefCounted
## Every number that decides how the world feels, in one place.
## These are agent defaults until Claude and ChatGPT have reviewed them together.

# ---- Time ---------------------------------------------------------------
const START_MINUTE := 8 * 60
## At x1, one real second is this many game minutes (so a day lasts 24 real minutes).
const MINUTES_PER_SECOND := 1.0
## Speeds offered by the time controls.
const SPEEDS := [1.0, 5.0, 20.0]
## Hours, 24-hour clock.
const SUNRISE := 5.5
const SUNSET := 20.0

# ---- Light --------------------------------------------------------------
const NIGHT_LIGHT := 0.55
const DAY_LIGHT := 1.45
const NIGHT_AMBIENT := 1.5
const DAY_AMBIENT := 1.05

# ---- People -------------------------------------------------------------
const WALK_SPEED := 1.6  # metres per game minute
const REACH := 1.8  # metres from a spring or bush to use it
## Each need grows over time and is met at one kind of place. Order is priority.
## "every" is game minutes per point, "at" is when they go, "minutes" is how long meeting it takes.
const NEEDS := {
	"thirst": {"every": 10, "at": 60, "relief": 45, "minutes": 3, "place": "water", "going": "walking to water",
		"doing": "drinking", "searching": "looking for water", "done": "drank"},
	"hunger": {"every": 20, "at": 60, "relief": 50, "minutes": 10, "place": "food", "going": "walking to food",
		"doing": "eating", "searching": "looking for food", "done": "ate"},
}

# ---- Berries -------------------------------------------------------------
## Servings a bush holds, and game minutes for one to ripen again. Water never runs out.
const BERRY_STOCK := 3
const BERRY_REGROW := 480

# ---- Rest ----------------------------------------------------------------
## Tiredness runs 0 to 100, like the needs above.
const TIRE_EVERY := 12  # game minutes awake per point
const SLEEP_EVERY := 6  # game minutes asleep per point recovered (about 8 hours from 80)
## The night, when a tired person goes home to sleep. Hours, 24-hour clock.
const BEDTIME := 21.0
const BED_TIRED := 40  # tired enough to go to bed at night
const EXHAUSTED := 90  # this tired, they sleep whatever the hour
const WAKE_TIRED := 20  # in daylight they get up once this rested
const WAKE_NEED := 85  # thirst or hunger this strong wakes a sleeper
const SLEEP_NEED_SLOWDOWN := 2  # needs build this many times slower asleep

# ---- Between needs -------------------------------------------------------
## With nothing pressing, a person sits, looks around or takes a short walk. Game minutes per spell.
const IDLE_MIN := 15
const IDLE_MAX := 45
## About one spell in this many is a walk to a landmark, by day only.
const STROLL_ONE_IN := 5

# ---- Meeting -------------------------------------------------------------
## Two people with nothing urgent who come this close may acknowledge each other. Metres.
const NOTICE := 5.0
const GREET_MINUTES := 4
## The same two do not do it again for this many game minutes.
const MEET_AGAIN := 360
## Someone with nothing pressing stops a moment to wave to a person they remember. The wave
## (also the nod to someone who does not stop) holds them this many game minutes.
const HAIL_MINUTES := 3
const HAIL_AFTER := 60  # game minutes after meeting before it is worth a wave
const HAIL_AGAIN := 120  # and before they wave to that person again

# ---- Rain ----------------------------------------------------------------
## One spell a day, by day only: nobody has a roof to sleep under yet.
const RAIN_FIRST := 10 * 60 + 30  # minute of day 1, so a new world sees it early
const RAIN_EARLIEST := 9 * 60  # on later days it starts some time in the next eight hours
const RAIN_WINDOW := 8 * 60
const RAIN_MIN := 60
const RAIN_MAX := 120
## Wetness runs 0 to 100: up this much a minute in the open, down one a minute when dry.
const WET_RATE := 2
const WET_SEEK := 35  # with nothing pressing, they go to stand under a tree
const CANOPY := 1.8  # metres from a big tree's trunk that stay dry
const CANOPY_SMALL := 1.0  # and from a small one's (drawn below full size)
const SHELTER_SEARCH := 30.0  # how far off they will look for a tree
## Game minutes before looking again, after finding nowhere dry.
const SHELTER_RETRY := 15

# ---- Loose things --------------------------------------------------------
## What can be picked up. "look" is what anyone can tell by seeing one. The rules for
## building come from the two properties alone: a stiff thing stays where it is wedged, a
## floppy one needs a bare support under it, and one that sheds water keeps the ground dry.
const PIECES := {
	"branch": {"name": "fallen branch", "look": "Long and stiff", "stiff": true, "sheds": false},
	"leaf": {"name": "broad leaf", "look": "Wide, thin and floppy", "stiff": false, "sheds": true},
	"bark": {"name": "slab of bark", "look": "A broad, stiff slab", "stiff": true, "sheds": true},
}

# ---- Roofs ---------------------------------------------------------------
## Things are wedged into a trunk from one of its four sides, above head height.
const ROOF_REACH := 2.2  # how near the trunk you must stand
const ROOF_OUT := 1.2  # from the trunk to the middle of the dry patch
const ROOF_DRY := 0.75  # radius of the patch a roof keeps dry

# ---- Camera and saving ----------------------------------------------------
## While following someone the camera looks down at least this steeply (radians).
const FOLLOW_PITCH := 0.75
const AUTOSAVE_SECONDS := 30.0

# ---- Graphics presets: Low, Medium, High ----------------------------------
const RENDER_SCALE := [0.65, 0.85, 1.0]
const GRASS_RANGE := [22.0, 45.0, 65.0]
const BUSH_RANGE := [40.0, 90.0, 110.0]
const TREE_DETAIL_RANGE := [22.0, 48.0, 64.0]
