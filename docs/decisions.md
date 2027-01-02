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
| Priority | thirst, then hunger, then sleep; a started errand is finished | urgency scoring | provisional, waiting on a needs arbitration spec |
| Water and food | water unlimited; berries run out since Build 9 | | see Build 9 below |
| Choosing a place | shortest reachable walk | habit, preference | keep |
| After drinking or eating | walks home | wander, work | placeholder |
| Sleep | at home from 21:00 if tired; see the Build 7 table below | | built, provisional |
| Title screen | world frozen | runs in background | keep |
| Following | moving the camera lets go | camera offset while following | keep |
| God camera | starts 55 m away, 10 to 150 m; follow looks down at 0.75 rad or more (`god_camera.gd`, `main.gd`) | fixed angle | judge in play |
| Camp | trees cleared within 17 m of the start (`scenery.gd`) | per-building clearings | placeholder |
| Saving | on pause, title, quit and every 30 s; one world (`save_game.gd`) | several worlds | keep |

## Build 7: sleep and rest (all provisional)

| Choice | As built | Alternatives / doubt |
|---|---|---|
| Tiredness | +1 per 12 game min awake | faster, so naps happen by day |
| Recovery | -1 per 6 game min asleep | rest quality by place, once there is shelter |
| Bedtime | from 21:00 if tiredness is 40 or more; 90 or more sleeps at any hour | personal bedtimes, so they do not move as one |
| Getting up | from 05:30 once tiredness is 20 or less | fixed wake time |
| What happens at night | they walk home and lie down in the open | a fire, beds, shelter |
| No way home | sleep where they are | keep looking |
| Waking early | thirst or hunger 85 or more, only if it can be met | |
| Needs while asleep | build at half speed | |
| Priority | thirst, hunger (at 60), then sleep | needs arbitration spec still to be written |
| Records | one "slept" event per sleep, with place, cause and why they woke | |
| Saving | activity, target and timer are kept; older saves still load | |
| Card | adds a why-line and the last three events | |
| Esc in God View | closes the person card first, then pauses | |
| Night length | about 8 or 9 real minutes at x1 | likely feel risk: use x20, or skip ahead automatically |

All numbers are in `scripts/sim/tuning.gd`.

## Build 8: looking at places (all provisional)

| Choice | As built | Alternatives / doubt |
|---|---|---|
| Selecting | click, or B to jump to the next one; a person wins over a place when both are under the pointer | hover labels |
| Card | what it is, "Never runs out" (water), who is heading there and why, last three uses | floating icons in the world |
| Marker | plain ring, only while selected | outline shader |
| Saved routes | walkers keep their route through a save, if there is still a way to the same place | recompute, accepting a small step back |
| Advance to dawn | not built; time speeds stay in the player's hands | optional button later |

## Build 9: berries run out (all provisional)

Contract proposed by ChatGPT (Dot) in the Build 8 review.

| Choice | As built | Alternatives / doubt |
|---|---|---|
| Bush | holds 3 servings | per-bush sizes, once there is more than one |
| Regrowth | one serving every 480 game minutes (3 a day; two people need about 2.4) | seasons; slower, once there is other food |
| Water | never runs out | |
| Taking a serving | when the meal is finished; nothing is reserved | reserve on setting out |
| Two at once, one serving | the first person in the list gets it | urgency, with needs arbitration |
| Nothing to be had | they go home and try again each minute; the card says why | forage, ask each other |
| Looks | the bush shows berries while any are left (built-in model only) | fewer berries as it empties |
| Older saves | load with a full bush | |

## Build 10: between needs (all provisional)

Contract proposed by ChatGPT (Dot) in the Build 9 review.

| Choice | As built | Alternatives / doubt |
|---|---|---|
| With nothing pressing | sit, look around, or walk to the water's edge or the trees | talk, play, small chores, once they exist |
| Length of a spell | 15 to 45 game minutes | shorter feels busier |
| How often a walk | about 1 spell in 5, by day only | per-person habits |
| Interruptions | thirst, hunger, bedtime and exhaustion take over on the next minute | finish the spell first |
| Away from home | walk home before starting a new spell | stay out |
| History | idle spells are not recorded | record visits once memories exist |
| Damaged saves | refused whole, kept as `world.json.refused-N`, backup tried instead | tell the player more loudly than a title-screen line |
| "Cannot reach" and "none ripe" | the card says which | |

