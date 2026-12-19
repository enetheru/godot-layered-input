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

## Process flag. Walk membership and [method contributes_map] read it.
var active:bool = true:
	set = set_active

## CustomInputMap this responder contributes.
var input_map:CustomInputMap:
	set = set_input_map

## Callable for the pass before the GUI. It takes the [InputEvent].
## An empty callable stays off that walk. Filling it rebuilds the walk.
## Clearing it erases this record.
var input:Callable:
	set = set_input_callback

## Callable for the pass after the GUI for a key, a shortcut, or a joypad button.
## An empty callable stays off that walk. Filling it rebuilds the walk.
## Clearing it erases this record.
var shortcut_input:Callable:
	set = set_shortcut_input

## Callable for a key still unhandled after the shortcut pass.
## An empty callable stays off that walk. Filling it rebuilds the walk.
## Clearing it erases this record.
var unhandled_key_input:Callable:
	set = set_unhandled_key_input

## Callable for an event still left after the key pass.
## An empty callable stays off that walk. Filling it rebuilds the walk.
## Clearing it erases this record.
var unhandled_input:Callable:
	set = set_unhandled_input

## Responder this one is linked under. The root keeps this empty.
var parent:Responder

## Child responders, first to last. [method add_responder] appends.
var children:Array[Responder] = []

# >=============================[ Internal ]=============================<

# Tree that stores the walks while this record is linked there.
var _tree:ResponderTree

# Slot name to the callable stored for that pass.
# Each setter writes the same value it stores, and a linked record updates the cached copy.
var _callbacks:Dictionary[StringName, Callable] = {
	&"_input": Callable(),
	&"_shortcut_input": Callable(),
	&"_unhandled_key_input": Callable(),
	&"_unhandled_input": Callable(),
}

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

	var linked:bool = is_instance_valid( _tree )
	if linked:
		await _tree.wait_change()

	# touched names, dict handles de-duplication automatically
	var names:Dictionary[StringName, bool] = {}

	var was_contributing:bool = is_instance_valid(input_map) and active
	if was_contributing:
		# append map names to patch_list
		for action_name:StringName in input_map.actions:
			names[action_name] = true

	# Assign the input map
	input_map = value

	var is_contributing:bool = is_instance_valid(input_map) and active
	if is_contributing:
		# append map names to patch_list
		for action_name:StringName in input_map.actions:
			names[action_name] = true

	# The contributing set changed, and the old map can free its actions.
	if (was_contributing or is_contributing) and is_instance_valid(_tree):
		if was_contributing and is_contributing:
			# One entry. The index distinguishes two responders that share a map.
			_tree.replace_layer( self )
		elif is_contributing:
			_tree.insert_layer( self )
		else:
			_tree.erase_layer( self )

		if was_contributing:
			_tree.sweep_cached_events()

		_tree.request_patch( names )

	if linked:
		_tree.release_change()


## Writes the process flag when [param value] differs from the current flag.
## Turning the record on rebuilds each filled walk. Turning it off erases the record from those walks.
## A change in contribution patches that map's names.
func set_active( value:bool ) -> void:
	if active == value:
		return

	var linked:bool = is_instance_valid( _tree )
	if linked:
		await _tree.wait_change()

	var has_map:bool = is_instance_valid(input_map)
	var was_contributing:bool = has_map and active

	# Assign Value
	active = value

	# no additional work to do if the tree is invalid.
	if not linked:
		return

	if active:
		_tree.rebuild_record( self )
	else:
		_erase_filled_walks()

	if was_contributing or (has_map and active):
		# collect names to patch
		var names:Dictionary[StringName, bool] = {}
		for action_name:StringName in input_map.actions:
			names[action_name] = true

		# Active flipped, so this record either leaves the list or joins it.
		if was_contributing:
			_tree.erase_layer( self )
		else:
			_tree.insert_layer( self )

		_tree.request_patch( names )

	_tree.release_change()


## Writes [param value]. Gaining the input callable rebuilds that walk. Losing it erases this record.
func set_input_callback( value:Callable ) -> void:
	if input == value:
		return

	var was_filled:bool = input.is_valid()
	input = value
	var now_filled:bool = input.is_valid()
	_write_callback( &"_input", was_filled, now_filled, value )


## Writes [param value]. Gaining the shortcut callable rebuilds that walk. Losing it erases this record.
func set_shortcut_input( value:Callable ) -> void:
	if shortcut_input == value:
		return

	var was_filled:bool = shortcut_input.is_valid()
	shortcut_input = value
	var now_filled:bool = shortcut_input.is_valid()
	_write_callback( &"_shortcut_input", was_filled, now_filled, value )


## Writes [param value]. Gaining the key callable rebuilds that walk. Losing it erases this record.
func set_unhandled_key_input( value:Callable ) -> void:
	if unhandled_key_input == value:
		return

	var was_filled:bool = unhandled_key_input.is_valid()
	unhandled_key_input = value
	var now_filled:bool = unhandled_key_input.is_valid()
	_write_callback( &"_unhandled_key_input", was_filled, now_filled, value )


