# Jade Vanguard — Project & Agent Rules

Adapted from the Dao War `godot-mcp` bootstrap so this project stays a clean Godot 4.7.2 prototype. Dao War's AnimationPlayer hit-track rule does not apply here.

## 1. Engine & Workspace

- **Engine:** Godot `4.7.2` (Forward Plus, D3D12 on Windows).
- **Viewport:** `1280x720`, stretch mode `canvas_items`, stretch aspect `expand`, scale mode `fractional`.
- **Look:** Smooth HD cel-shaded chibi sheets. Linear texture filtering, 4x 2D MSAA, no pixel snap, no nearest filtering.
- **Main scene:** `res://scenes/HeroesWayStage.tscn`.
- **MCP:** `godot-mcp` on port `6505` (plugin `res://addons/godot_mcp/plugin.cfg` plus the three MCP autoloads). `.cursor/mcp.json` points at the local server and stays uncommitted.

## 2. Sprite Sheet Contract

Heroes and enemies are `AnimatedSprite2D` nodes. Frames are `256x256`. Animation names are exactly `idle`, `run`, `attack`, `hurt`, and `death`.

Combat hits are driven by `AnimatedSprite2D.frame_changed` when `frame == impact_frame` (exported per unit, default `2`). Replacing a placeholder sheet means swapping the `SpriteFrames` resource (or the PNG behind it). Do not retarget combat to `AnimationPlayer` timers.

`visual_scale` sizes a unit in the lane. The Glacier Dragon uses a large scale on the same 256 frame so a real boss sheet drops into the same node.

## 3. Git

- Commit only when the user asks, after GDScript syntax validation.
- Never commit `.cursor/`, `refs/` mockups, or `.godot/`. `refs/.gdignore` stays tracked so Godot does not import mockups.

## 4. Verification Before Calling a Build Playable

When the Godot editor is open on this project:

1. Validate changed scripts with `godot-mcp`.
2. Open `res://scenes/HeroesWayStage.tscn` and confirm the editor reports zero script or scene errors.
3. Play the stage, screenshot the march, the pack fight, a boss telegraph, a `RUN` retreat, and a revive countdown.
4. Stop the scene and confirm the output log has no runtime script errors.