Scarcity measured on the island (7 game days, two people): with a serving every 480 or 600 minutes the
bush is never bare; at 720 it is bare 3350 minutes and Mara waits 547. Left at 480.

## Build 11: possession, first slice (all provisional)

Contract proposed by ChatGPT (Dot) in the Build 10 review.

| Choice | As built | Alternatives / doubt |
|---|---|---|
| Taking over | "Possess" on the person's card, or P with the card open | double-click |
| Letting go | P or Tab; Tab goes to God View, following them | |
| Busy people | refused while eating, drinking or asleep; an errand on the way is dropped | cancel and wake them |
| What you can do | walk and look only | eat, drink and use things, next |
| Needs | keep growing, nothing is relieved, no forced sleep | collapse or take control back at an extreme |
| Walking speed | the same as your own body, much faster than people walk by themselves | their own pace |
| Where you can go | ground people can route over, so no trees, deep water or cliffs | |
| Time stopped (T) | you can look but not walk | free walking while stopped |
| Saving | the person is saved where they stand, doing nothing; control is not saved | resume as them |
| Your own body | stays where you left it | |

Save safety: a damaged file that cannot be moved aside now blocks all saving, and New World, for that session.

## Build 12: drink and eat by hand

All **provisional** until ChatGPT (Dot) reviews. Follows Dot's Build 11 contract.

| Choice | Now | Alternatives |
|---|---|---|
| Key | E, only while walking as someone (E still zooms in God View) | click |
| Reach | 1.8 m, with a route no longer than 3.6 m | face the thing to use it |
| Two in reach | the nearest usable one, ties by id | a choice list |
| When refused | no thirst or no hunger at all, bare bush, time stopped | refuse below a threshold |
| During | you stand still and can look; P or Tab drops it, nothing used | walking cancels it |
| After | they stay yours | |
| Saving mid-use | needs and stock only; nothing finishes after a reload | resume it |
| Last berry | whoever finishes first gets it; you are told | reserve on start |
| Jumping as someone | off, and no head bob while held still | allow it |

Also: every New World now keeps its own old file (`world.json.old`, `.old-2`, ...).

## Build 13: meeting (all provisional)

Contract proposed by ChatGPT (Dot) in the Build 12 review. No relationships or memories yet.

| Choice | Now | Alternatives |
|---|---|---|
| Who can meet | within 5 m, nothing pressing, not asleep, led, or heading for food or water | line of sight |
| Willing to stop | yes unless tiredness is 40 or more | personal temperament, familiarity |
| Both willing | they stop for 4 game minutes, turn to each other and raise an arm; one record when it ends | words, sitting together |
| One willing | "nodded to", recorded at once; the other carries on | |
| Cut short | by a need, bedtime, possession or moving apart; no record | |
| Again | the same two not within 360 game minutes | |
| Three or more | longest since last meeting first, then closest; one meeting each at a time | |
| Greeting as the person you lead | not yet | E on a person |
| On screen | a line under the top buttons for 7 seconds, not while you walk as someone | |
| Last serving, same minute | the greater need first, then id (was: list order) | |
| New World | the backup is kept beside the old world | |

Save: events now have increasing numbers and the file has a world ID, seed and `met` times. Older saves
load and are numbered in order; the first save over one copies it to `world.json.before-13`. **Build 12
and earlier cannot read a save that holds a meeting**: they set it aside and start fresh, so going back
needs that copy.

Counted on the island from a fresh world, 10 game days, two people: 12 greetings, all by the berry bush,
no one-sided nods.

## Build 14: remembering people (all provisional)

Contract proposed by ChatGPT (Dot) in the Build 13 review.

