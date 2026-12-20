@tool
extends RefCounted

##[codeblock lang=text]
##│ ___           _          ___     _    _
##│| __|_ _  __ _(_)_ _  ___| _ )_ _(_)__| |__ _ ___
##│| _|| ' \/ _` | | ' \/ -_) _ \ '_| / _` / _` / -_)
##│|___|_||_\__, |_|_||_\___|___/_| |_\__,_\__, \___|
##╰─────────|___/──────────────────────────|___/───────
##[/codeblock]Reads and writes a [CustomInputMap] against the engine [InputMap] and a project [ConfigFile].
##
## The engine half copies or aliases the live map, and writes a map back onto it.
## The project half loads and saves the [code]input[/code] section.
## [br]The first engine read stays cached, so a rebuild cannot recapture the table it just wrote.


# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

## The startup engine map. The first read calls [method alias_from_engine].
## Later reads return that same map, so a rebuild cannot recapture the table it just wrote.
static var engine_baseline:CustomInputMap:
	get = _get_engine_baseline

## [code]input_map_editor/default_deadzone[/code]. The first read fills it.
## An absent key uses [constant InputAction.DEFAULT_DEADZONE].
## [method _on_project_settings_changed] writes a new value when that key changes.
static var default_deadzone:float = NAN:
	get = _get_default_deadzone

## [code]input_map_editor/default_toggle_deadzone[/code]. The first read fills it.
## An absent key uses [constant InputAction.DEFAULT_TOGGLE_DEADZONE], the
## deadzone Godot gives builtin [code]ui_*[/code] actions.
static var default_toggle_deadzone:float = NAN:
	get = _get_default_toggle_deadzone


#             ███████ ██    ██ ███████ ███    ██ ████████ ███████              #
#             ██      ██    ██ ██      ████   ██    ██    ██                   #
#             █████   ██    ██ █████   ██ ██  ██    ██    ███████              #
#             ██       ██  ██  ██      ██  ██ ██    ██         ██              #
#             ███████   ████   ███████ ██   ████    ██    ███████              #
func                        __________EVENTS_________              ()->void:pass

## Write a cached deadzone when its own key is in this change.
## [method ProjectSettings.get_changed_settings] still lists those keys while
## the signal runs. Any other setting leaves the stored number in place.
static func _on_project_settings_changed() -> void:
	var last:bool = false
	for setting:String in ProjectSettings.get_changed_settings():
		match setting:
			"input_map_editor/default_deadzone":
				default_deadzone = ProjectSettings.get_setting(
						&"input_map_editor/default_deadzone",
						InputAction.DEFAULT_DEADZONE )

			"input_map_editor/default_toggle_deadzone":
				default_toggle_deadzone = ProjectSettings.get_setting(
						&"input_map_editor/default_toggle_deadzone",
						InputAction.DEFAULT_TOGGLE_DEADZONE )
			_: continue
		# mark last or return
		if last: return
		last = true


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

## Connect [method _on_project_settings_changed] once, when this script loads.
## The bridge is not a node, so this is the hook that keeps the cache current.
## A second load returns while that callable is already connected.
static func _static_init() -> void:
	if ProjectSettings.settings_changed.is_connected( _on_project_settings_changed ):
		return

	var err:Error = ProjectSettings.settings_changed.connect(
			_on_project_settings_changed ) as Error
	if err != OK:
		push_error( "EngineBridge._static_init: %s" % error_string( err ) )


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## Fill [member engine_baseline] on the first read and return that same map.
## A later read must not call [method alias_from_engine] again, or a rebuild
## would recapture the table this bridge just wrote.
static func _get_engine_baseline() -> CustomInputMap:
	if not is_instance_valid( engine_baseline ):
		engine_baseline = alias_from_engine()
	return engine_baseline


## Getter for [member default_deadzone]. [code]NAN[/code] means this read
## still has to store [code]input_map_editor/default_deadzone[/code].
## An absent key uses [constant InputAction.DEFAULT_DEADZONE].
static func _get_default_deadzone() -> float:
	if is_nan( default_deadzone ):
		default_deadzone = ProjectSettings.get_setting(
				&"input_map_editor/default_deadzone",
				InputAction.DEFAULT_DEADZONE )
	return default_deadzone


## Getter for [member default_toggle_deadzone]. Same empty mark as
## [method _get_default_deadzone]. An absent key uses
## [constant InputAction.DEFAULT_TOGGLE_DEADZONE], the deadzone Godot gives
## builtin [code]ui_*[/code] actions.
static func _get_default_toggle_deadzone() -> float:
	if is_nan( default_toggle_deadzone ):
		default_toggle_deadzone = ProjectSettings.get_setting(
				&"input_map_editor/default_toggle_deadzone",
				InputAction.DEFAULT_TOGGLE_DEADZONE )
	return default_toggle_deadzone


