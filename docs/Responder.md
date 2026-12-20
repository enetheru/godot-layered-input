# Responder

> [!faq] explain why we don't use a class_name and show an example of const preloading

**Inherits:** `RefCounted` < `Object`

One layer's claim on what an input means.

[`parent`](#parent) and [`children`](#children) link it into a [[ResponderTree]]. The root leaves [`parent`](#parent) empty.

While [`active`](#active) is set and [`input_map`](#input_map) is set, the tree merges that map. A filled callback joins the walk for that pass.

> [!NOTE] Coalescing Modifications
> Modifying a Responder queues a deferred tree rebuild. Events received after a modification are delayed until the rebuild completes, use `InputManager.is_event_delayed(event)` if timing is sensitive.

## Properties

| Name                                          | Type                                  | Default |
| --------------------------------------------- | ------------------------------------- | ------- |
| [`active`](#active)                           | `{gdscript} bool`                     | `true`  |
| [`children`](#children)                       | `{gdscript} Array[Responder]`         | `[]`    |
| [`input`](#input)                             | `{gdscript} Callable`                 |         |
| [`input_map`](#input_map)                     | `{gdscript} CustomInputMap`           |         |
| [`parent`](#parent)                           | `{gdscript} Responder`                |         |
| [`shortcut_input`](#shortcut_input)           | `{gdscript} Callable`                 |         |
| [`unhandled_input`](#unhandled_input)         | `{gdscript} Callable`                 |         |
| [`unhandled_key_input`](#unhandled_key_input) | `{gdscript} Callable`                 |         |

## Methods

The help page lists these four. The other functions are under [Internal](#internal).

| Signature                                                    |
| ------------------------------------------------------------ |
| `{gdscript} func add_responder(record:Responder) -> void`    |
| `{gdscript} func contributes_map() -> bool`                  |
| `{gdscript} func pop_responder() -> Responder`               |
| `{gdscript} func remove_responder(record:Responder) -> void` |

## Property Descriptions

### active

`{gdscript} var active:bool = true`

Process flag. Walk membership and [`contributes_map`](#contributes_map) read it.

The setter writes the process flag when the value differs from the current flag. Turning the record on rebuilds each filled walk. Turning it off erases the record from those walks. A change in contribution patches that map's names.

### children

`{gdscript} var children:Array[Responder] = []`

Child responders, first to last. [`add_responder`](#add_responder) appends.

### input

`{gdscript} var input:Callable`

Callable for the pass before the GUI. It takes the `InputEvent`. An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.

### input_map

`{gdscript} var input_map:CustomInputMap`

[[CustomInputMap]] this responder contributes.

The setter writes the map when the value differs from the current map. It patches the names the old map and the new map own when the contribution changes.

> [!NOTE] What a contribution is
> [`contributes_map`](#contributes_map) is [`active`](#active) with [`input_map`](#input_map) set. An inactive parent stays out of the table. An active child is still visited, because that child is a context of its own.
>
> The table reads the same front-to-back order as a walk. The front map is written first, and a name it wrote stays, including a name with no events. A menu in front can clear jump, and play's Space is left unread. A name only a layer behind defines is still written, so an action the menu never mentions keeps the binding from play.
>
> A row from the stock map, or from the engine map captured at startup, shares that map's events. A gameplay map stores a copy, and the copy stays while the source action still holds the same event objects. The table itself stays. An edit rewrites the names that layer owns, or used to own, and leaves the other rows where they are.
>
> An edit made before the record is linked waits, because the tree pointer is empty.

### parent

`{gdscript} var parent:Responder`

Responder this one is linked under. The root keeps this empty.

### shortcut_input

`{gdscript} var shortcut_input:Callable`

Callable for the pass after the GUI for a key, a shortcut, or a joypad button. An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.

### unhandled_input

`{gdscript} var unhandled_input:Callable`

Callable for an event still left after the key pass. An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.

### unhandled_key_input

`{gdscript} var unhandled_key_input:Callable`

Callable for a key still unhandled after the shortcut pass. An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.

> [!NOTE] The callable stays on its target
> A caller fills the passes it handles and leaves the others empty. The callable may forward to a target that already lives on the world or the UI. Adding the responder leaves that target where it is.

> [!NOTE] The walk is a cache
> Chasing parent and child links on every event would repeat the walk the last membership change already knew. Filling a slot, turning a record on, or adding a branch rebuilds the walks those records join, because the cache has no index for an insertion. Clearing a slot, turning a record off, or removing a branch erases those records from the cached walks and leaves the others in order.
>
> A pass copies the records and the callables at its start. A handler may add or remove a responder before it returns, and this event still belongs to the responders that were in front when it arrived. The next event reads the walk the handler left behind.

## Method Descriptions

### add_responder

`{gdscript} func add_responder(record:Responder) -> void`

Appends `record` as the last child.

### contributes_map

`{gdscript} func contributes_map() -> bool`

True when [`active`](#active) is set and [`input_map`](#input_map) is set.

### pop_responder

`{gdscript} func pop_responder() -> Responder`

Detaches and returns the last child. Returns null when [`children`](#children) is empty.

### remove_responder

`{gdscript} func remove_responder(record:Responder) -> void`

Detaches `record` when this responder is its parent. The caller keeps the record.

> [!NOTE] The tree holds the root
> The link is [`parent`](#parent) and one entry in [`children`](#children). The tree holds the root, and both calls take a child.

## Internal

> [!IMPORTANT] Internal
> The generated help page shows the properties and methods above. This section lists every other function. Each name starts with `_`.

| Signature                                                                                                                        |
| -------------------------------------------------------------------------------------------------------------------------------- |
| `{gdscript} func _write_callback(slot:StringName, was_filled:bool, now_filled:bool, value:Callable) -> void`                     |
| `{gdscript} func _retarget_walk(slot:StringName, now_filled:bool) -> void`                                                       |
| `{gdscript} func _erase_filled_walks() -> void`                                                                                  |
| `{gdscript} func _bind_tree(tree:ResponderTree, slots:Dictionary[StringName, bool], names:Dictionary[StringName, bool]) -> void` |
| `{gdscript} func _unbind_tree(slots:Dictionary[StringName, bool], names:Dictionary[StringName, bool]) -> void`                   |

### `_write_callback`

`{gdscript} func _write_callback(slot:StringName, was_filled:bool, now_filled:bool, value:Callable) -> void`

The four callback setters call this after they store the new callable. It writes `value` into `_callbacks` under `slot`. An unlinked record returns after that write, because `_tree` is empty. A slot that changes between empty and filled calls [`_retarget_walk`](#_retarget_walk). A filled slot that stays filled keeps its place. The pass reads the cached callable, so the new one replaces it through `ResponderTree.replace_call`.

### `_retarget_walk`

`{gdscript} func _retarget_walk(slot:StringName, now_filled:bool) -> void`

[`_write_callback`](#_write_callback) calls this when a slot changes between empty and filled, and the record is linked. A newly filled slot rebuilds that one walk. An emptied slot erases this record from that walk.

### `_erase_filled_walks`

`{gdscript} func _erase_filled_walks() -> void`

[`set_active`](#set_active) calls this when the record turns off, and the record stays linked. Each filled slot loses this one member. The slots are `_input`, `_shortcut_input`, `_unhandled_key_input`, and `_unhandled_input`.

### `_bind_tree`

`{gdscript} func _bind_tree(tree:ResponderTree, slots:Dictionary[StringName, bool], names:Dictionary[StringName, bool]) -> void`

[`add_responder`](#add_responder) calls this on the new record once `parent` and `children` hold the link. It stores `tree` in `_tree`. While `active`, each filled callback is added to `slots`, and each action name on `input_map` is added to `names`. Every child is bound the same way.

### `_unbind_tree`

`{gdscript} func _unbind_tree(slots:Dictionary[StringName, bool], names:Dictionary[StringName, bool]) -> void`

[`remove_responder`](#remove_responder) calls this on the detached record. While `active`, it collects the same slots and names. It clears `_tree`. Every child is unbound the same way.