## Writes [param value]. Gaining the unhandled callable rebuilds that walk. Losing it erases this record.
func set_unhandled_input( value:Callable ) -> void:
	if unhandled_input == value:
		return

	var was_filled:bool = unhandled_input.is_valid()
	unhandled_input = value
	var now_filled:bool = unhandled_input.is_valid()
	_write_callback( &"_unhandled_input", was_filled, now_filled, value )


## True when [member active] is set and [member input_map] is set.
func contributes_map() -> bool:
	return is_instance_valid(input_map) and active


# A filled slot that stays filled keeps its place. The pass reads the cached callable, so the new one replaces it.
# An empty record is unlinked from that walk. Callers still write [member _callbacks] here when the tree is missing.
func _write_callback( slot:StringName, was_filled:bool, now_filled:bool, value:Callable ) -> void:
	_callbacks[slot] = value
	if not is_instance_valid(_tree):
		return

	if was_filled != now_filled:
		_retarget_walk( slot, now_filled )
		return

	if was_filled:
		_tree.replace_call( self, slot, value )


# A filled slot is an insertion. An emptied slot is one record leaving that walk.
# Callers skip this when the filled state is unchanged or the record is unlinked.
func _retarget_walk( slot:StringName, now_filled:bool ) -> void:
	if now_filled:
		# One filled callback. The insertion case of rebuilding the walks.
		var slots:Dictionary[StringName, bool] = {}
		slots[slot] = true
		_tree.rebuild_walks( slots )
		return

	_tree.erase_from_walk( self, slot )


# The record stays linked. Each filled slot loses this one member.
func _erase_filled_walks() -> void:
	if input.is_valid():
		_tree.erase_from_walk( self, &"_input" )

	if shortcut_input.is_valid():
		_tree.erase_from_walk( self, &"_shortcut_input" )

	if unhandled_key_input.is_valid():
		_tree.erase_from_walk( self, &"_unhandled_key_input" )

	if unhandled_input.is_valid():
		_tree.erase_from_walk( self, &"_unhandled_input" )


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
	assert( is_instance_valid( record ), "invalid Responder")
	assert( record != self, "cannot add Responder to itself")
	assert( record.parent == null, "Responder already has a parent")
	assert( record._tree == null, "Responder is in a tree")
	# Release builds drop the asserts. A record that already has a parent stays there.
	if record.parent != null or record._tree != null:
		return

	var linked:bool = is_instance_valid( _tree )
	if linked:
		await _tree.wait_change()

	record.parent = self
	children.append( record )

	if not linked:
		return

	var slots:Dictionary[StringName, bool] = {}
	var names:Dictionary[StringName, bool] = {}
	record._bind_tree( _tree, slots, names )

	if not slots.is_empty():
		_tree.rebuild_walks( slots )

	# The new branch is the last child, so its maps go in front of this parent's segment.
	_tree.splice_branch( record )
	_tree.request_patch( names )

	_tree.release_change()


## Detaches [param record] when this responder is its parent. The caller keeps the record.
func remove_responder( record:Responder ) -> void:
	assert( is_instance_valid( record ), "invalid Responder")
	assert( record.parent == self, "Responder already has a parent")

	var linked:bool = is_instance_valid( _tree )
	if linked:
		await _tree.wait_change()

	record.parent = null
	children.erase( record )

	var slots:Dictionary[StringName, bool] = {}
	var names:Dictionary[StringName, bool] = {}
	record._unbind_tree( slots, names )

	if not linked:
		return

	if not slots.is_empty():
		_tree.drop_unlinked( slots )

	# Survivors stay in order. A contributing map may have freed its actions.
	_tree.drop_unlinked_layers()
	if not names.is_empty():
		_tree.sweep_cached_events()

	_tree.request_patch( names )

	_tree.release_change()


## Detaches and returns the last child. Returns null when [member children] is empty.
func pop_responder() -> Responder:
	if children.is_empty():
		return null

	var record:Responder = children[-1]
	await remove_responder( record )
	return record


func _bind_tree(
			tree:ResponderTree,
			slots:Dictionary[StringName, bool],
			names:Dictionary[StringName, bool] ) -> void:
	_tree = tree
	if active:
		# Collect slot names
		for slot:StringName in _callbacks.keys():
			if _callbacks[slot].is_valid():
				slots[slot] = true

		# collect map names
		if is_instance_valid(input_map):
			for action_name:StringName in input_map.actions:
				names[action_name] = true

	for child:Responder in children:
		child._bind_tree( tree, slots, names )


func _unbind_tree(
			slots:Dictionary[StringName, bool],
			names:Dictionary[StringName, bool] ) -> void:
	if active:
		# Collect slot names
		for slot:StringName in _callbacks.keys():
			if _callbacks[slot].is_valid():
				slots[slot] = true

		# collect map names
		if is_instance_valid(input_map):
			for action_name:StringName in input_map.actions:
				names[action_name] = true

	_tree = null
	for child:Responder in children:
		child._unbind_tree( slots, names )

#endregion Children