#region Engine - Engine InputMap
#MARK: Engine
func                        __Engine_________________              ()->void:pass
# │ ___           _
# │| __|_ _  __ _(_)_ _  ___
# │| _|| ' \/ _` | | ' \/ -_)
# │|___|_||_\__, |_|_||_\___|
# ╰─────────|___/─────────────

## Snapshot the current engine [InputMap] into a new resource.
## Useful when bootstrapping hand-authored `.tres` files from a running session.
## Events are copied, so a later edit of the snapshot leaves the engine alone.
static func from_engine() -> CustomInputMap:
	var new_map:CustomInputMap = CustomInputMap.new()
	for action_name:StringName in InputMap.get_actions():
		var _ia:InputAction = new_map.add_action(
				action_name,
				InputMap.action_get_deadzone( action_name ),
				InputMap.action_get_events( action_name ))
	return new_map


## Read the engine [InputMap] and keep its event objects.
## The startup baseline uses this. [method from_engine] is the copying snapshot.
## An action with no events whose deadzone matches
## [member default_deadzone] is stored as [code]null[/code].
static func alias_from_engine() -> CustomInputMap:
	var rows:Dictionary[StringName, InputAction] = {}
	var placeholder_deadzone:float = default_deadzone
	for action_name:StringName in InputMap.get_actions():
		var deadzone:float = InputMap.action_get_deadzone( action_name )
		var evs:Array[InputEvent] = InputMap.action_get_events( action_name )
		if evs.is_empty() and is_equal_approx( deadzone, placeholder_deadzone ):
			rows[action_name] = null
			continue
		rows[action_name] = InputAction.new( deadzone, evs )
	var new_map:CustomInputMap = CustomInputMap.new()
	new_map.actions = rows
	return new_map


## Push [param map] into the engine [InputMap] for each action name it contains.
## [br]When [param do_merge] is [code]false[/code] (default), event objects that
## already match stay. A different deadzone is written with
## [method InputMap.action_set_deadzone]. Any other name is erased and added
## back from [param map]. Other engine actions are left alone.
## [br]When [param do_merge] is [code]true[/code], existing engine actions are kept:
## deadzone is updated from [param map], and events are appended only when not
## already present ([method InputMap.action_has_event]). Null [InputAction]
## placeholders ensure the action exists at [member default_deadzone].
static func apply_to_engine( map:CustomInputMap, do_merge:bool = false ) -> void:
	for action_name:StringName in map.actions:
		apply_action( map, action_name, do_merge )


## Writes one name from [param map] to the engine [InputMap].
## [br]Event objects that already match stay. A different deadzone on that
## name is written with [method InputMap.action_set_deadzone]. Any other
## existing name is erased and added back from [param map].
## Missing names are skipped. [param do_merge] appends events instead of replacing the name.
static func apply_action(
			map:CustomInputMap,
			action_name:StringName,
			do_merge:bool = false ) -> void:
	if not map.actions.has( action_name ):
		return

	var ia:InputAction = map.actions[action_name]
	if do_merge:
		_merge_action_into_engine( action_name, ia )
		return

	var want_deadzone:float = (
			ia.deadzone if is_instance_valid( ia ) else default_deadzone )

	if InputMap.has_action( action_name ):
		var live:Array[InputEvent] = InputMap.action_get_events( action_name )
		var same_events:bool = false
		if is_instance_valid( ia ):
			same_events = map._same_event_objects( ia.events, live )
		else:
			same_events = live.is_empty()

		if same_events:
			if not is_equal_approx(
					InputMap.action_get_deadzone( action_name ),
					want_deadzone ):
				InputMap.action_set_deadzone( action_name, want_deadzone )
			return
		InputMap.erase_action( action_name )

	InputMap.add_action( action_name, want_deadzone )
	if not is_instance_valid( ia ):
		return

	var evs:Array[InputEvent] = ia.events
	for i:int in evs.size():
		var ie:InputEvent = evs[i]
		if is_instance_valid( ie ):
			InputMap.action_add_event( action_name, ie )


## [param do_merge] path for [method apply_action].
## Keeps events the engine already has, writes the deadzone, and appends
## only events that are missing. A null [InputAction] still creates the name
## at [member default_deadzone], so a placeholder is not a missing action.
static func _merge_action_into_engine( action_name:StringName, ia:InputAction ) -> void:
	var deadzone:float = (
			ia.deadzone if is_instance_valid( ia ) else default_deadzone )

	if not InputMap.has_action( action_name ):
		InputMap.add_action( action_name, deadzone )
	else:
		InputMap.action_set_deadzone( action_name, deadzone )
	if not is_instance_valid( ia ):
		return

	var evs:Array[InputEvent] = ia.events
	for i:int in evs.size():
		var ie:InputEvent = evs[i]
		if not is_instance_valid( ie ):
			continue
		if InputMap.action_has_event( action_name, ie ):
			continue
		InputMap.action_add_event( action_name, ie )

