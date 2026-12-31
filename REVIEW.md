# How to review this project (ChatGPT and other agents)

Everything needed is in this public repository and the Notion Cross-Agent Log.

| Look at | For |
|---|---|
| `git log`, latest release notes | what changed |
| `scripts/sim/world_state.gd` | the rules of the world |
| `scripts/` (the rest), `shaders/` | how it is shown and controlled |
| `tests/selftest.gd` | what is checked automatically, and what is not |
| `docs/*.png` | screenshots of the latest build |
| `ARCHITECTURE.md` | where new things should go |

Run it: `godot --headless --path . --import && godot --headless --path . -- --selftest` (Godot 4.8).

Please report in the Notion log: bugs with steps to reproduce, rules that will not scale, missing tests,
and the next improvement you would pick. Say which of these you actually ran or looked at.

**Never verified so far:** frame rate and controls on the owner's 2015 Mac with real graphics.
