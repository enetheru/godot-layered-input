@tool
class_name CustomInputMap
extends Resource

##[codeblock]
##│  ___        _               ___                _     __  __
##│ / __|  _ __| |_ ___ _ __   |_ _|_ _  _ __ _  _| |_  |  \/  |__ _ _ __
##│| (_| || (_-<  _/ _ \ '  \   | || ' \| '_ \ || |  _| | |\/| / _` | '_ \
##│ \___\_,_/__/\__\___/_|_|_| |___|_||_| .__/\_,_|\__| |_|  |_\__,_| .__/
##╰─────────────────────────────────────|_|─────────────────────────|_|─────
##[/codeblock]Resource representing one input-mapping layer.
##
## A responder holds one of these. The responder tree composes the active maps
## into an effective table, and the engine bridge writes that table to [InputMap].
## [br]Create `.tres` assets by hand and assign them on responders.
## [br]Action names are the keys of [member actions].


## Default deadzone for materialised [InputAction]s on this map.
const DEFAULT_DEADZONE:float = 0.2

## Larger deadzone for toggle-style actions (engine default for many [code]ui_*[/code]).
const DEFAULT_TOGGLE_DEADZONE:float = 0.5

## Engine and project-config reads and writes.
const EngineBridge = preload( "engine_bridge.gd" )

# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

## Maps action names to [InputAction] definitions (or [code]null[/code]).
## [br]This is the map. Compose reads it directly.
## [br][code]null[/code] is a name-only placeholder (panel “add name” with no
## events yet). An empty [InputAction] resource is also legal (Inspector).
## [br][b]Editor note:[/b] in-place [code]dict[k]=…[/code] edits do [i]not[/i]
## refresh the Inspector dictionary; editor edits go through the methods below
## (they call [method refresh_actions_inspector] on structure changes).
@export var actions:Dictionary[StringName, InputAction] = {}:
	set( value ):
		actions = value
		emit_changed()


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

## The inspector has no revert on this map. [member actions] would otherwise
## revert to an empty dictionary and wipe the layer.
func _property_can_revert( _property:StringName ) -> bool:
	return false


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## Drop every action and its events so [InputEvent] / [InputAction] refcounts
## can fall immediately (shutdown, tests, large temporary snapshots).
func clear() -> void:
	for action_name:StringName in actions:
		var ia:InputAction = actions[action_name]
		if is_instance_valid( ia ):
			ia.clear_events()

	actions.clear()
	refresh_actions_inspector()

#region Actions
#MARK: Actions
func                        __Actions________________              ()->void:pass
# │   _      _   _
# │  /_\  __| |_(_)___ _ _  ___
# │ / _ \/ _|  _| / _ \ ' \(_-<
# │/_/ \_\__|\__|_\___/_||_/__/
# ╰─────────────────────────────

## Force the Inspector to see `actions` updates after in-place dict edits.
## Shallow-copies the dictionary (same [InputAction] instances) so
## [code]EditorPropertyDictionary[/code] receives a property write, then
## [method Object.notify_property_list_changed].
func refresh_actions_inspector() -> void:
	var copy:Dictionary[StringName, InputAction] = {}
	for k:StringName in actions:
		copy[k] = actions[k]
	actions = copy
	notify_property_list_changed()


## Ensure the action [param action_name] key exists. New names are stored as
## [code]null[/code] placeholders (no empty [InputAction] resource).
func ensure_action_name( action_name:StringName ) -> void:
	assert( not action_name.is_empty(),
			"CustomInputMap.ensure_action_name: empty action_name" )
	if actions.has( action_name ):
		return

	actions[action_name] = null
	refresh_actions_inspector()


## Ensure a non-null [InputAction] exists for [param action_name] and return it.
## Materializes null placeholders (allowed by the resource model).
func ensure_action(
			action_name:StringName,
			deadzone:float = DEFAULT_DEADZONE ) -> InputAction:
	assert( not action_name.is_empty(),
			"CustomInputMap.ensure_action: empty action_name" )
	var ia:InputAction = actions.get( action_name )
	if is_instance_valid(ia):
		return ia

	ia = InputAction.new( deadzone )
	actions[action_name] = ia
	refresh_actions_inspector()
	return ia


