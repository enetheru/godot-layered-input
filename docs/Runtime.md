# Runtime

This is the code a running game loads. [[EditorPlugin]] writes the `.tres` files in the editor. Gameplay events arrive through this side.

## Enablement

The project turns this side on by adding an autoload named `InputManager` whose script is `systems/input_manager.gd`. That name is what game code calls. The class in the script is `_InputManager`, because the autoload name already occupies `InputManager`. Enabling the plugin in the Plugins list loads the editor panel and leaves this autoload alone.

`InputManager` has two jobs, and both use the `ResponderTree` in `systems/responder_tree.gd`:

- Compose each active [[CustomInputMap]] into one engine `InputMap`.
- Distribute `InputEvent`s apart from the `SceneTree` layout.

[[InputManager]] is that autoload. [[Responder]] is one layer. [[InputAction]] is one row.

## Stock map

`settings/default_input_map.tres` is the `CustomInputMap` the tree assigns to the root responder, so a project has a base layer before game code adds one. The file sits in `settings/` beside the editor options. Those scripts configure the panel. This file is a map the game merges.

`EngineBridge.engine_baseline` in `systems/engine_bridge.gd` is the startup engine map. The first read calls `alias_from_engine`, which keeps the engine's event objects. A later compose uses that read, so it does not recapture the table it just wrote. `from_engine` is the copying snapshot. A name only the engine had stays as the engine's event. The stock map shares its events the same way. A name a gameplay responder defines replaces that row with a copy.

## Last child

Godot walks `_input` from the last child back toward the first, so the autoload stays the last child of the root. `_enter_tree` connects the parent's `child_order_changed`, deferred. `_on_parent_child_order_changed` calls `move_child(self, -1)` when this node is no longer last. The connect is deferred because the `SceneTree` is in the middle of adding nodes.

## Leaving the tree

`_exit_tree` disconnects that order signal and the pass signal, sets `tree` null, and calls `clear_default_input_map_cache()`. The engine `InputMap` remains in the state the last `EngineBridge.apply_to_engine` left, because teardown can run while that frame is still using those actions.

## Export and logging

`export_plugin.gd` keeps `systems/` and `ui/`. The plugin entry, `test/`, the README, and `docs/` stay in the repository.

`settings/logging.gd` is the backend. `settings/logging_builtin.gd` writes with `print`. A project may point `Backend` at another script. Nothing registers a global name for it, so another addon keeps its own backend. `settings/settings.gd` logs here when a copy between the options resource and `ProjectSettings` fails.

## Files

The runtime half of [[Files]] is the script list.
# Input Manager

[[Runtime]] is how a game turns this node on.

The autoload class is `_InputManager` in `systems/input_manager.gd`. A layer is a [[Responder]]. A layer's table is a [[CustomInputMap]]. This page is the runtime side. [[EditorPlugin]] writes the tables in the editor.

The autoload is the one node the viewport calls. It owns a `ResponderTree`. `add_responder` and `remove_responder` edit that tree. The layer record stays with its owner.

## The branch

This system keeps its own tree of layers, and one node in Godot's tree so the viewport will call it. The main scene graph stays the scene graph.

Godot delivers `_input` in reverse depth-first order. For any node it visits children from last to first, then the node itself. `_unhandled_input` and `_unhandled_key_input` are later passes. Controls sit between `_input` and `_unhandled_input`.

The autoload moves itself to the last child of the root. Among that parent's children this branch is the first entry point for events.

## Delivery

The manager implements `_input`, `_shortcut_input`, `_unhandled_key_input`, and `_unhandled_input`, in the order Godot already uses. Each pass calls `ResponderTree.dispatch` for that slot. The walk starts at the front, because the last child was stored at the far end of the parent list and the walk reads that list backwards. A callback marks the viewport handled to stop the pass. The pass copied the callables at the start, so the remaining calls stay on that copy.

`_on_passes_changed` enables a viewport callback while its walk has a record. `set_process_input` also stays on while any walk has a record, or while `ResponderTree.holds_input()` is set, so a held event can still be replayed. The other three callbacks follow their own walks.

### A held event

Only `_input` holds an event while a compose is open. When `holds_input()` is set and `delivering` is clear, the pass marks the viewport handled, awaits `wait_input`, sets `delivering`, and calls `viewport.push_input(event, true)`. `delivering` is cleared before that call returns, so the replay does not wait again. `is_action_delayed()` is `tree.delivering`. An event still waiting on the compose reports clear. The later three passes do not hold, because `_input` already kept them from running until the replay.

## Merged map

The link tree reads each contributing layer's `CustomInputMap` from that same front. `merge` is called with `overwrite` false, so a name the front wrote stays, including a name with no events, and the layer behind it is left unread. A name the front never writes still comes from the layer that writes it. A stock row shares the stock map's events. A gameplay row keeps its copy while the source events stay the same.

`request_patch` and `request_rebuild` queue one `call_deferred`. `request_rebuild` composes every name. A patch rewrites the names it was given. Membership walks update when the membership changes. The engine table waits until idle, so one frame can walk the new list against the previous table. The compose stays in progress through the engine write and the `input_map_changed` emit, so a listener that edits the tree from that signal waits for a later compose.

`effective_map` is the settled table. `EngineBridge.apply_to_engine` writes it. `Input.get_vector` reads the table the engine was given.

## Edits during a pass

A handler may mount a layer while an event is still being delivered. The stored walks rebuild at the change. The pass keeps the callables it copied at the start, so this key finishes on the tree that was current when it arrived. The next event reads the walk the handler left behind. Filling a slot, turning a record on, or adding a branch rebuilds the walks those records join, because the cache has no index for an insertion. Clearing a slot, turning a record off, or removing a branch erases those records and leaves the others in order.

