class_name KeymapEditor
extends PopupPanel

##[codeblock lang=text]
##│ _  __                         ___    _ _ _
##│| |/ /___ _  _ _ __  __ _ _ __| __|__| (_) |_ ___ _ _
##│| ' </ -_) || | '  \/ _` | '_ \ _|/ _` | |  _/ _ \ '_|
##│|_|\_\___|\_, |_|_|_\__,_| .__/___\__,_|_|\__\___/_|
##╰──────────|__/───────────|_|────────────────────────────
##[/codeblock]Runtime popup that rebinds an existing keymap.
##
## Call [method open] with the packed [CustomInputMap]. That resource is the
## template. Its action names are the rows, and the popup leaves it as it is.
## The popup does not add, remove, or rename actions. It changes the events
## and the deadzone on those names.
##[br][br]
## A change is stored on [member user_map] and written to [member user_path].
## A name that still matches the template is left out of that file, so the
## layer behind it keeps the original events. The default path is
## [code]user://keymap.tres[/code].
##[br][br]
## [method prepare] loads the same maps without showing the popup. A caller
## that stacks [member user_map] in front of the template can do that first.
## This control does not load a project map on its own.


## Axis magnitude that counts as a binding. Smaller motion is stick noise.
const JOY_MOTION_CAPTURE:float = 0.5

## Shown when the popup is not waiting for a key.
const IDLE_HINT:String = "Pick an action and change its events."

## Preferred size of the popup. The parent viewport is a tighter limit.
const POPUP_SIZE:Vector2i = Vector2i( 720, 480 )


# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

## Packed map whose action names fill the list.
## [br][method open] and [method prepare] can replace this.
@export
var source_map:CustomInputMap

## Loaded when [member source_map] is empty. A path to a [CustomInputMap] file.
@export_file("*.tres")
var source_path:String = ""

## Written when a binding or a deadzone changes. Created on the first edit.
## The inspector value is the file. The default is [code]user://keymap.tres[/code].
@export
var user_path:String = "user://keymap.tres"

## Actions the player changed. A name that is absent keeps the template.
## The same instance stays for the life of the popup, so a responder can hold it.
var user_map:CustomInputMap

## Template chosen by [method prepare]. Read only. Never the object edits write.
var _template:CustomInputMap

## True from Add binding until a press is stored or the listen is cancelled.
var _listening:bool = false

## The release that follows the Add click is not a binding.
var _wait_release:bool = false

## Set while the lists write the deadzone box, so that write is not a player edit.
var _filling:bool = false

## [member user_path] existed and was not a [CustomInputMap].
var _user_file_rejected:bool = false

## Row order for [member _actions]. [ItemList] metadata does not keep a [StringName].
var _action_names:Array[StringName] = []

## Action names, with their bindings on the same row.
@onready var _actions:ItemList = %Actions

## Bindings for the selected action.
@onready var _events:ItemList = %Events

## Name of the selected action.
@onready var _action_title:Label = %ActionTitle

## Where the working copy came from, or the last save error.
@onready var _status:Label = %Status

## Shown while a binding listen is active, and the idle sentence otherwise.
@onready var _hint:Label = %Hint

## Deadzone of the selected action.
@onready var _deadzone:SpinBox = %Deadzone

## Starts a listen, or cancels one.
@onready var _add_button:Button = %AddBinding

## Drops the selected binding.
@onready var _remove_button:Button = %RemoveBinding

## Clears [member user_map] and deletes [member user_path].
@onready var _revert_button:Button = %Revert

## Hides the popup.
@onready var _close_button:Button = %Close


#            ███████ ██  ██████  ███    ██  █████  ██      ███████             #
#            ██      ██ ██       ████   ██ ██   ██ ██      ██                  #
#            ███████ ██ ██   ███ ██ ██  ██ ███████ ██      ███████             #
#                 ██ ██ ██    ██ ██  ██ ██ ██   ██ ██           ██             #
#            ███████ ██  ██████  ██   ████ ██   ██ ███████ ███████             #
func                        _________SIGNALS_________              ()->void:pass