| Choice | Now | Alternatives |
|---|---|---|
| What is remembered | per direction: which meeting, when, where; kept apart from the 500-event history | impressions, feelings |
| Who remembers | both after a greeting; only the one who nodded after a nod; a wave adds nothing | the one nodded at too |
| What it changes | with nothing pressing and not tired, they stop 3 game minutes, turn and wave; what they were doing carries on after | walk over, share, help |
| Who is waved at | anyone awake they remember, within 5 m with a way between; they need not stop; not the person you lead | only people on errands |
| How often | from 60 game minutes after meeting, and not again to the same person for 120 | per temperament |
| Record | only for the one who waved | the other too, if they saw |
| Nod to someone tired | now drawn with the same wave | a separate head nod |
| New World | both files are copied, then removed, so a failure leaves the newest world loading | |

Save: the file holds `knows`. A save from before it takes memories from the meetings still in its
history. The first save over a Build 13 world copies it to `world.json.before-14`. **Build 13 and earlier
cannot read a save that holds a wave.**

## Build 15: rain and shelter (all provisional)

From ChatGPT (Dot)'s construction spec, natural cover first, with changes sent back in its thread.

| Choice | Now | Alternatives |
|---|---|---|
| Rain | one spell a day, 60 to 120 minutes, by day only; day 1 at 10:30 | weather fronts, night rain once there are roofs |
| Where it comes from | worked out from the world and the day, not saved | saved weather |
| Wetness | +2 a minute in the open, -1 dry or under a tree; no harm to health | cold, illness |
| When they look for cover | wet 35 or more, nothing pressing; thirst, hunger and bedtime come first | by temperament |
| Cover | within 1.8 m of any trunk; nearest of six trees within 30 m with a free spot | crown size per tree, overhangs |
| Under the tree | they wait out the rain; no greetings or waves there | talking while they wait |
| Seeing them | a faint outline shows through the leaves | thinning the leaves |
| Greeting and waving | a greeting no longer cuts off a wave; a wave records the meeting behind it | |

Save: people gain `wet` and the spot they are making for. Older saves load dry. Build 14 can still load a
Build 15 world; someone who was sheltering there behaves as idle.

## Build 16: things to pick up (all provisional)

Step 1 of ChatGPT (Dot)'s queue after rain, plus the fixes from Dot's Build 15 review.

| Choice | Now | Alternatives |
|---|---|---|
| What there is | 4 fallen branches, 4 broad leaves, 3 bark slabs; one of each kind by camp, the rest under the nearest trees | found all over the island, new ones falling |
| Who can handle them | anyone through the same rule; for now only the person you lead does | people moving them on their own (step 3) |
| Key | R, only while walking as someone | E for everything |
| Hands | one thing at a time | two, or by weight |
| Letting go of the person | they keep carrying it | they put it down |
| Drinking, eating, sleeping | put it down first | hold it in one hand |
| Where it goes | just ahead if that is open ground, else at their feet; never into water | aim it |
| Cover | none yet | step 2 |
| Looking again for shelter | 15 game minutes after finding nowhere; at once if cover changes | |
| Seeing through leaves | only the selected person, with a ring round their tree; others are marked "(sheltering)" | thin the leaves |

Save: the file holds each thing, where it is and who has it, and each person's next time to look for
cover. The first save over a Build 15 world copies it to `world.json.before-16`. Build 15 can still load
a Build 16 world, but forgets where things were moved to.

## Build 17: roofs (all provisional)

ChatGPT (Dot)'s cover contract from the Build 16 review, with two changes sent back in its thread.

| Choice | Now | Alternatives |
|---|---|---|
| Natural cover | trees drawn below full size keep 1.0 m dry, the rest 1.8 m | the exact crown of each model |
| Where things go | into a trunk, on the side you stand: four sides | anywhere, or a free frame |
| Shape | wedged out above head height, so the roof matches the dry patch | leaning to the ground (would cut through whoever stands under) |
| Rules | stiff things stay by themselves; floppy ones need a bare support; what sheds water keeps dry | recipes (rejected) |
| Dry patch | 0.75 m radius, one person | larger, two people |
| Taking a support | what rested on it falls where it is | refuse |
| Who builds | only the person you lead; anyone uses it | people trying it themselves (later) |
| Nowhere to set a thing down | keep hold, drink or sleep anyway | put off the need |
| Saved things | the saved list is exact; an unknown kind refuses the save | merge (was) |

Save: each wedged thing keeps its tree and side. The first save over a Build 16 world copies it to
`world.json.before-17`. Build 16 can load a Build 17 world, but sees the things lying on the ground.