#endregion Engine


#region Project config - project.godot ConfigFile
#MARK: Project config
func                        __Project_config_________              ()->void:pass
# │ ___          _        _                  __ _
# │| _ \_ _ ___ (_)___ __| |_   __ ___ _ _  / _(_)__ _
# │|  _/ '_/ _ \| / -_) _|  _| / _/ _ \ ' \|  _| / _` |
# │|_| |_| \___// \___\__|\__| \__\___/_||_|_| |_\__, |
# ╰───────────|__/───────────────────────────────|___/──

## Authoring helper: reload [code]project.godot[/code] [input] into the live
## [InputMap], then return a [method from_engine] snapshot.
## [br][b]Side effect:[/b] [method InputMap.load_from_project_settings] clears
## and rebuilds the engine map. Prefer [method from_engine] when you only need
## the current map without reloading the project. Not used as a runtime base
## layer — active maps come from responders.
static func from_project_settings() -> CustomInputMap:
	# FIXME, this wipes the engine map, i'd rather it just load from the settings.
	InputMap.load_from_project_settings()
	return from_engine()


## Save [param map] to a ConfigFile at [param path] using project.godot [input] shape:
## each action is one key whose value is
## [code]{ &"deadzone": float, &"events": Array[InputEvent] }[/code].
## [br][param path] is used as given (extension is the caller's choice).
## [br][color=yellow_green]NOTE[/color]:ConfigFile encoding of InputEvents can
## drop uncommon properties; prefer [code].tres[/code] for lossless authoring.
static func save_to_config( map:CustomInputMap, path:String ) -> Error:
	assert( not path.is_empty(), "EngineBridge.save_to_config: empty path" )
	var cfg:ConfigFile = ConfigFile.new()
	for action_name:StringName in map.actions:
		cfg.set_value(
				"input",
				String( action_name ),
				_action_to_project_dict( map.actions[action_name] ) )
	var err:Error = cfg.save( path )
	if err != OK:
		push_error(
				"EngineBridge.save_to_config: failed for '%s': %s"
				% [path, error_string( err )] )
	return err


## Load a ConfigFile written by [method save_to_config] (or an [code][input][/code]
## section in the same dictionary shape as project.godot). Returns null on load error.
static func create_from_config( path:String ) -> CustomInputMap:
	assert( not path.is_empty(), "EngineBridge.create_from_config: empty path" )
	var cfg:ConfigFile = ConfigFile.new()
	var err:Error = cfg.load( path )
	if err != OK:
		push_error(
				"EngineBridge.create_from_config: failed for '%s': %s"
				% [path, error_string( err )] )
		return null

	var map:CustomInputMap = CustomInputMap.new()
	if not cfg.has_section( "input" ):
		return map

	for key:String in cfg.get_section_keys( "input" ):
		var value:Variant = cfg.get_value( "input", key )
		if not ( value is Dictionary ):
			push_warning(
					"EngineBridge.create_from_config: skip key '%s' (expected Dictionary, got %s)"
					% [key, type_string( typeof( value ) )] )
			continue
		var action_dict:Dictionary = value
		var fallback_deadzone:float = default_deadzone
		var deadzone:float = action_dict.get( &"deadzone", fallback_deadzone )
		var events:Array[InputEvent] = _events_from_project_variant(
				action_dict.get( &"events", [] ) )
		var _ia:InputAction = map.add_action( key, deadzone, events )
	return map


## project.godot-shaped dictionary for one action (null → empty defaults).
static func _action_to_project_dict( ia:InputAction ) -> Dictionary:
	var events:Array = []
	var deadzone:float = default_deadzone
	if is_instance_valid( ia ):
		deadzone = ia.deadzone
		var evs:Array[InputEvent] = ia.events
		for i:int in evs.size():
			var ie:InputEvent = evs[i]
			if is_instance_valid( ie ):
				events.append( ie )
	return {
		&"deadzone": deadzone,
		&"events": events,
	}


## Coerce ConfigFile / project [code]events[/code] value into typed InputEvents.
static func _events_from_project_variant( raw:Variant ) -> Array[InputEvent]:
	var out:Array[InputEvent] = []
	if not ( raw is Array ):
		return out
	for item:Variant in raw:
		if item is InputEvent:
			var ie:InputEvent = item
			if is_instance_valid( ie ):
				out.append( ie )
	return out

#endregion Project config