## Add or update action [param action_name].
## [br]New name with empty [param events] and default [param deadzone] stores a
## [code]null[/code] placeholder (returns [code]null[/code]).
## [br]Existing non-null defs are not wiped: deadzone/events merge in; returns
## the live [InputAction].
func add_action(
			action_name:StringName,
			deadzone:float = DEFAULT_DEADZONE,
			events:Array[InputEvent] = [] ) -> InputAction:
	assert( not action_name.is_empty(),
			"CustomInputMap.add_action: empty action_name" )
	var ia:InputAction = actions.get( action_name )
	if is_instance_valid(ia):
		push_warning( "CustomInputMap.add_action:",
				"action '%s' already exists (deadzone %s)" % [action_name, ia.deadzone] )
		# Do not wipe an existing def when called again with empty defaults.
		if not is_equal_approx( ia.deadzone, deadzone ):
			ia.deadzone = deadzone
		for ie:InputEvent in events:
			var dup:InputEvent = ie.duplicate()
			ia.add_event( dup )
		return ia

	# New name, no events, default deadzone → null placeholder (panel-style).
	# Inspector may still author an empty InputAction resource separately.
	if events.is_empty() \
	and is_equal_approx( deadzone, DEFAULT_DEADZONE ):
		actions[action_name] = null
		refresh_actions_inspector()
		return null

	# Key may exist with null value — materialize instead of no-op.
	ia = ensure_action( action_name, deadzone )
	if not is_equal_approx( ia.deadzone, deadzone ):
		ia.deadzone = deadzone

	for ie:InputEvent in events:
		var dup:InputEvent = ie.duplicate()
		ia.add_event( dup )
	return ia


## Remove [param action_name] and its definition. Warns if the name is missing.
func erase_action( action_name:StringName ) -> void:
	assert( not action_name.is_empty(),
			"CustomInputMap.erase_action: empty action_name" )
	if not actions.erase( action_name ):
		push_warning( "CustomInputMap.erase_action: action '%s' not found" % action_name )
		return
	refresh_actions_inspector()


## Move an existing action to [param new_name], keeping the same [InputAction]
## instance (Inspector can stay on that resource). Warns on missing source or
## clashing destination.
func rename_action( old_name:StringName, new_name:StringName ) -> void:
	assert( not String( old_name ).is_empty(),
			"CustomInputMap.rename_action: empty old_name" )
	assert( not String( new_name ).is_empty(),
			"CustomInputMap.rename_action: empty new_name" )
	if old_name == new_name:
		return

	if not actions.has( old_name ):
		push_warning(
				"CustomInputMap.rename_action: action '%s' not found" % old_name )
		return

	if actions.has( new_name ):
		push_warning(
				"CustomInputMap.rename_action: target '%s' already exists"
				% new_name )
		return

	var ia:InputAction = actions[old_name]
	@warning_ignore( "return_value_discarded" )
	actions.erase( old_name )
	actions[new_name] = ia
	refresh_actions_inspector()


## Reorder keys to [param ordered_names] (permutation). Keeps the same
## [InputAction] instances. Names missing from the map are skipped; keys not
## listed are appended in their previous order.
func reorder_actions( ordered_names:Array[StringName] ) -> void:
	var next:Dictionary[StringName, InputAction] = {}
	var seen:Dictionary = {}
	for k:StringName in ordered_names:
		if not actions.has( k ) or seen.has( k ):
			continue
		next[k] = actions[k]
		seen[k] = true

	for k:StringName in actions:
		if seen.has( k ):
			continue
		next[k] = actions[k]

	actions = next
	notify_property_list_changed()


## Set deadzone on [param action_name], materializing a def if needed.
func set_action_deadzone( action_name:StringName, deadzone:float ) -> void:
	# ensure_action asserts non-empty name.
	var ia:InputAction = ensure_action( action_name, deadzone )
	ia.deadzone = deadzone


