# OpenUI Spatial

OpenUI Spatial is an experimental Godot 4 renderer for a bounded subset of
OpenUI Lang. It turns parsed OpenUI components into native Godot `Control`
nodes, supports incremental text streaming, keeps evaluation inside a
host-owned component and action allowlist, and can display that interface on a
clickable 3D panel.

This is a project implementation, not an official OpenUI SDK. Its authored
fixtures are a small regression subset; they do not establish complete OpenUI
Lang conformance.

## Interactive rover demo

The first F5 launch offers a full-screen **Rover guide**. Choose **Start guided
rover demo** to follow the three in-scene prompts, or **Skip to Build**. The
**Rover guide** in the Build toolbar reopens it at any time. In Build, **Start
rover demo** opens the same full-screen native scene without tutorial prompts. Type a short field note or use the real Engage/Park and Scan controls;
the note, wheel movement and mast respond to the local OpenUI replay. **Back to
Build** restores the workspace, and Docs, Components, Fixtures, Source and
Render Targets open their own full pages. The rover, lighting, terrain and rocks
are Godot 3D geometry, not a flattened picture. The lunar surface uses a
generated local albedo and CC0 ground helpers; see
[terrain attribution](assets/lunar_regolith/ATTRIBUTION.json).

## Run the demo

1. Open this folder in Godot 4.8 or later.
2. Press **F5**. Start the optional guide or choose **Skip to Build**.
3. In Build, click **Start rover demo** to enter the full-screen local rover replay. When **Focus scene input** becomes available, use it and type a new field note. The note changes on the real 3D rover while the fixture is still streaming and remains when the replay finishes.
4. Choose **Full stage** for the larger, clickable world-space console. Use **Back to workspace** or Escape to return. The standalone test scene remains available at `demo/main.tscn`.

The example cards load four actual local OpenUI fixtures into the Godot renderer.
**Fixture source**, **Components** and **Docs** expose source-backed, read-only
inspectors. **Render Targets** reflects only the two surfaces implemented here:
Godot's native Control tree and its world-space SubViewport. This workspace does
not produce web, mobile, visionOS, or Unreal builds.

The demo replays the local `examples/rover_console.oui` fixture in 24-character
chunks, paced across frames. It shows a native Control tree before the fixture
is complete and pauses for a visible 2.5-second field-note interaction window
while the rest of the replay is still pending. The interface is rendered in a
`SubViewport`, displayed on a 3D quad, and connected to rover state and
allowlisted actions. This is a deterministic local fixture replay, not a live
model response.

## Use the renderer

Add `addons/openui_spatial/openui_stream_renderer.gd` to a `Control` host or
instantiate it from a script. This minimal example renders the bundled
dashboard program:

```gdscript
const Renderer = preload("res://addons/openui_spatial/openui_stream_renderer.gd")

func _ready() -> void:
    var renderer = Renderer.new()
    renderer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(renderer)
    var source := FileAccess.get_file_as_string("res://examples/basic_dashboard.oui")
    renderer.set_response(source, true)
```

Register any host-specific components and actions before loading a program:

```gdscript
var renderer = Renderer.new()
add_child(renderer)
renderer.register_component("StatusBadge", schema, create_badge, update_badge)
renderer.register_action("StartMission", action_schema, start_mission)
renderer.set_response(openui_source, true)
```

For streamed responses, call `push_chunk(text)` as text arrives and
`finish_stream()` once at the end. `set_state(name, value)` updates a state
binding and re-evaluates the current snapshot. The renderer emits
`state_changed`, `action_event`, and `diagnostics_changed` signals.

`OpenUIWorldPanel3D` hosts the renderer on a world-space surface and forwards
pointer and keyboard input into its `SubViewport`. It enables physics object
picking on the host viewport so its `Area3D` hit target can receive ray input.

## Checks

The project-authored checks cover layout and resizing, partial program state,
state actions, and equivalence between batched parsing and several chunk sizes.
Run them from this folder with Godot installed:

```sh
godot --headless --path . --script res://tests/renderer_layout_test.gd
godot --headless --path . --script res://tests/stream_subset_test.gd
godot --headless --path . --script res://tests/world_panel_streaming_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/workspace_test.gd
```

The workspace check verifies real key forwarding, live rover output, all four
fixture cards, source inspection, and stage resizing. The parser check verifies that a partial string literal is not
committed as a state default. The world-panel check verifies that the native UI
appears before replay completion, a focused field keeps its identity and state
through later stream updates, the value reaches a 3D rover label, and a
rendered allowlisted action changes rover state. These are project-authored
checks, not visual sign-off or official OpenUI conformance results.

The fixture files under `tests/fixtures/` were authored for this project. These are not the complete upstream fixture suite, so this project
makes no full language conformance claim.

## Current boundaries

- Evaluation is constrained to the parser's supported expression subset and
  components/actions registered by the host.
- This does not execute model-provided GDScript or arbitrary functions.
- Attribution for the upstream OpenUI language specification are in `addons/openui_spatial/THIRD_PARTY_NOTICES.md`.
- Upstream fixture coverage, full editing support, and broad accessibility
  behavior still require dedicated validation.
- If you package the desktop app through Godot, include `*.oui` and `README.md`
  in the non-resource export filters so the bundled source and docs remain available.
