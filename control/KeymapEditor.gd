class_name KeymapEditor
extends PopupPanel

##[codeblock lang=text]
##│ _  __                         ___    _ _ _
##│| |/ /___ _  _ _ __  __ _ _ __| __|__| (_) |_ ___ _ _
##│| ' </ -_) || | '  \/ _` | '_ \ _|/ _` | |  _/ _ \ '_|
##│|_|\_\___|\_, |_|_|_\__,_| .__/___\__,_|_|\__\___/_|
##╰──────────|__/───────────|_|────────────────────────────
##[/codeblock]Runtime popup that edits one keymap and writes the player copy under user://.
##
## Call [method open] with the packed [CustomInputMap]. That resource is left
## as it is. When [member user_path] already exists, the popup shows that file.
##[br][br]
## The first edit writes the working copy to [member user_path]. The default
## path is [code]user://keymap.tres[/code]. Later edits overwrite the same file.
##[br][br]
## A caller can pass [code]res://demo/default_map.tres[/code]. This control does
## not load that path on its own.
#[br][color=goldenrod]TODO[/color]:

## Default for [member user_path].
const DEFAULT_USER_PATH:String = "user://keymap.tres"

## Axis magnitude that counts as a binding. Smaller motion is stick noise.
const JOY_MOTION_CAPTURE:float = 0.5


# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

## Packed map used when [member user_path] is not on disk yet.
## [br][method open] can replace this for one showing.
@export var source_map:CustomInputMap

## Loaded when [member source_map] is empty. A path to a [CustomInputMap] file.
@export_file("*.tres") var source_path:String = ""

## Written when a binding or a deadzone changes. Created on the first edit.
@export var user_path:String = DEFAULT_USER_PATH

## Working copy. Never the packed [member source_map] object.
var _draft:CustomInputMap

## True from Add binding until a press is stored or the listen is cancelled.
var _listening:bool = false

## The release that follows the Add click is not a binding.
var _wait_release:bool = false

## Set while the lists write the deadzone box, so that write is not a player edit.
var _filling:bool = false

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

## Shown while a binding listen is active.
@onready var _hint:Label = %Hint

## Deadzone of the selected action.
@onready var _deadzone:SpinBox = %Deadzone

## Starts a listen, or cancels one.
@onready var _add_button:Button = %AddBinding

## Drops the selected binding.
@onready var _remove_button:Button = %RemoveBinding


#            ███████ ██  ██████  ███    ██  █████  ██      ███████             #
#            ██      ██ ██       ████   ██ ██   ██ ██      ██                  #
#            ███████ ██ ██   ███ ██ ██  ██ ███████ ██      ███████             #
#                 ██ ██ ██    ██ ██  ██ ██ ██   ██ ██           ██             #
#            ███████ ██  ██████  ██   ████ ██   ██ ███████ ███████             #
func                        _________SIGNALS_________              ()->void:pass

## Emitted after [member user_path] is written. [param map] is the working copy.
signal map_saved( map:CustomInputMap )

## Emitted after Revert deletes [member user_path] and shows the packed map.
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
	if _selected_action().is_empty() or not is_instance_valid( _draft ):
		return
	if _listening:
		_set_listening( false )
		return

	_set_listening( true )


func _on_remove_pressed() -> void:
	_set_listening( false )
	if not is_instance_valid( _draft ):
		return

	var action_name:StringName = _selected_action()
	if action_name.is_empty():
		return

	var selected:PackedInt32Array = _events.get_selected_items()
	if selected.is_empty():
		return

	var meta:Variant = _events.get_item_metadata( selected[0] )
	if not meta is InputEvent:
		return

	var ev:InputEvent = meta
	_draft.erase_action_event( action_name, ev )
	_fill_actions()
	var err:Error = save()
	if err != OK:
		return


func _on_revert_pressed() -> void:
	_set_listening( false )
	if not user_path.is_empty() and ResourceLoader.exists( user_path ):
		var abs_path:String = ProjectSettings.globalize_path( user_path )
		@warning_ignore( "int_as_enum_without_cast" )
		var remove_err:Error = DirAccess.remove_absolute( abs_path )
		if remove_err != OK:
			_status.text = error_string( remove_err )
			return

	_draft = _source_copy()
	if _draft == null:
		_draft = CustomInputMap.new()

	_fill_actions()
	_status.text = "Default"
	map_reset.emit( _draft )


