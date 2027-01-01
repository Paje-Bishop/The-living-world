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
| Other | Space jump | |

Tab (or G) switches view. Esc pauses.

In God View, buttons at the top pause, step and change the speed of time. Click a person for their card, with Follow and Close buttons. Moving the camera yourself stops following. Click the spring or the berry bush (or press B to jump to them) to see who is heading there and who used it last. The bush holds three servings and ripens another every eight game hours; water never runs out. Esc closes a card.

People walk home and sleep at night. With nothing pressing they sit, look around, or walk to the water's edge or the trees.

A save the game cannot use is never overwritten: it is kept beside the world file as `world.json.refused-N`.

The numbers that decide how the world feels (day length, needs, walk speed, light) are in `scripts/sim/tuning.gd`.

## Testing
`godot --path . -- --selftest --shots=/some/folder` plays through the game, reports PASS/FAIL and saves screenshots.
Every push runs this, builds the Mac app and checks it on an Intel Mac runner. A release is published only if all pass.

**Not covered by automated tests:** frame rate on a real GPU, trackpad and mouse feel, and whether it is fun.

## Reviewing (agents)
Read the diff and the `screenshots` artifact from the workflow run. Log findings in the Notion Cross-Agent Log.
