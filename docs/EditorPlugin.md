# Editor plugin

[[Runtime]] mounts each [[Responder]] and runs the game's input passes.

`plugin.gd` is an `EditorPlugin`. It authors a [[CustomInputMap]] while the Godot editor is open. Enabling the plugin loads the panel. Adding the `InputManager` autoload is a separate project choice.

The editor writes a saved layer. The runtime composes the engine `InputMap`.

## The control

`ui/input_map_editor.tscn` is `InputMapEditor`. It edits one `CustomInputMap`. It picks an action, listens for one `InputEvent`, and writes that event on the row. `ui/event_config_dialog.tscn` and `ui/event_listener_line_edit.gd` are that one-event edit, the same job as the engine's action map.

The scene uses calls a running game can make. That is why a game can instance the control, and why export keeps `ui/`. Opening the panel from the editor is this plugin's job. A game that instances the scene is using the control.

## Host

`input_map_editor/host_mode` chooses where the panel appears.

- **Dock.** A Godot 4.7 `EditorDock`, any slot, and it can float. The default slot is the bottom.
- **Main screen.** A tab next to 2D, 3D, and Script. The tab is named Input Map.
- **Inspector.** `inspector_plugin.gd`, an `EditorInspectorPlugin` for a `CustomInputMap`.

The desired host is the project setting. `host_session.gd` stores the host that was built, written when the plugin attaches and when it rehosts. Detach closes the host that session stored. It uses that stored host and leaves the project setting unread. A change to `host_mode` after the panel was built still closes the panel that is open. A change while the plugin stays enabled builds the new host in place, and dirty maps are kept across that move.

`auto_raise` brings the dock or the main screen forward when a map is selected. The default is on.

`panel_min_height` is the minimum height of the dock and of the inspector editor. The default is `280`.

## What a row is

A name at the project deadzone, ahead of any events, is stored as `null` on the map. That matches [[CustomInputMap]]. The inspector stores an empty [[InputAction]] when the property editor needs an object to draw. Both keep the name in the map.

`emit_changed` marks the `.tres` dirty, so Godot offers to save it.

When a scene shares the map, the inspector shows the action as linked. Make the map unique. An override on the action alone writes through to the shared map, so the row the editor showed as local stays the shared one.

## Deadzone

`default_deadzone` is `input_map_editor/default_deadzone`. The panel uses it when an action is created in the editor. A running game has no plugin options object, so `CustomInputMap` and `InputAction` read the same key through `EngineBridge.default_deadzone`. An absent key uses `InputAction.DEFAULT_DEADZONE`, which is `0.2`.

`default_toggle_deadzone` is the deadzone a toggle-style row starts from. It is `InputAction.DEFAULT_TOGGLE_DEADZONE`, `0.5`, the engine's habit for many `ui_*` binds.

One setting is the point. A new name in the editor and a new name at runtime start from the number the project chose.

## Settings

The prefix is `input_map_editor/`. `settings/input_map_editor_settings.gd` is `InputMapEditorSettings`, the resource the features read. `settings/settings.gd` copies that resource to and from `ProjectSettings`. A feature reads the options resource.

**host_mode**
  Dock, main screen, or inspector. Applied when the plugin attaches, and again when the setting changes while the plugin stays enabled.

**auto_raise**
  Brings the dock or the main screen forward when a map is selected. Default on.

**default_deadzone**
  The deadzone the panel uses for a new action. Default `0.2`, matching a new `InputAction`.

**default_toggle_deadzone**
  The deadzone a toggle-style row starts from. Default `0.5`.

**panel_min_height**
  The minimum height of the dock and of the inspector editor. Default `280`.

`auto_raise`, `panel_min_height`, `default_deadzone`, and `default_toggle_deadzone` update while the plugin is enabled.

## Export

`export_plugin.gd` reads `.exportignore`. The pck keeps `systems/`, which is [[Runtime]], and `ui/`, which a game may instance. The plugin entry, `test/`, the README, and `docs/` stay in the repository. `docs/screenshot.jpg` is a picture of this editor.

## Logging

`settings/logging.gd` is the backend [[Runtime]] describes. The settings copier logs here when a copy between the resource and `ProjectSettings` fails.