## Emitted after [member user_path] is written, or after the file is removed
## because no row still differs. [param map] is [member user_map].
signal map_saved( map:CustomInputMap )

## Emitted after Revert deletes [member user_path] and clears [member user_map].
signal map_reset( map:CustomInputMap )


#             ███████ ██    ██ ███████ ███    ██ ████████ ███████              #
#             ██      ██    ██ ██      ████   ██    ██    ██                   #
#             █████   ██    ██ █████   ██ ██  ██    ██    ███████              #
#             ██       ██  ██  ██      ██  ██ ██    ██         ██              #
#             ███████   ████   ███████ ██   ████    ██    ███████              #
func                        __________EVENTS_________              ()->void:pass

func _on_actions_item_selected( _index:int ) -> void:
	if _filling:
		return

	# A new row means the listen was for the previous action.
	_set_listening( false )
	_fill_events()


func _on_events_item_selected( _index:int ) -> void:
	_remove_button.disabled = false


func _on_add_pressed() -> void:
	# Disabled until a row exists. This refuses a press that arrives first.
	if _selected_action().is_empty() or not is_instance_valid( user_map ):
		return
	if _listening:
		_set_listening( false )
		return

	_set_listening( true )


func _on_remove_pressed() -> void:
	_set_listening( false )
	if not is_instance_valid( user_map ) or not is_instance_valid( _template ):
		return

	var action_name:StringName = _selected_action()
	if action_name.is_empty() or not _template.actions.has( action_name ):
		return

	var selected:PackedInt32Array = _events.get_selected_items()
	if selected.is_empty():
		return

	var meta:Variant = _events.get_item_metadata( selected[0] )
	if not meta is InputEvent:
		return

	var ev:InputEvent = meta
	var ia:InputAction = _ensure_override( action_name )
	ia.erase_event( ev )
	_commit( action_name )


func _on_revert_pressed() -> void:
	_set_listening( false )
	if not user_path.is_empty() and ResourceLoader.exists( user_path ):
		var remove_err:Error = _delete_user_file()
		if remove_err != OK:
			_status.text = error_string( remove_err )
			return

	# Keep the instance a responder already holds. Replacing it would leave that record on the old object.
	if is_instance_valid( user_map ):
		var names:Array[StringName] = []
		names.assign( user_map.actions.keys() )
		for action_name:StringName in names:
			user_map.erase_action( action_name )
	else:
		user_map = CustomInputMap.new()
		user_map.resource_name = "user"

	_user_file_rejected = false
	_fill_actions()
	if is_instance_valid( _status ):
		_refresh_status()
	map_reset.emit( user_map )


func _on_deadzone_value_changed( value:float ) -> void:
	if _filling or not is_instance_valid( user_map ) or not is_instance_valid( _template ):
		return

	_set_listening( false )
	var action_name:StringName = _selected_action()
	if action_name.is_empty() or not _template.actions.has( action_name ):
		return

	var ia:InputAction = _ensure_override( action_name )
	if is_equal_approx( ia.deadzone, value ):
		return

	ia.deadzone = value
	_commit( action_name )


#                   ██ ███    ██ ██████  ██    ██ ████████                     #
#                   ██ ████   ██ ██   ██ ██    ██    ██                        #
#                   ██ ██ ██  ██ ██████  ██    ██    ██                        #
#                   ██ ██  ██ ██ ██      ██    ██    ██                        #
#                   ██ ██   ████ ██       ██████     ██                        #
func                        __________INPUT__________              ()->void:pass