## Keep the action name but drop the [InputAction] resource ([code]null[/code]
## placeholder). No-op if the name is missing.
## [br]Used by the Input Map panel when the [b]last[/b] event is removed and
## deadzone is default — not when the Inspector authors an empty [InputAction].
func clear_action_def( action_name:StringName ) -> void:
	assert( not action_name.is_empty(),
			"CustomInputMap.clear_action_def: empty action_name" )
	if not actions.has( action_name ):
		push_warning( "CustomInputMap.clear_action_def: action '%s' not found"
				% action_name )
		return

	actions[action_name] = null
	refresh_actions_inspector()


## True when [param ia] is null or empty at [constant InputAction.DEFAULT_DEADZONE]
## (equivalent to a name-only placeholder).
static func is_trivial_action_def( ia:InputAction ) -> bool:
	if ia == null:
		return true
	if not is_equal_approx( ia.deadzone, InputAction.DEFAULT_DEADZONE ):
		return false
	var evs:Array[InputEvent] = ia.events
	for i:int in evs.size():
		if is_instance_valid( evs[i] ):
			return false
	return true


## Panel helper: if [param action_name] has no events and default deadzone,
## store [code]null[/code] (keep the name). Returns true when dematerialized.
## Do [b]not[/b] call from generic mutate paths — empty Inspector-authored
## actions must remain legal.
func dematerialize_if_trivial( action_name:StringName ) -> bool:
	if not actions.has( action_name ):
		return false

	var ia:InputAction = actions.get( action_name )
	if ia == null:
		return false

	if is_trivial_action_def( ia ):
		clear_action_def( action_name )
		return true

	return false

#endregion Actions


#region Events
#MARK: Events
func                        __Events_________________              ()->void:pass
# │ ___             _
# │| __|_ _____ _ _| |_ ___
# │| _|\ V / -_) ' \  _(_-<
# │|___|\_/\___|_||_\__/__/
# ╰─────────────────────────

## Append a duplicate-safe [param event] to [param action_name] (materializes def).
func add_action_event( action_name:StringName, event:InputEvent ) -> void:
	assert( not action_name.is_empty(),
			"CustomInputMap.add_action_event: empty action_name" )
	assert( is_instance_valid( event ),
			"CustomInputMap.add_action_event: invalid event" )
	var ia:InputAction = ensure_action( action_name )
	ia.add_event( event )


## Remove [param event] from [param action_name] via [method InputAction.erase_event].
## No-op (warning) when the name has no [InputAction] def.
func erase_action_event( action_name:StringName, event:InputEvent ) -> void:
	assert( not action_name.is_empty(),
			"CustomInputMap.erase_action_event: empty action_name" )
	assert( is_instance_valid( event ),
			"CustomInputMap.erase_action_event: invalid event" )
	var ia:InputAction = actions.get( action_name )
	if ia == null:
		push_warning(
				"CustomInputMap.erase_action_event: no InputAction for '%s'"
				% action_name )
		return
	ia.erase_event( event )


## Clear all events on [param action_name] without removing the name or def.
## No-op (warning) when the name has no [InputAction] def.
func clear_action_events( action_name:StringName ) -> void:
	assert( not action_name.is_empty(),
			"CustomInputMap.clear_action_events: empty action_name" )
	var ia:InputAction = actions.get( action_name )
	if ia == null:
		push_warning(
				"CustomInputMap.clear_action_events: no InputAction for '%s'"
				% action_name )
		return

	ia.clear_events()


## True when [param evs] still holds [param source], skipping empty slots.
func _same_event_objects(
		evs:Array[InputEvent],
		source:Array[InputEvent] ) -> bool:
	var index:int = 0
	for i:int in evs.size():
		var ev:InputEvent = evs[i]
		if not is_instance_valid( ev ):
			continue
		if index >= source.size() or source[index] != ev:
			return false
		index += 1
	return index == source.size()

#endregion Events