func _on_deadzone_value_changed( value:float ) -> void:
	if _filling or not is_instance_valid( _draft ):
		return

	_set_listening( false )
	var action_name:StringName = _selected_action()
	if action_name.is_empty():
		return

	var ia:InputAction = _draft.actions.get( action_name )
	if is_instance_valid( ia ) and is_equal_approx( ia.deadzone, value ):
		return

	_draft.set_action_deadzone( action_name, value )
	var err:Error = save()
	if err != OK:
		return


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
	if not is_instance_valid( _hint ) or not is_instance_valid( _add_button ):
		return
	if on:
		_hint.text = "Listening. Esc cancels. Click Keymap to bind the mouse."
		_add_button.text = "Cancel"
		_status.text = "Listening"
		return

	_hint.text = ""
	_add_button.text = "Add binding"


func _take_binding( event:InputEvent ) -> void:
	_set_listening( false )
	var action_name:StringName = _selected_action()
	if action_name.is_empty() or not is_instance_valid( _draft ):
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

	var ia:InputAction = _draft.actions.get( action_name )
	if is_instance_valid( ia ) and ia.has_event( stored ):
		_status.text = "Already bound"
		return

	_draft.add_action_event( action_name, stored )
	_fill_actions()
	var err:Error = save()
	if err != OK:
		return


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

func _ready() -> void:
	_hint.text = ""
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
	var _revert_hook:Error = %Revert.pressed.connect( _on_revert_pressed )
	@warning_ignore( "int_as_enum_without_cast" )
	var _close_hook:Error = %Close.pressed.connect( hide )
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

## Load the working copy and show the popup.
## [br][param source] replaces [member source_map] when it is set.
## [br]Add the popup to the tree before calling this.
func open( source:CustomInputMap = null ) -> void:
	if not is_inside_tree() or not is_instance_valid( _actions ):
		push_error( "KeymapEditor.open: add the popup to the tree first" )
		return
	if source != null:
		source_map = source

	_load_draft()
	_fill_actions()
	popup_centered( Vector2i( 720, 480 ) )
	_actions.grab_focus()


## Write [member user_path]. Returns the [ResourceSaver] error.
func save() -> Error:
	if not is_node_ready():
		push_error( "KeymapEditor.save: popup is not ready" )
		return ERR_UNCONFIGURED
	if not is_instance_valid( _draft ):
		_status.text = "No map"
		return ERR_UNCONFIGURED
	if user_path.is_empty():
		_status.text = "No save path"
		return ERR_UNCONFIGURED

	@warning_ignore( "int_as_enum_without_cast" )
	var err:Error = ResourceSaver.save(
			_draft, user_path, ResourceSaver.FLAG_CHANGE_PATH )
	if err != OK:
		_status.text = error_string( err )
		return err

	_status.text = user_path
	map_saved.emit( _draft )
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


func _fill_actions() -> void:
	var keep:StringName = _selected_action()
	_filling = true
	_actions.clear()
	_action_names.clear()

	var select_index:int = 0
	if is_instance_valid( _draft ):
		var index:int = 0
		for action_name:StringName in _draft.actions:
			_action_names.append( action_name )
			# The row is the map: bindings are readable without opening each action.
			var line:String = String( action_name )
			var ia:InputAction = _draft.actions[action_name]
			if is_instance_valid( ia ):
				var parts:PackedStringArray = PackedStringArray()
				var events:Array[InputEvent] = ia.events
				for i:int in events.size():
					var ev:InputEvent = events[i]
					if is_instance_valid( ev ):
						parts.append( ev.as_text() )
				if not parts.is_empty():
					line = "%s - %s" % [action_name, ", ".join( parts )]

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
			not action_name.is_empty() and is_instance_valid( _draft ) )
	_action_title.text = String( action_name ) if has_action else ""

	var ia:InputAction = null
	if has_action:
		ia = _draft.actions.get( action_name )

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


func _load_draft() -> void:
	_set_listening( false )
	var is_rejected:bool = false
	if not user_path.is_empty() and ResourceLoader.exists( user_path ):
		var loaded:Resource = load( user_path )
		if loaded is CustomInputMap:
			_draft = loaded
			_status.text = user_path
			return

		is_rejected = true

	_draft = _source_copy()
	if _draft == null:
		_draft = CustomInputMap.new()
		_status.text = "No map"
		return
	if is_rejected:
		_status.text = "Saved file is not a keymap"
		return

	_status.text = "Default"


# Copy so a later edit does not write the packed resource the caller passed.
func _source_copy() -> CustomInputMap:
	var source:CustomInputMap = source_map
	if source == null and not source_path.is_empty():
		var loaded:Resource = load( source_path )
		if loaded is CustomInputMap:
			source = loaded

	if source == null:
		return null

	return source.duplicate_map()