func _input( event:InputEvent ) -> void:
	if not visible:
		return

	if not _listening:
		if event is InputEventKey:
			var key:InputEventKey = event
			if _is_escape( key ):
				hide()
				# This window is the viewport. get_viewport() would mark the parent.
				set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		set_input_as_handled()
		return

	# Left clicks on the lists and buttons stay UI. A left click on a label binds the mouse.
	if event is InputEventMouseButton:
		var mouse:InputEventMouseButton = event
		var hovered:Control = gui_get_hovered_control()
		var is_over_widget:bool = (
				mouse.button_index == MOUSE_BUTTON_LEFT
				and (
						hovered is Button
						or hovered is ItemList
						or hovered is SpinBox ) )
		if is_over_widget:
			if _wait_release and not mouse.pressed:
				_wait_release = false
			return

	if event is InputEventKey:
		var listen_key:InputEventKey = event
		if listen_key.echo:
			set_input_as_handled()
			return
		if _is_escape( listen_key ):
			_set_listening( false )
			set_input_as_handled()
			return

	if event is InputEventJoypadMotion:
		var motion:InputEventJoypadMotion = event
		if absf( motion.axis_value ) < JOY_MOTION_CAPTURE:
			set_input_as_handled()
			return

		_take_binding( motion )
		set_input_as_handled()
		return

	# The Add click's release must reach the button, or the button stays down.
	if not event.is_pressed():
		if _wait_release:
			_wait_release = false
			return

		set_input_as_handled()
		return

	# Key, mouse button, pad button, and touch. Axis motion is taken above.
	if (
			event is InputEventKey
			or event is InputEventMouseButton
			or event is InputEventJoypadButton
			or event is InputEventScreenTouch ):
		_take_binding( event )

	set_input_as_handled()


# Escape is reported as physical on some devices and as keycode on others.
func _is_escape( key:InputEventKey ) -> bool:
	if not key.pressed or key.echo:
		return false
	if key.physical_keycode == KEY_ESCAPE:
		return true

	return key.keycode == KEY_ESCAPE


func _set_listening( on:bool ) -> void:
	_listening = on
	_wait_release = on
	# Hide can run while the tree is leaving. The labels are already gone.
	if (
			not is_instance_valid( _hint )
			or not is_instance_valid( _add_button )
			or not is_instance_valid( _status ) ):
		return
	if on:
		_hint.text = "Listening. Esc cancels. Click Keymap to bind the mouse."
		_add_button.text = "Cancel"
		_status.text = "Listening"
		return

	_hint.text = IDLE_HINT
	_add_button.text = "Add binding"
	_refresh_status()


func _take_binding( event:InputEvent ) -> void:
	_set_listening( false )
	var action_name:StringName = _selected_action()
	if action_name.is_empty() or not is_instance_valid( user_map ):
		return
	if not is_instance_valid( _template ) or not _template.actions.has( action_name ):
		return

	var stored:InputEvent = event.duplicate()
	stored.device = -1
	if stored is InputEventKey:
		var stored_key:InputEventKey = stored
		stored_key.pressed = false
		stored_key.echo = false
	elif stored is InputEventMouseButton:
		var stored_mouse:InputEventMouseButton = stored
		stored_mouse.pressed = false
		stored_mouse.position = Vector2.ZERO
		stored_mouse.global_position = Vector2.ZERO
	elif stored is InputEventJoypadButton:
		var stored_joy:InputEventJoypadButton = stored
		stored_joy.pressed = false
	elif stored is InputEventJoypadMotion:
		var stored_motion:InputEventJoypadMotion = stored
		stored_motion.axis_value = signf( stored_motion.axis_value )
	elif stored is InputEventScreenTouch:
		var stored_touch:InputEventScreenTouch = stored
		stored_touch.pressed = false

	var ia:InputAction = _ensure_override( action_name )
	if ia.has_event( stored ):
		_status.text = "Already bound"
		return

	ia.add_event( stored )
	_commit( action_name )


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

func _ready() -> void:
	_hint.text = IDLE_HINT
	@warning_ignore( "int_as_enum_without_cast" )
	var _actions_hook:Error = _actions.item_selected.connect(
			_on_actions_item_selected )
	@warning_ignore( "int_as_enum_without_cast" )
	var _events_hook:Error = _events.item_selected.connect(
			_on_events_item_selected )
	@warning_ignore( "int_as_enum_without_cast" )
	var _add_hook:Error = _add_button.pressed.connect( _on_add_pressed )
	@warning_ignore( "int_as_enum_without_cast" )
	var _remove_hook:Error = _remove_button.pressed.connect( _on_remove_pressed )
	@warning_ignore( "int_as_enum_without_cast" )
	var _revert_hook:Error = _revert_button.pressed.connect( _on_revert_pressed )
	@warning_ignore( "int_as_enum_without_cast" )
	var _close_hook:Error = _close_button.pressed.connect( hide )
	@warning_ignore( "int_as_enum_without_cast" )
	var _request_hook:Error = close_requested.connect( hide )
	@warning_ignore( "int_as_enum_without_cast" )
	var _deadzone_hook:Error = _deadzone.value_changed.connect(
			_on_deadzone_value_changed )


