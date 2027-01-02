# Swapping models

Drop a file here with one of these names and the game uses it instead of the built-in model.
No code changes. `.glb`, `.gltf` or `.tscn` all work.

| Name | What it is | Rough height |
|---|---|---|
| `pine` | conifer | 7 m |
| `oak` | broad leafy tree | 6 m |
| `birch` | slim pale tree | 6.5 m |
| `bush` | shrub | 1 m |
| `rock` | boulder | 1 m |
| `grass` | one tuft of grass | 0.5 m |
| `flower` | one flower | 0.35 m |
| `spring` | drinking spring | 0.3 m |
| `berries` | berry bush | 1 m |
| `branch` | a loose branch, lying along X, centred | 2 m long |
| `leaf` | one broad leaf, centred | 1.3 m long |
| `bark` | a slab of bark, lying flat, centred | 1.5 m long |
| `person` | a person (may include `idle`, `walk`, `drink`, `eat` animations) | 1.8 m |

Models should be Y-up, in metres, with the origin where they touch the ground.
Keep them light (trees under 3,000 triangles) so older computers stay smooth.
For distant trees add `pine_far`, `oak_far` or `birch_far`; without one, your model is used at every distance.

Textures in `assets/textures` can be replaced the same way: keep the file name.
