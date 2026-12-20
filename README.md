# Layered Input Addon for Godot

![screenshot.jpg](docs/screenshot.jpg)

I was working away on my game, and ran into a puzzle on how to manage the input.

It came about because the escape key has many many different purposes depending
on which nodes are visible, and I wanted to change what happens when I press the key.

It could be asking to quit, toggle the menus, or go back through the menus.

The existing node tree heirarchy was not an appropriate abstraction for what I
was wanting, and its not the first time I have run into problems trying to use
the `SceneTree`.

So I created an `InputManager` autoload. It keeps itself the last child of the
root. Godot walks `_input` from the last child back toward the first, so this
branch is the first entry point among the root's children.

The `InputManager` holds a `ResponderTree`. The root of that tree is a
`Responder`, and the other responders hang under it. They are records, not
nodes in the scene.

A `Responder` can hold a `CustomInputMap`. While `active` is set and
`input_map` is set, the tree merges that map.

`CustomInputMap.actions` maps an action name to an `InputAction`, or to `null`
when the name is reserved and still has no events. An `InputAction` stores the
deadzone and the ordered events, the same pair an engine action stores.

## How it works:

Adding or removing a responder, or turning its `active` flag on or off, updates
the walks at that change. A change to the map, the flag, or the membership
queues one compose when the contributed names change. The engine `InputMap`
waits until idle, and that compose rewrites the names the edit touched.
Callers own layer lifetime (context, UI, agents).

> [!NOTE] It's important to note that any nodes processing input must only reference
actions which are valid, or errors will be received in the console.

This gives us a layerable input map which is easily modifiable at runtime by
re-arranging and managing the responder-tree.

The autoload is the scene node this system adds. It forwards four viewport
passes: `_input`, `_shortcut_input`, `_unhandled_key_input`, and
`_unhandled_input`. The `_input` walk runs before the root's other children.
The other three walks run on the later passes, after the GUI has seen the
event. A callback marks the viewport handled to stop that pass.

Each slot holds one callable, and that callable can target an object in the
main tree. Walk order is the priority, and the last child is read first.

I believe this is similar to how other engines do things using pseudo trees, and
whatever.

## Making it easier:

Editing the `CustomInputMap` resource in the inspector was a real PITA, there is no
way I was going to spend the time to replicate the engine UI, so I got Grok to
port it from the engine code, and spent far too much time making it nicer.

The `InputMapEditor` plugin can be a dock, custom inspector, or a main screen plugin.

It's been a day so I'm sure there will be bugs, but the interface code is secondary
to the functionality. I just wanted the same experience as what the editor provides.

## Features

- **`CustomInputMap` / `InputAction`** — serializable action-layer resources
- **`InputManager` + `Responder`** — runtime merge of active maps onto the engine `InputMap`
- **`InputMapEditor`** — a control for editing the `CustomInputMap`
- **Editor plugin** — as either a dock panel, a main screen, or an inspector. requires enable/disable

## Project Settings

Prefix: `input_map_editor/` (Project → Project Settings → General, search “input map”).

| Setting | Default | Notes |
|---------|---------|--------|
| `host_mode` | Dock | Enum: **Dock** · **Main screen** · **Inspector**. |
| `auto_raise` | `true` | Focus dock / main screen when a map is selected. |
| `default_deadzone` | `0.2` | Deadzone a new action starts from. The editor and a running game both read this key. |
| `default_toggle_deadzone` | `0.5` | Deadzone a toggle-style row starts from. |
| `panel_min_height` | `280` | Min height for dock / inspector editors. |

## Requirements

**Dock** uses Godot 4.7+ `EditorDock` + `add_dock` with vertical, horizontal, and floating layouts (not the older bottom-panel-only API).

## Install

1. Copy this folder into the project as `addons/enetheru.layered-input`. Scenes and resources store that path.
2. Enable **Layered Input** under Project → Project Settings → Plugins. That loads the editor. The autoload is a separate project setting.
3. (Optional) Under Project Settings → Autoload, add `InputManager` with path `res://addons/enetheru.layered-input/systems/input_manager.gd`. The script's class is `_InputManager`, so the autoload can take the name `InputManager`.

## Usage

### Edit a resource in the editor

Select a `CustomInputMap` in the inspector. The Input Map editor loads that resource. `host_mode` chooses the host: an `EditorDock` whose default slot is the bottom (it can float or sit in another slot), a main-screen tab named Input Map, or the inspector for the resource. Edits call `emit_changed()`, so Godot can save the `.tres`.

### Runtime layers

`responder.gd` has no `class_name`. Preload it. Assign `input`, `shortcut_input`, `unhandled_key_input`, or `unhandled_input` when the layer should handle an event. The autoload name in the sample is `InputManager`.

```gdscript
const Responder = preload("res://addons/enetheru.layered-input/systems/responder.gd")

var layer := CustomInputMap.new()
var jump := InputEventKey.new()
jump.keycode = KEY_SPACE
layer.add_action(&"jump")
layer.add_action_event(&"jump", jump)

var responder := Responder.new()
responder.input_map = layer
InputManager.add_responder(responder)
```

## Layout

[Files](docs/Files.md) lists which source file belongs to the runtime and which belongs to the editor plugin.

## Export

`export_plugin.gd` reads `.exportignore` and calls `skip()` on a matching path.
That file skips the plugin entry, the export plugin, `settings/`, `ui/`, this
README, and `docs/`. `settings/` includes `default_input_map.tres`, the stock
map on the root responder. `systems/` stays in the pck, and so do
`host_session.gd` and `inspector_plugin.gd`.
