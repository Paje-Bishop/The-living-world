# The Living World

A god game and life simulator, built in Godot 4.8 (Compatibility renderer).

## Play on a Mac
Download `TheLivingWorld-mac.zip` from the latest release, unzip it, right-click the app and choose **Open**.

## Controls
| | Walking | God View |
|---|---|---|
| Move | WASD (Shift faster) | WASD |
| Look | mouse or arrows | drag or arrows |
| Zoom | | scroll, pinch or Q/E |
| Other | Space jump (as yourself); E drink or eat, R pick up, put down or wedge into a tree (as someone) | |

Tab (or G) switches view. Esc pauses.

In God View, buttons at the top pause, step and change the speed of time. Click a person for their card, with Follow and Close buttons. Moving the camera yourself stops following. Click the spring or the berry bush (or press B to jump to them) to see who is heading there and who used it last. The bush holds three servings and ripens another every eight game hours; water never runs out. Esc closes a card.

People with nothing pressing stop to greet each other, and later wave to someone they remember meeting.

To walk as someone, open their card and press P or click Possess. P or Tab lets go, and they carry on from where you left them. They get hungry and thirsty while you lead them: stand at the spring or the berry bush and press E to drink or eat. It takes as long as it does for anyone, you stand still until it is done, and P or Tab drops it unfinished. Someone who is eating, drinking or asleep cannot be taken over until they finish.

It rains once a day, by day. People caught out get wet, and with nothing pressing they walk to a nearby tree and wait it out; thirst and hunger still come first. Getting wet does them no harm yet. Select someone under a tree to see them through the leaves.

Fallen branches, broad leaves and slabs of bark lie near camp. Walking as someone, press R to pick one up or put it down. They carry one at a time, keep it when you let go, and set it down to drink, eat or sleep. Click one in God View to see what it is and who handled it last.

**Roofs.** Small trees keep only the ground close to the trunk dry. Carry something to a trunk and a faint shape shows where R would put it. A slab of bark wedged there keeps the rain off on that side. A branch alone keeps nothing off, but a broad leaf laid on it does; a leaf with nothing under it slides off. Stand under it, or let go and watch someone else find it. People do not build on their own yet.

People walk home and sleep at night. With nothing pressing they sit, look around, or walk to the water's edge or the trees.

A save the game cannot use is never overwritten: it is kept beside the world file as `world.json.refused-N`. If it cannot be moved there, nothing is saved until the file has been moved away by hand, and the screen says so.

The numbers that decide how the world feels (day length, needs, walk speed, light) are in `scripts/sim/tuning.gd`.

## Testing
`godot --path . -- --selftest --shots=/some/folder` plays through the game, reports PASS/FAIL and saves screenshots.
Every push runs this, builds the Mac app and checks it on an Intel Mac runner. A release is published only if all pass.

**Not covered by automated tests:** frame rate on a real GPU, trackpad and mouse feel, and whether it is fun.

## Reviewing (agents)
Read the diff and the `screenshots` artifact from the workflow run. Log findings in the Notion Cross-Agent Log.