func _notification( what:int ) -> void:
	if what != NOTIFICATION_VISIBILITY_CHANGED or visible:
		return

	_set_listening( false )


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## Load the template and [member user_map] without showing the popup.
## [br][param source] replaces [member source_map] when it is set.
## [br]A later call keeps the same [member user_map] instance.
func prepare( source:CustomInputMap = null ) -> void:
	if source != null:
		source_map = source

	# Edits write user_map. The packed resource stays the authored template.
	if is_instance_valid( source_map ):
		_template = source_map
	elif not source_path.is_empty():
		var loaded_source:Resource = load( source_path )
		if loaded_source is CustomInputMap:
			_template = loaded_source
		else:
			_template = null
	else:
		_template = null

	if not is_instance_valid( user_map ):
		_user_file_rejected = false
		if not user_path.is_empty() and ResourceLoader.exists( user_path ):
			var loaded_user:Resource = load( user_path )
			if loaded_user is CustomInputMap:
				user_map = loaded_user
			else:
				# A bad file must not become the template. The next real edit overwrites it.
				_user_file_rejected = true
				user_map = CustomInputMap.new()
				user_map.resource_name = "user"
		else:
			user_map = CustomInputMap.new()
			user_map.resource_name = "user"

	# A stored name replaces the template on the walk. Keep it only when the events differ.
	var names:Array[StringName] = []
	names.assign( user_map.actions.keys() )
	var dropped:bool = false
	for action_name:StringName in names:
		var listed:bool = (
				is_instance_valid( _template )
				and _template.actions.has( action_name ) )
		if listed and not _bindings_match( action_name ):
			continue

		user_map.erase_action( action_name )
		dropped = true

	# An older file may be a full copy. Write the differences so the file matches the walk.
	if dropped and is_node_ready():
		var err:Error = save()
		if err != OK:
			return

	if is_instance_valid( _status ):
		_refresh_status()


## Load the maps and show the popup.
## [br][param source] replaces [member source_map] when it is set.
## [br]Add the popup to the tree before calling this.
## [br]The window is kept at most [constant POPUP_SIZE], and inside the parent viewport.
func open( source:CustomInputMap = null ) -> void:
	if not is_inside_tree() or not is_instance_valid( _actions ):
		push_error( "KeymapEditor.open: add the popup to the tree first" )
		return

	prepare( source )
	_set_listening( false )
	_fill_actions()

	# The first contents minimum is unconstrained, and set_size grows up to it.
	_fit_open_size()
	popup_centered( size )
	_fit_open_size.call_deferred()
	_actions.grab_focus()


## Cap the window at [constant POPUP_SIZE] or the parent viewport, whichever is smaller.
## [br][method Window.set_size] grows back to the contents minimum unless [member Window.max_size] forbids it.
func _fit_open_size() -> void:
	var parent_rect:Rect2i
	if is_embedded():
		var above:Node = get_parent()
		if above == null:
			return

		# This window is its own viewport. The parent holds the game view.
		var view:Rect2 = above.get_viewport().get_visible_rect()
		parent_rect = Rect2i( Vector2i( view.position ), Vector2i( view.size ) )
	else:
		var screen:int = DisplayServer.window_get_current_screen()
		parent_rect = DisplayServer.screen_get_usable_rect( screen )

	if parent_rect.size.x < 1 or parent_rect.size.y < 1:
		return

	var limit:Vector2i = parent_rect.size
	var wanted:Vector2i = Vector2i(
			mini( POPUP_SIZE.x, limit.x ),
			mini( POPUP_SIZE.y, limit.y ) )
	max_size = wanted
	size = wanted
	var place:Vector2i = parent_rect.position
	place.x += ( limit.x - wanted.x ) >> 1
	place.y += ( limit.y - wanted.y ) >> 1
	position = place


