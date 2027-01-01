# How it is put together, and how to make it prettier later

**The one rule:** `scripts/sim/` is the truth (time, people, needs, events). It never touches meshes,
materials or cameras. Everything you see only *reads* it. Replace any picture and the life simulation is untouched.

| To upgrade | Change | Game logic affected |
|---|---|---|
| A tree, rock, spring or flower | drop a file in `assets/models` | none |
| A person | `assets/models/person.glb` with `idle`, `walk`, `drink`, `eat`, `sit`, `sleep` animations | none |
| Surfaces | replace a file in `assets/textures` with a sharper one | none |
| Lighting and water | `shaders/`, `_light_for_time()` in `main.gd` | none |
| Stronger computer | switch `renderer/rendering_method` to `forward_plus`, add a higher quality setting | none, but shaders need a visual check |

Avoid: putting a rule (thirst, age, who is where) inside a model, animation or scene file.
