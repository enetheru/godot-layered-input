extends RefCounted

##[codeblock lang=text]
##│ ___                          _
##│| _ \___ ____ __  ___ _ _  __| |___ _ _
##│|   / -_|_-< '_ \/ _ \ ' \/ _` / -_) '_|
##│|_|_\___/__/ .__/\___/_||_\__,_\___|_|
##╰───────────|_|────────────────────────────
##[/codeblock]One layer's claim on what an input means.
##
## [member parent] and [member children] link it into a [ResponderTree]. The root leaves [member parent] empty.
##[br][br]
## While [member active] is set and [member input_map] is set, the tree merges that map. A filled callback joins the walk for that pass.

const ResponderTree = preload( "responder_tree.gd" )
const Responder = preload( "responder.gd" )


# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

## CustomInputMap this responder contributes.
var input_map:CustomInputMap:
	set = set_input_map

## Process flag. Walk membership and [method contributes_map] read it.
var active:bool = true:
	set = set_active

## Callable for the pass before the GUI. It takes the [InputEvent].
## An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.
var _input:Callable:
	set = set_input_callback

## Callable for the pass after the GUI for a key, a shortcut, or a joypad button.
## An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.
var _shortcut_input:Callable:
	set = set_shortcut_input

## Callable for a key still unhandled after the shortcut pass.
## An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.
var _unhandled_key_input:Callable:
	set = set_unhandled_key_input

## Callable for an event still left after the key pass.
## An empty callable stays off that walk. Filling it rebuilds the walk. Clearing it erases this record.
var _unhandled_input:Callable:
	set = set_unhandled_input

# Slot name to the callable stored for that pass. Each setter writes the same value it stores, and a linked record updates the cached copy.
var _callbacks:Dictionary[StringName, Callable] = {
	&"_input": Callable(),
	&"_shortcut_input": Callable(),
	&"_unhandled_key_input": Callable(),
	&"_unhandled_input": Callable(),
}

## Responder this one is linked under. The root keeps this empty.
var parent:Responder

## Child responders, first to last. [method add_responder] appends.
var children:Array[Responder] = []

## Tree that stores the walks while this record is linked there.
var _tree:ResponderTree


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## Writes the map when [param value] differs from the current map.
## Patches the names the old map and the new map own when the contribution changes.
func set_input_map( value:CustomInputMap ) -> void:
	if input_map == value:
		return

	var was_contributing:bool = contributes_map()
	var names:Dictionary[StringName, bool] = {}
	if was_contributing:
		_append_map_names( input_map, names )

	input_map = value
	if contributes_map():
		_append_map_names( input_map, names )

	if (was_contributing or contributes_map()) and _tree != null:
		_tree.request_patch( names )


## Writes the process flag when [param value] differs from the current flag.
## Turning the record on rebuilds each filled walk. Turning it off erases the record from those walks.
## A change in contribution patches that map's names.
func set_active( value:bool ) -> void:
	if active == value:
		return

	var was_contributing:bool = contributes_map()
	active = value
	if active and _tree != null:
		_tree.rebuild_record( self )
	elif _tree != null:
		_erase_filled_walks()

	if (was_contributing or contributes_map()) and _tree != null:
		var names:Dictionary[StringName, bool] = {}
		_append_map_names( input_map, names )
		_tree.request_patch( names )


## Writes [param value]. Gaining the input callable rebuilds that walk. Losing it erases this record.
func set_input_callback( value:Callable ) -> void:
	if _input == value:
		return

	var was_filled:bool = _input.is_valid()
	_input = value
	var now_filled:bool = _input.is_valid()
	_write_callback( &"_input", was_filled, now_filled, value )


## Writes [param value]. Gaining the shortcut callable rebuilds that walk. Losing it erases this record.
func set_shortcut_input( value:Callable ) -> void:
	if _shortcut_input == value:
		return

	var was_filled:bool = _shortcut_input.is_valid()
	_shortcut_input = value
	var now_filled:bool = _shortcut_input.is_valid()
	_write_callback( &"_shortcut_input", was_filled, now_filled, value )


## Writes [param value]. Gaining the key callable rebuilds that walk. Losing it erases this record.
func set_unhandled_key_input( value:Callable ) -> void:
	if _unhandled_key_input == value:
		return

	var was_filled:bool = _unhandled_key_input.is_valid()
	_unhandled_key_input = value
	var now_filled:bool = _unhandled_key_input.is_valid()
	_write_callback( &"_unhandled_key_input", was_filled, now_filled, value )


## Writes [param value]. Gaining the unhandled callable rebuilds that walk. Losing it erases this record.
func set_unhandled_input( value:Callable ) -> void:
	if _unhandled_input == value:
		return

	var was_filled:bool = _unhandled_input.is_valid()
	_unhandled_input = value
	var now_filled:bool = _unhandled_input.is_valid()
	_write_callback( &"_unhandled_input", was_filled, now_filled, value )