## Write [member user_path], or delete it when [member user_map] is empty.
## Returns the [ResourceSaver] or delete error.
func save() -> Error:
	if not is_node_ready():
		push_error( "KeymapEditor.save: popup is not ready" )
		return ERR_UNCONFIGURED
	if not is_instance_valid( user_map ):
		_status.text = "No map"
		return ERR_UNCONFIGURED
	if user_path.is_empty():
		_status.text = "No save path"
		return ERR_UNCONFIGURED

	if user_map.actions.is_empty():
		if not user_path.is_empty() and ResourceLoader.exists( user_path ):
			var remove_err:Error = _delete_user_file()
			if remove_err != OK:
				_status.text = error_string( remove_err )
				return remove_err

		_user_file_rejected = false
		if is_instance_valid( _status ):
			_refresh_status()
		map_saved.emit( user_map )
		return OK

	@warning_ignore( "int_as_enum_without_cast" )
	var err:Error = ResourceSaver.save(
			user_map, user_path, ResourceSaver.FLAG_CHANGE_PATH )
	if err != OK:
		_status.text = error_string( err )
		return err

	_user_file_rejected = false
	if is_instance_valid( _status ):
		_refresh_status()
	map_saved.emit( user_map )
	return OK


#       ██ ███    ██ ████████ ███████ ██████  ███    ██  █████  ██             #
#       ██ ████   ██    ██    ██      ██   ██ ████   ██ ██   ██ ██             #
#       ██ ██ ██  ██    ██    █████   ██████  ██ ██  ██ ███████ ██             #
#       ██ ██  ██ ██    ██    ██      ██   ██ ██  ██ ██ ██   ██ ██             #
#       ██ ██   ████    ██    ███████ ██   ██ ██   ████ ██   ██ ███████        #
func                        ________INTERNAL_________              ()->void:pass

func _selected_action() -> StringName:
	if not is_instance_valid( _actions ):
		return StringName()

	var selected:PackedInt32Array = _actions.get_selected_items()
	if selected.is_empty():
		return StringName()

	var index:int = selected[0]
	if index < 0 or index >= _action_names.size():
		return StringName()

	return _action_names[index]


## The row the lists draw. A player change wins, including a cleared action.
## A name the user map does not have returns the template row.
## The caller has a live [member _template].
func _shown_action( action_name:StringName ) -> InputAction:
	if is_instance_valid( user_map ) and user_map.actions.has( action_name ):
		return user_map.actions[action_name]

	return _template.actions.get( action_name )


func _fill_actions() -> void:
	var keep:StringName = _selected_action()
	_filling = true
	_actions.clear()
	_action_names.clear()

	var select_index:int = 0
	if is_instance_valid( _template ):
		var index:int = 0
		for action_name:StringName in _template.actions:
			_action_names.append( action_name )
			# The row is the map: bindings are readable without opening each action.
			var line:String = String( action_name )
			var ia:InputAction = _shown_action( action_name )
			if is_instance_valid( ia ):
				var parts:PackedStringArray = PackedStringArray()
				var events:Array[InputEvent] = ia.events
				for i:int in events.size():
					var ev:InputEvent = events[i]
					if is_instance_valid( ev ):
						@warning_ignore( "return_value_discarded" )
						parts.append( ev.as_text() )
				if not parts.is_empty():
					line = "%s - %s" % [ action_name, ", ".join( parts ) ]

			@warning_ignore( "return_value_discarded" )
			_actions.add_item( line )
			if action_name == keep:
				select_index = index
			index += 1

		if _actions.item_count > 0:
			_actions.select( select_index )

	_filling = false
	_fill_events()