## Later

A slot holds one callable. A list of targets on one slot waits until a layer needs more than one.

# ResponderTree

`systems/responder_tree.gd` is preloaded as `ResponderTree`. It registers no global class. [[InputManager]] owns the tree the viewport calls.

## One meaning

A frame can add a responder, silence one, and swap a map. Those edits are one change of meaning, so the engine sees one table.

## Walks

The walks are a cache. Chasing parent and child links on every event would repeat the walk the last membership change already knew.

## The front row

A menu in front clears jump by writing that name with no events. The compose keeps the menu's row.

# Responder

`systems/responder.gd` is one layer. It has no `class_name`. A caller preloads it:

`{gdscript} const Responder = preload("res://addons/enetheru.layered-input/systems/responder.gd")`

[[CustomInputMap]] and [[InputAction]] register global classes, because the editor and the inspector already treat them as resources. The public fields are a closed set. The record stays that size.

## The callable

A caller fills the passes it handles and leaves the others empty. The callable may forward to a target that already lives on the world or the UI. Adding the responder leaves that target where it is.

## Contribution

A child is a context of its own. An active child with a map stays in the table when its parent is inactive.

## Before the link

An edit made before the record is linked waits, because the tree pointer is empty. The pointer is written when the record is linked, and that is when the tree learns the edit.

# Custom input map

`systems/custom_input_map.gd` registers `class_name CustomInputMap`. A [[Responder]] holds one of these while it is active. [[InputManager]] merges the active maps and `EngineBridge.apply_to_engine` writes the result onto Godot's `InputMap`. Each row is an [[InputAction]], or a name reserved ahead of one. [[EditorPlugin]] is the panel that writes the `.tres`. The autoload's root responder contributes `settings/default_input_map.tres`.

## Names and rows

`actions` is a `Dictionary` from `StringName` to `InputAction`.

`null` reserves a name at the project deadzone, ahead of any events. `add_action` stores that when the new name is in that state, and returns `null`. The name sits in the map until events or another deadzone allocate an `InputAction`. An empty `InputAction` is the same reservation with an object the inspector can draw. Both keep the name in the map.

Calling `add_action` again on a live row updates the deadzone when it differs and appends the new events. It leaves the row in place.

`0.2` is `InputAction.DEFAULT_DEADZONE`. `0.5` is `InputAction.DEFAULT_TOGGLE_DEADZONE`, the engine's habit for many `ui_*` binds. A new row takes `EngineBridge.default_deadzone`, which reads `input_map_editor/default_deadzone`. An absent key uses `0.2`.

## Writing

The published methods are what listeners and the rebuild follow. An in-place write on `actions` stays with the caller.

`merge` folds another map in place. The same name is replaced wholesale when `overwrite` is true, which is the default, so a caller who merges back-to-front lets the incoming layer win. When `overwrite` is false, a name already stored stays, and the incoming row is left unread. The tree calls it that way. `deep` stores `duplicate_action`, so each layer keeps its own events. `refresh` recopies the dictionary for the inspector.

`install` shares the source's event objects under new `InputAction` rows. The startup baseline uses that kind of share. A gameplay map uses the copied rows. An existing row with the same deadzone and the same event objects stays, so the compose does not allocate that row again.

## Engine

`systems/engine_bridge.gd` is preloaded as `EngineBridge`. There is no separate note for it.

`apply_to_engine(map, action_names)` writes the names it was given. An empty list writes every name the map contains. A name the map does not contain is skipped. Matching event objects stay. A different deadzone is written in place. Any other chosen name is erased and added back from the map. The rest of the engine map stays. `do_merge` true keeps existing engine actions and appends events that are absent.

`alias_from_engine` keeps the engine's event objects. `engine_baseline` stores the first of those reads, so a rebuild cannot recapture the table it just wrote. `from_engine` copies events into a new resource.

## Authoring

Build the map in code and assign it on a responder, or hand-author a `.tres`. A row built in code sets `resource_local_to_scene`, so a scene that makes the map local gets its own action. `emit_changed` marks the resource dirty. How the editor saves that file, including the linked-action case, is [[EditorPlugin]].

# Input action

`systems/input_action.gd` registers `class_name InputAction`. One row inside a [[CustomInputMap]]. It holds a deadzone and an ordered list of `InputEvent`s, the same pair Godot stores on an engine action. The resource exists so a layer can carry that pair. How the inspector saves the row is [[EditorPlugin]].

Build one through `CustomInputMap.add_action`, or author it as a sub-resource inside the map `.tres`.

## Deadzone

`DEFAULT_DEADZONE` is `0.2`. `DEFAULT_TOGGLE_DEADZONE` is `0.5`. The setter emits `changed` when the value moves. Writing the same number leaves the resource as it was. Inspector revert targets `EngineBridge.default_deadzone`, the project setting `input_map_editor/default_deadzone`.

## Events

`events` is the binding list, in storage order. The methods that read it pass over empty slots. `add_event`, `erase_event`, and `clear_events` update that list. Replacing the whole array emits `changed` as well.

## Where it lives

An action lives embedded in its map `.tres`. The row belongs to that table. `_init` sets `resource_local_to_scene` for an authored row, so a scene that makes the map local gets its own action. A composed row passes that flag clear so construction stays quiet. The inspector's linked-versus-unique behaviour is [[EditorPlugin]].

`duplicate_action` is the copy `merge` uses, so each layer keeps its own event list. A bind on the later layer stays on that copy.
