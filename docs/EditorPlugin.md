# Editor plugin
Is an editor panel for authoring a [[CustomInputMap]] .
## ProjectSettings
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
## The `InputMapEditor` Dock
Is a main screen/dock/inspector panel used to edit a `CustomInputMap` resource.
it is designed to look and feel like the built-in `InputMap` editor in the ProjectSettings.
### Host Mode
`host_mode` chooses where the panel appears.

The `InputMapEditor` control itself is independent of its host, `host_session.gd` stores the host that was built, written when the plugin attaches and when it rehosts. 
A change to `host_mode` while the plugin stays enabled builds the new host in place, detaches the panel it from its old host, and attaches to the new host, dirty maps are kept across that move.

**Dock.** 
  A Godot 4.7 `EditorDock`, any slot, and it can float. The default slot is the bottom.
  
**Main screen.** 
  A tab next to 2D, 3D, and Script. The tab is named Input Map.
  
**Inspector.** 
  `inspector_plugin.gd`, an `EditorInspectorPlugin` for a `CustomInputMap`.
## Export
`export_plugin.gd` reads `.exportignore`. The pck keeps `systems/`, which is [[Runtime]], and `ui/`, which a game may instance. The plugin entry, `test/`, the README, and `docs/` stay in the repository. `docs/screenshot.jpg` is a picture of this editor.
## Logging
`settings/logging.gd` is the backend [[Runtime]] describes. The settings copier logs here when a copy between the resource and `ProjectSettings` fails.