func _fill_events() -> void:
	_events.clear()
	var action_name:StringName = _selected_action()
	var has_action:bool = (
			not action_name.is_empty()
			and is_instance_valid( _template )
			and _template.actions.has( action_name ) )
	_action_title.text = String( action_name ) if has_action else ""

	var ia:InputAction = null
	if has_action:
		ia = _shown_action( action_name )

	_filling = true
	if is_instance_valid( ia ):
		_deadzone.value = ia.deadzone
		var events:Array[InputEvent] = ia.events
		for i:int in events.size():
			var ev:InputEvent = events[i]
			if not is_instance_valid( ev ):
				continue

			var row:int = _events.add_item( ev.as_text() )
			_events.set_item_metadata( row, ev )
	else:
		_deadzone.value = InputAction.DEFAULT_DEADZONE

	_filling = false
	_add_button.disabled = not has_action
	_remove_button.disabled = true
	_deadzone.editable = has_action


## Copy the template row into [member user_map] on the first change to that name.
## A cleared player row stays cleared. It does not copy the template events back.
func _ensure_override( action_name:StringName ) -> InputAction:
	if user_map.actions.has( action_name ):
		var existing:InputAction = user_map.actions[action_name]
		if is_instance_valid( existing ):
			return existing

		var cleared:InputAction = InputAction.new()
		var template_row:InputAction = _template.actions.get( action_name )
		if is_instance_valid( template_row ):
			cleared.deadzone = template_row.deadzone
		user_map.actions[action_name] = cleared
		return cleared

	var source:InputAction = _template.actions.get( action_name )
	var copy:InputAction = InputAction.new()
	if is_instance_valid( source ):
		copy = source.duplicate_action()

	user_map.actions[action_name] = copy
	return copy


## True when the player row and the template row are the same binding.
## The caller has this name on [member user_map].
func _bindings_match( action_name:StringName ) -> bool:
	var template_ia:InputAction = null
	if is_instance_valid( _template ):
		template_ia = _template.actions.get( action_name )

	var over:InputAction = user_map.actions[action_name]
	if not is_instance_valid( template_ia ) and not is_instance_valid( over ):
		return true
	if not is_instance_valid( template_ia ) or not is_instance_valid( over ):
		return false
	if not is_equal_approx( template_ia.deadzone, over.deadzone ):
		return false

	var left:Array[InputEvent] = template_ia.events
	var right:Array[InputEvent] = over.events
	var used:Array[bool] = []
	@warning_ignore( "return_value_discarded" )
	used.resize( right.size() )
	var left_count:int = 0
	for i:int in left.size():
		var ev:InputEvent = left[i]
		if not is_instance_valid( ev ):
			continue

		left_count += 1
		var found:bool = false
		for j:int in right.size():
			if used[j]:
				continue

			var other:InputEvent = right[j]
			if not is_instance_valid( other ):
				continue
			if not InputAction.compare_event( ev, other ):
				continue

			used[j] = true
			found = true
			break

		if not found:
			return false

	var right_count:int = 0
	for j:int in right.size():
		if is_instance_valid( right[j] ):
			right_count += 1

	return left_count == right_count


## Write the lists, drop a row that landed back on the template, and save.
func _commit( action_name:StringName ) -> void:
	if _bindings_match( action_name ):
		user_map.erase_action( action_name )

	_fill_actions()
	var err:Error = save()
	if err != OK:
		return


## Header text from the template and [member user_map].
## The caller has a live status label.
func _refresh_status() -> void:
	if _user_file_rejected:
		_status.text = "Saved file is not a keymap"
		return
	if not is_instance_valid( _template ):
		_status.text = "No map"
		return
	if not is_instance_valid( user_map ) or user_map.actions.is_empty():
		_status.text = "Template"
		return

	_status.text = user_path


## [code]user://[/code] is not a [code]res://[/code] path. Delete needs the OS path.
## The caller has already checked that [member user_path] names a file.
func _delete_user_file() -> Error:
	var abs_path:String = ProjectSettings.globalize_path( user_path )
	@warning_ignore( "int_as_enum_without_cast" )
	return DirAccess.remove_absolute( abs_path )