# A filled slot that stays filled keeps its place. The pass reads the cached callable, so the new one replaces it.
# An empty record is unlinked from that walk. Callers still write [member _callbacks] here when the tree is missing.
func _write_callback( slot:StringName, was_filled:bool, now_filled:bool, value:Callable ) -> void:
	_callbacks[slot] = value
	if _tree == null:
		return
	if was_filled != now_filled:
		_retarget_walk( slot, now_filled )
		return
	if was_filled:
		_tree._replace_call( self, slot, value )


# A filled slot is an insertion. An emptied slot is one record leaving that walk.
# Callers skip this when the filled state is unchanged or the record is unlinked.
func _retarget_walk( slot:StringName, now_filled:bool ) -> void:
	if now_filled:
		# One filled callback. The insertion case of rebuilding the walks.
		var slots:Array[StringName] = []
		slots.append( slot )
		_tree._rebuild_walks( slots )
		return

	_tree._erase_from_walk( self, slot )


# The record stays linked. Each filled slot loses this one member.
func _erase_filled_walks() -> void:
	if _input.is_valid():
		_tree._erase_from_walk( self, &"_input" )
	if _shortcut_input.is_valid():
		_tree._erase_from_walk( self, &"_shortcut_input" )
	if _unhandled_key_input.is_valid():
		_tree._erase_from_walk( self, &"_unhandled_key_input" )
	if _unhandled_input.is_valid():
		_tree._erase_from_walk( self, &"_unhandled_input" )


# Names inside one map are already unique. The dictionary dedups a name shared by two maps.
# Callers pass a map from a contributing record.
func _append_map_names( map:CustomInputMap, into:Dictionary[StringName, bool] ) -> void:
	for action_name:StringName in map.actions:
		into[action_name] = true


## True when [member active] is set and [member input_map] is set.
func contributes_map() -> bool:
	return active and input_map != null


#region Children
#MARK: Children
func                        __Children_______________              ()->void:pass
# │  ___ _    _ _    _
# │ / __| |_ (_) |__| |_ _ ___ _ _
# │| (__| ' \| | / _` | '_/ -_) ' \
# │ \___|_||_|_|_\__,_|_| \___|_||_|
# ╰──────────────────────────────────

## Appends [param record] as the last child.
func add_responder( record:Responder ) -> void:
	if not is_instance_valid( record ) or not record is Responder:
		push_warning( "Responder.add_responder: record is missing or uses another script" )
		return
	if record == self:
		push_warning( "Responder.add_responder: record is this responder" )
		return
	if record.parent == self:
		return
	if record.parent != null:
		push_warning( "Responder.add_responder: record already has a parent" )
		return
	if record._tree != null:
		push_warning( "Responder.add_responder: record is held by a tree" )
		return

	record.parent = self
	children.append( record )
	if _tree == null:
		return

	var slots:Array[StringName] = []
	var names:Dictionary[StringName, bool] = {}
	_bind_tree( record, _tree, slots, names )
	if not slots.is_empty():
		_tree._rebuild_walks( slots )

	_tree.request_patch( names )


## Detaches [param record] when this responder is its parent. The caller keeps the record.
func remove_responder( record:Responder ) -> void:
	if not is_instance_valid( record ) or not record is Responder:
		return
	if record.parent != self:
		return

	var owner:ResponderTree = _tree
	record.parent = null
	children.erase( record )

	var slots:Array[StringName] = []
	var names:Dictionary[StringName, bool] = {}
	_unbind_tree( record, slots, names )
	if owner == null:
		return

	if not slots.is_empty():
		owner._drop_unlinked( slots )

	owner.request_patch( names )


## Detaches and returns the last child. Returns null when [member children] is empty.
func pop_responder() -> Responder:
	if children.is_empty():
		return null

	var record:Responder = children[-1]
	remove_responder( record )
	return record


func _bind_tree(
		record:Responder,
		tree:ResponderTree,
		slots:Array[StringName],
		names:Dictionary[StringName, bool] ) -> void:
	record._tree = tree
	record._note_membership( slots, names )
	for child:Responder in record.children:
		_bind_tree( child, tree, slots, names )


func _unbind_tree(
		record:Responder,
		slots:Array[StringName],
		names:Dictionary[StringName, bool] ) -> void:
	record._note_membership( slots, names )
	record._tree = null
	for child:Responder in record.children:
		_unbind_tree( child, slots, names )


# Active filled slots, and the names a contributing map owns.
func _note_membership( slots:Array[StringName], names:Dictionary[StringName, bool] ) -> void:
	if active:
		_note_slot( slots, &"_input", _input )
		_note_slot( slots, &"_shortcut_input", _shortcut_input )
		_note_slot( slots, &"_unhandled_key_input", _unhandled_key_input )
		_note_slot( slots, &"_unhandled_input", _unhandled_input )

	if contributes_map():
		_append_map_names( input_map, names )


func _note_slot( slots:Array[StringName], slot:StringName, callback:Callable ) -> void:
	if callback.is_valid() and not slots.has( slot ):
		slots.append( slot )

#endregion Children