#region Clone / Merge
#MARK: Clone / Merge
func                        __Clone___Merge__________              ()->void:pass
# │  ___ _                  __  __  __
# │ / __| |___ _ _  ___    / / |  \/  |___ _ _ __ _ ___
# │| (__| / _ \ ' \/ -_)  / /  | |\/| / -_) '_/ _` / -_)
# │ \___|_\___/_||_\___| /_/   |_|  |_\___|_| \__, \___|
# ╰───────────────────────────────────────────|___/───────

## Deep copy suitable for merge intermediates and whole-map snapshots.
func duplicate_map() -> CustomInputMap:
	var dup:CustomInputMap = CustomInputMap.new()
	dup.resource_name = resource_name
	for action_name:StringName in actions:
		var ia:InputAction = actions[action_name]
		dup.actions[action_name] = (
				ia.duplicate_action() if is_instance_valid( ia ) else null )
	return dup


## Fold [param other] into this map in place (same shape as [method Dictionary.merge]).
## [br]Same action names are replaced wholesale (not event-appended).
## When [param overwrite] is [code]true[/code] (default), [param other] wins on
## clash — later input layers override earlier ones. When [code]false[/code],
## existing names are kept (Dictionary default; less common for layer stacks).
## [br][param deep] stores a new [InputAction] whose events are copies.
## When [param deep] is [code]false[/code], this map stores that same [InputAction].
## [br][param refresh] updates the inspector dictionary.
func merge(
			other:CustomInputMap,
			overwrite:bool = true,
			refresh:bool = true,
			deep:bool = true ) -> void:
	assert( is_instance_valid( other ), "CustomInputMap.merge: other is invalid" )
	for action_name:StringName in other.actions:
		if actions.has( action_name ) and not overwrite:
			continue

		var ia:InputAction = other.actions[action_name]
		# Preserve null placeholders; do not invent empty InputAction resources.
		if not is_instance_valid( ia ):
			actions[action_name] = null
		elif deep:
			actions[action_name] = ia.duplicate_action()
		else:
			actions[action_name] = ia

	if refresh:
		refresh_actions_inspector()


## New map: this map with [param other] folded in (same shape as [method Dictionary.merged]).
## [br][param deep] copies both sides. When it is [code]false[/code], the new map
## stores the same [InputAction] objects this map and [param other] already hold.
func merged(
			other:CustomInputMap,
			overwrite:bool = true,
			deep:bool = true ) -> CustomInputMap:
	var out:CustomInputMap
	if deep:
		out = duplicate_map()
	else:
		out = CustomInputMap.new()
		out.resource_name = resource_name
		for action_name:StringName in actions:
			out.actions[action_name] = actions[action_name]

	out.merge( other, overwrite, true, deep )
	return out


## Install [param source] by sharing its event objects.
## [br]Each stored name gets a new [InputAction] whose event list points at
## [param source]'s events. The source map and its action objects stay as they
## are, so clearing this map does not clear the baseline.
## [br]When [param overwrite] is [code]false[/code], a name already stored here stays.
func install( source:CustomInputMap, overwrite:bool = true ) -> void:
	assert( is_instance_valid( source ), "CustomInputMap.install: source is invalid" )
	var next:Dictionary[StringName, InputAction] = {}
	for action_name:StringName in actions:
		next[action_name] = actions[action_name]
	for action_name:StringName in source.actions:
		if not overwrite and next.has( action_name ):
			continue
		var ia:InputAction = source.actions[action_name]
		if not is_instance_valid( ia ):
			next[action_name] = null
			continue
		next[action_name] = InputAction.new( ia.deadzone, ia.events )
	actions = next

#endregion Clone / Merge


#                 ████████  ██████   ██████  ██      ███████                   #
#                    ██    ██    ██ ██    ██ ██      ██                        #
#                    ██    ██    ██ ██    ██ ██      ███████                   #
#                    ██    ██    ██ ██    ██ ██           ██                   #
#                    ██     ██████   ██████  ███████ ███████                   #
func                        __________TOOLS__________              ()->void:pass

@export_category("Tools")
@export_tool_button('Copy Project+Engine Map')
var export_engine_map:Callable = func() -> void:
	var engine_map:CustomInputMap = EngineBridge.from_engine()
	merge( engine_map )
