# Phantom Camera Confiner 2D

A drop-in **Cinemachine `Confiner2D`** for [Phantom Camera 2D](https://github.com/ramokz/phantom-camera) on Godot 4.

One camera, many colliders: the viewport **never leaves the composite region**, and it follows the player smoothly —
no cuts, no getting stuck.

> Godot 4 · GDScript · MIT

[中文说明](README.md)

---

## Features

- **Composite regions** — put any number of `CollisionShape2D` under one `Area2D` to build L-shapes, cross shapes, corridors. Overlapping/adjacent regions are merged, so the camera never gets stuck in a seam.
- **Exact, not sampled** — the feasible area is computed with separable morphological erosion, so every single frame stays inside the region.
- **Smooth** — second-order critically damped spring (Unity `SmoothDamp`), steady state is 1:1 with the player and velocity stays continuous.
- **Respects your camera settings** — the script only points `follow_target` at an internal proxy. `follow_mode`, `follow_offset`, dead zone, `follow_damping`, `lookahead`, tween — all untouched. Dead zone / lookahead are *read* and converted into extra boundary margin.
- **Multi-camera switching** — the switcher only changes `priority`; activation and tweening stay in the plugin.
- **Editor-safe** — node slots use `@export_node_path` type filters, plus runtime type validation with clear errors.

## Why not the built-in `limit`?

Phantom Camera's limit is `left/top/right/bottom`; `update_limit_all_sides()` calls `get_rect()` on any shape,
collapsing everything into one axis-aligned box. It can only describe **a single rectangle**.

For an L-shaped room or "hall + shaft", you'd be forced into multiple cameras with priority switching — which is
exactly where hard cuts come from.

## Install

1. Install **Phantom Camera 2D** (`AssetLib` or GitHub). Tested with `0.11.0.3`.
2. Copy `addons/pcam_confiner/` into your project's `addons/` folder. No plugin activation needed.
3. Make sure each confined camera uses `follow_mode = Framed` (recommended), `Simple` or `Glued` — **not** `None`.
   Remove any `limit_target` from those cameras.

## Usage 1 — single camera, composite region

```
MainPhantomCamera2D (PhantomCamera2D)
└── Confiner2D (PhantomCameraConfiner2D)
    region_paths = [../Regions/RoomStartArea2D, ../Regions/CorridorArea2D, ...]
```

Add a `Node2D` with `phantom_camera_confiner_2d.gd` under the camera, fill `region_paths` with your `Area2D`s
(leave it empty to auto-collect all `Area2D` under the scene root). Done.

## Usage 2 — multiple cameras, zone switching

```
SceneRoot (PhantomCameraZoneSwitcher2D)
├── ZoneA (PhantomCameraZone2D)   pcam_path = ../CamA, region_paths = [../Regions/RoomA]
├── ZoneB (PhantomCameraZone2D)   pcam_path = ../CamB, region_paths = [../Regions/RoomB]
├── CamA (PhantomCamera2D) → Confiner2D
├── CamB (PhantomCamera2D) → Confiner2D
└── Player
```

The switcher raises the `priority` of the camera whose region contains the player. Tweening is left to the plugin.

## Parameters

### PhantomCameraConfiner2D

| Name | Default | Description |
|---|---|---|
| `pcam_path` | empty | Camera to confine. Empty = parent camera |
| `player_path` | empty | Player node. Empty = `"Player"` group / first `CharacterBody2D` |
| `region_paths` | empty | `Area2D` or `CollisionShape2D`. Empty = all `Area2D` under scene root |
| `follow_offset` | `(0, -80)` | Desired screen-center offset from the player (independent of the camera's own offset) |
| `smooth_time` | `0.25` | Follow smoothing (s). `0.15` = snappy, `0.3` = cinematic |
| `shrink` | `(0, 0)` | Pixels the view may overflow the region. Increase when corridors are narrower than the view |
| `extra_margin` | `(0, 0)` | Extra safety margin (noise / shake) |
| `respect_dead_zone` | `true` | Convert Framed dead zone into boundary margin |
| `respect_lookahead` | `true` | Convert `lookahead_max_value × lookahead_time` into boundary margin |
| `debug_log` | `false` | Print rects and feasible area (with connected-component count) |

### PhantomCameraZoneSwitcher2D

| Name | Default | Description |
|---|---|---|
| `zone_paths` | empty | List of `PhantomCameraZone2D`. Empty = all zone children |
| `player_path` | empty | Player node |
| `priority_boost` | `20` | Added on top of the highest base priority of all zones |
| `debug_log` | `false` | Print switching |

### PhantomCameraZone2D

| Name | Default | Description |
|---|---|---|
| `pcam_path` | empty | The camera of this zone (relative to the zone node) |
| `region_paths` | empty | Region of this zone |
| `priority_bonus` | `0` | Tie-breaker when multiple zones contain the player |

## How it works

With `U` = union of region rects, `V` = half viewport, `M` = dead-zone/lookahead margin:

```
camera center must satisfy:  c ∈ U ⊖ (V ⊕ M)
```

`V ⊕ M` is still an axis-aligned rectangle, so the erosion is separable into an x pass and a y pass
(cut into strips → **merge intervals** → inset both ends). Merging is what keeps adjacent rooms connected.

The target is the nearest point of the feasible area (1-Lipschitz, so continuous), the position is advanced with a
critically damped spring, velocity is recomputed from actual displacement (so hugging a wall doesn't accumulate
phantom momentum), and the result is projected once more at the end of the frame.

See [docs/algorithm.md](docs/algorithm.md) for the derivation.

## Demo

Clone, put Phantom Camera into `addons/phantom_camera/`, open the project root in Godot, press **F5**.

| Scene | Content |
|---|---|
| `demo/confiner_free_move_2d.tscn` | One camera, 4 regions (start room / narrow corridor / L-shaped hall / shaft) |
| `demo/confiner_zone_switch_2d.tscn` | Two cameras (zoom 1.5 / 2.5), two zones, automatic switching |

`WASD` / arrows to move, `Shift` to sprint.

## FAQ

**Camera freezes then teleports?**
Check the "connected blocks" count in `debug_log`. If it's > 1, the corridor is narrower than the viewport —
the feasible area is genuinely disconnected and no algorithm can pass through without showing the outside.
Widen the seam, increase `shrink`, or lower the zoom.

**The view occasionally shows outside the region near edges?**
You have `lookahead` enabled without `lookahead_max`, or a noise emitter. Add `extra_margin`.

**Camera lags behind the player?**
Turn off the camera's `follow_damping` (this script already smooths), or lower `smooth_time` to `0.05–0.1`.

**Can't select a node in the inspector?**
The slot filters by type: camera slots accept only `PhantomCamera2D`, region slots only `Area2D` /
`CollisionShape2D`, zone slots only `PhantomCameraZone2D`.

## Compatibility

| Item | Version |
|---|---|
| Godot | 4.1+ (uses `@export_node_path`), tested on **4.7.1** |
| Phantom Camera | 0.11.x, tested on **0.11.0.3** |
| Language | GDScript |

## License

[MIT](LICENSE). Phantom Camera 2D is by [Marcus Skov (ramokz)](https://github.com/ramokz/phantom-camera), also MIT;
its source is not bundled here.
