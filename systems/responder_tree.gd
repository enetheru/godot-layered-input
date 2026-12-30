extends RefCounted

##[codeblock lang=text]
##│ ___                          _           _____
##│| _ \___ ____ __  ___ _ _  __| |___ _ _  |_   _| _ ___ ___
##│|   / -_|_-< '_ \/ _ \ ' \/ _` / -_) '_|   | || '_/ -_) -_)
##│|_|_\___/__/ .__/\___/_||_\__,_\___|_|     |_||_| \___\___|
##╰───────────|_|───────────────────────────────────────────────
##[/codeblock]Orders responders and runs each input pass.
##
## Children are stored first to last under [member root]. Each walk reverses that order, so the last child is index 0 and sees the event first.
##[br][br]
## A pass calls the callables copied at its start, and stops when the viewport is handled.
##[br][br]
## [member effective_map] keeps the first write of each name. The startup engine map fills a name the responders left empty, and that fill keeps the engine's events.
## A stock row that already shares those events stays. A layer edit rewrites the names that layer owns.

## Record script.
const Responder = preload( "responder.gd" )

## Engine and project-config reads and writes.
const EngineBridge = preload( "engine_bridge.gd" )

## Stock root map. Assigned when the caller passes no map.
const DefaultInputMap:CustomInputMap = preload( "../settings/default_input_map.tres" )

## Callback property names, in pass order.
const CALLBACK_SLOTS:Array[StringName] = [
	&"_input",
	&"_shortcut_input",
	&"_unhandled_key_input",
	&"_unhandled_input",
]

# _rebuild_checked uses this when root has been freed, then drops the queue.
const _RebuildRootGone:String = "The root is gone."

# No splice since the last compose. A patch then scans every layer.
const _LAYER_EDIT_NONE:int = 2147483647

# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

# >==================================[ Tree ]==================================<

## Root responder. The tree holds it, and its parent stays empty.
var root:Responder = Responder.new()

# >==============================[ Input passes ]==============================<

## Front-to-back responders for [code]_input[/code].
var input_walk:Array[Responder] = []

## Front-to-back responders for [code]_shortcut_input[/code].
var shortcut_input_walk:Array[Responder] = []

## Front-to-back responders for [code]_unhandled_key_input[/code].
var unhandled_key_input_walk:Array[Responder] = []

## Front-to-back responders for [code]_unhandled_input[/code].
var unhandled_input_walk:Array[Responder] = []

# Slot name selects the list the pass will copy. The array object stays the one the passes hold.
var _walks:Dictionary[StringName, Array] = {
	&"_input": input_walk,
	&"_shortcut_input": shortcut_input_walk,
	&"_unhandled_key_input": unhandled_key_input_walk,
	&"_unhandled_input": unhandled_input_walk,
}

# Callables in the same order as [member _walks]. A pass reads this list. A write during the pass replaces the array.
var _input_calls:Array[Callable] = []
var _shortcut_input_calls:Array[Callable] = []
var _unhandled_key_input_calls:Array[Callable] = []
var _unhandled_input_calls:Array[Callable] = []

var _calls:Dictionary[StringName, Array] = {
	&"_input": _input_calls,
	&"_shortcut_input": _shortcut_input_calls,
	&"_unhandled_key_input": _unhandled_key_input_calls,
	&"_unhandled_input": _unhandled_input_calls,
}

# Generation of each call array.
# A write while a pass holds that generation replaces the array and bumps this.
var _call_gen:Dictionary[StringName, int] = {
	&"_input": 0,
	&"_shortcut_input": 0,
	&"_unhandled_key_input": 0,
	&"_unhandled_input": 0,
}

# Generations a pass is still reading.
# The matching write copies instead of editing that array.
var _live_gens:Dictionary[StringName, Array] = {
	&"_input": [],
	&"_shortcut_input": [],
	&"_unhandled_key_input": [],
	&"_unhandled_input": [],
}

# >=================================[ Layers ]=================================<

# Contributing maps, front first. A splice edits this in place. A dirty list is collected again.
var _layers:Array[CustomInputMap] = []

# Responder for the map at the same index. Two responders can share one map.
var _layer_records:Array[Responder] = []

# Place of each cached responder. The list stores maps, so a shared map needs this.
var _layer_place:Dictionary[Responder, int] = {}

# The next compose collects _layers when this is set. A splice leaves it clear.
var layers_dirty:bool = true

# Front-most spliced index since the last compose. A name before it can keep its winner.
var _layer_edit:int = _LAYER_EDIT_NONE

# >=============================[ Resolve memory ]=============================<

## Table composed from contributing maps, front first.
var effective_map:CustomInputMap

# Action that won each name on the last resolve.
var _winner_action:Dictionary[StringName, InputAction] = {}

# InputAction._revision stored with that resolve. A later edit forces a new resolve.
var _winner_rev:Dictionary[StringName, int] = {}

# Share flag stored with that resolve. A stock row shares events. A gameplay row keeps copies.
var _winner_share:Dictionary[StringName, bool] = {}

# Baseline last walked. The same object skips that walk. A dropped name is resolved on its own.
var _baseline_seen:CustomInputMap

# Names filled from the baseline because no layer wrote them.
# Set. The bool is never read.
var _baseline_only:Dictionary[StringName, bool] = {}

# Gameplay event copies, keyed by the source action. A quiet compose reuses them.
var _dup_events:Dictionary[int, Dictionary] = {}

# >=============================[ Rebuild queue ]==============================<

# A second request in the same idle waits on this, so the engine sees one table.
var _rebuild_scheduled:bool = false

# Held across the engine write and the map signal, so an edit from that signal becomes a follow-up.
var _rebuilding:bool = false

# The deferred kick is already posted. A second schedule waits for that kick.
var _kick_queued:bool = false

# The queued compose rewrites every name. A patch leaves this clear.
var _full:bool = false

# Names a layer edit owns, kept until idle so that compose can skip the stock map.
# Set. The bool is never read.
var _patch_names:Dictionary[StringName, bool] = {}

# >==============================[ Rebuild lock ]==============================<

# Held on the main thread from the start of a rebuild until the engine write returns.
var _change_lock:Mutex = Mutex.new()

# True while this thread holds [member _change_lock] for a rebuild. A recursive try_lock would otherwise succeed.
var _rebuild_lock_held:bool = false

# >=============================[ Worker handoff ]=============================<

# Pool task for the compose that is running. -1 when the pool is not holding one.
var _task_id:int = -1

# Dirty names from the worker. The main thread writes them before the lock opens.
# Set. The bool is never read.
var _worker_dirty:Dictionary[StringName, bool] = {}

# Names left for the main thread to drop from InputMap. The worker must not query InputMap.
# Set. The bool is never read.
var _engine_absent:Dictionary[StringName, bool] = {}

# >=============================[ Event delivery ]=============================<

# True while a released event is inside push_input. That pass must not wait again.
var delivering:bool = false


#            ███████ ██  ██████  ███    ██  █████  ██      ███████             #
#            ██      ██ ██       ████   ██ ██   ██ ██      ██                  #
#            ███████ ██ ██   ███ ██ ██  ██ ███████ ██      ███████             #
#                 ██ ██ ██    ██ ██  ██ ██ ██   ██ ██           ██             #
#            ███████ ██  ██████  ██   ████ ██   ██ ███████ ███████             #
func                        _________SIGNALS_________              ()->void:pass

## Emitted with the settled table while a rebuild is still marked running.
signal input_map_changed( effective:CustomInputMap )

## Emitted when a queued rebuild has settled and no follow-up is waiting.
signal rebuild_finished

## Emitted when a walk's membership changes, or the rebuild hold opens or closes.
signal passes_changed

# Resumes events and tree edits in the order they started waiting.
# Emitted on the main thread after the engine write. Emit returns when that drain has stopped.
signal _release


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

## Creates the active root. [param map] replaces the stock map when set.
func _init( map:CustomInputMap = null ) -> void:
	# Before request_rebuild. A later read would see the merged table.
	var _baseline:CustomInputMap = EngineBridge.engine_baseline
	root._tree = self
	root.input_map = DefaultInputMap if map == null else map
	request_rebuild()


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## Detaches [param record] from its parent.
## When [param record] has no tree, the call warns and returns.
func remove_responder( record:Responder ) -> void:
	assert( record != root, "ResponderTree.remove_responder: record is the root" )
	# A hide can ask before add has linked the record.
	if not is_instance_valid( record._tree ):
		push_warning( "ResponderTree.remove_responder: record is not in a tree" )
		return

	await record.parent.remove_responder( record )


#region Walks
#MARK: Walks
func                        __Walks__________________              ()->void:pass
# │__      __    _ _
# │\ \    / /_ _| | |__ ___
# │ \ \/\/ / _` | | / /(_-<
# │  \_/\_/\__,_|_|_\_\/__/
# ╰─────────────────────────

# A pass reads the stored array. A write while that generation is live copies first, then edits the copy.
# The dictionary value is an untyped Array. Assigning duplicate() into Array[Callable] throws.
func _writable_calls( slot:StringName ) -> Array:
	var live:Array = _live_gens[slot]
	var gen:int = _call_gen[slot]
	if not live.has( gen ):
		return _calls[slot]

	var fresh:Array[Callable] = []
	fresh.assign( _calls[slot] )
	_calls[slot] = fresh
	_call_gen[slot] = gen + 1
	match slot:
		&"_input":
			_input_calls = fresh
		&"_shortcut_input":
			_shortcut_input_calls = fresh
		&"_unhandled_key_input":
			_unhandled_key_input_calls = fresh
		&"_unhandled_input":
			_unhandled_input_calls = fresh
	return fresh


## An insertion has no stored index, so these walks are collected again.
## Last child is visited first, then the record, which is the order a pass reads.
## Each stored array is cleared and filled in place.
## [param slots] is a set of callback names. The bool is never read.
func rebuild_walks( slots:Dictionary[StringName,bool] ) -> void:
	for slot:StringName in slots:
		_walks[slot].clear()
		_writable_calls( slot ).clear()

	_collect_walks( root, slots )
	passes_changed.emit()


## Turning a record on puts it back in every filled walk.
## The index comes from one collect.
func rebuild_record( record:Responder ) -> void:
	# Set of filled callback names. The bool is never read.
	var slots:Dictionary[StringName, bool] = {}
	for slot:StringName in CALLBACK_SLOTS:
		if record._callbacks[slot].is_valid():
			slots[slot] = true

	if slots.is_empty():
		return

	rebuild_walks( slots )


## remove_responder has already cleared _tree on the detached branch.
## Survivors stay in the stored order. A pass already reading this slot keeps that call array.
## [param slots] is a set of callback names. The bool is never read.
func drop_unlinked( slots:Dictionary[StringName, bool] ) -> void:
	for slot:StringName in slots:
		var walk:Array[Responder] = _walks[slot]
		var calls:Array = _writable_calls( slot )
		var write:int = 0
		for index:int in walk.size():
			var record:Responder = walk[index]
			if is_instance_valid( record ) and record._tree == self:
				walk[write] = record
				calls[write] = calls[index]
				write += 1

		if write != walk.size():
			if walk.resize( write ) != OK:
				push_error( "ResponderTree.drop_unlinked: walk resize failed" )
			if calls.resize( write ) != OK:
				push_error( "ResponderTree.drop_unlinked: call resize failed" )

	passes_changed.emit()


## set_active(false) and a cleared slot drop one record. Other members stay.
func erase_from_walk( record:Responder, slot:StringName ) -> void:
	var walk:Array[Responder] = _walks[slot]
	var index:int = walk.find( record )
	if index < 0:
		return

	walk.remove_at( index )
	_writable_calls( slot ).remove_at( index )
	passes_changed.emit()


## The record keeps its place. A rebind writes the callable the next pass will read.
func replace_call( record:Responder, slot:StringName, value:Callable ) -> void:
	var index:int = _walks[slot].find( record )
	if index < 0:
		return

	_writable_calls( slot )[index] = value


# _rebuild_walks calls this after the destination walks are clear.
# FIXME use a non recursive method.
# [param slots] is a set of callback names. The bool is never read.
func _collect_walks( record:Responder, slots:Dictionary[StringName,bool] ) -> void:
	var kids:Array[Responder] = record.children
	for index:int in range( kids.size() - 1, -1, -1 ):
		_collect_walks( kids[index], slots )

	for slot:StringName in slots:
		# An inactive record, or an empty slot, is not a member of the pass.
		if record.active and record._callbacks[slot].is_valid():
			_walks[slot].append( record )
			_calls[slot].append( record._callbacks[slot] )


#endregion Walks


#region Rebuild
#MARK: Rebuild
func                        __Rebuild________________              ()->void:pass
# │ ___     _         _ _    _
# │| _ \___| |__ _  _(_) |__| |
# │|   / -_) '_ \ || | | / _` |
# │|_|_\___|_.__/\_,_|_|_\__,_|
# ╰─────────────────────────────



## Queues one deferred rebuild of the whole table. Further requests wait for that rebuild to finish.
func request_rebuild() -> void:
	_full = true
	if not _rebuild_scheduled:
		_schedule_rebuild()

## Queues one deferred rewrite of the keys in [param names].
## A full rebuild already queued covers those names.
## [param names] is a set. The bool is never read.
func request_patch( names:Dictionary[StringName, bool] ) -> void:
	if _full or names.is_empty():
		return

	var before:int = _patch_names.size()
	for action_name:StringName in names:
		_patch_names[action_name] = true

	if _patch_names.size() > before or not _rebuild_scheduled:
		_schedule_rebuild()

## Suspends until [signal rebuild_finished] while a rebuild is queued or running.
func until_rebuilt() -> void:
	while _rebuild_scheduled or _rebuilding:
		await rebuild_finished

# Callers return when _rebuild_scheduled is already set, so this is entered once per queued compose.
# Do not defer while _rebuilding. The running compose defers the one follow-up.
# A defer here as well would line up a second rebuild.
# The kick stays deferred so a flag cleared before idle still cancels. The pool task is the heavy compose.
func _schedule_rebuild() -> void:
	_rebuild_scheduled = true
	passes_changed.emit()

	if _rebuilding or _kick_queued:
		return

	_kick_queued = true

	_rebuild_checked.call_deferred()


# Idle entry. A freed root drops the queue and wakes until_rebuilt.
# A consumed queue releases held events. An empty reason posts the live compose.
func _rebuild_checked() -> bool:
	_kick_queued = false
	# Empty when an idle compose may run.
	var reason:String = ""
	if _rebuilding:
		reason = "A compose is in progress."
	elif not _rebuild_scheduled:
		reason = "The queue was consumed."
	elif not is_instance_valid( root ):
		reason = _RebuildRootGone
	if reason.is_empty():
		# Taken here, not when the rebuild is queued, so later edits in this frame join this compose.
		_hold_rebuild_lock()
		var full:bool = _full
		# Set of names this compose will patch. The bool is never read.
		var pending:Dictionary[StringName, bool] = {}
		if not full:
			# The queued names are already that set. Hand the dictionary over.
			pending = _patch_names
			_patch_names = {}

		_full = false
		if full:
			_patch_names.clear()
		_rebuild_scheduled = false
		_rebuilding = true
		if effective_map == null:
			effective_map = CustomInputMap.new()
			full = true

		_task_id = WorkerThreadPool.add_task(
				_compose_locked.bind( full, pending ), true, "Rebuild InputMap" )
		if _task_id < 0:
			_compose_locked( full, pending )
			_apply_worker()
		return true

	if reason == _RebuildRootGone:
		_drop_queue()
		return false

	# The queue was consumed. Release the hold taken when it was scheduled.
	if not _rebuilding:
		_drop_rebuild_lock()
		_release.emit()
		passes_changed.emit()
	return false


# Precondition: root is live and no compose is in progress.
# A direct call composes every name on the caller. The scheduled path does not use this.
func _rebuild( force_full:bool = true ) -> void:
	assert( not _rebuilding, "ResponderTree._rebuild: compose is in progress" )
	assert( is_instance_valid( root ), "ResponderTree._rebuild: root is gone" )

	_hold_rebuild_lock()

	# The queue flags are cleared before the walk, so this compose keeps its scope in locals.
	var full:bool = force_full or _full
	# Set of names this compose will patch. The bool is never read.
	var pending:Dictionary[StringName, bool] = {}
	if not full:
		# The queued names are already that set. Hand the dictionary over.
		pending = _patch_names
		_patch_names = {}

	# The queue opens before the walk.
	# _rebuilding stays up through the map signal so a new request is the one follow-up.
	_full = false
	if full:
		_patch_names.clear()
	_rebuild_scheduled = false
	_rebuilding = true

	# Compose needs a table. The first one writes every name.
	if effective_map == null:
		effective_map = CustomInputMap.new()
		full = true

	# Fold the queued scope. An unchanged winning action stays, and the changed names are kept for the engine.
	# Set. The bool is never read.
	var dirty:Dictionary[StringName, bool] = {}
	if full:
		_compose_all( dirty )
	else:
		_compose_names( pending, dirty )

	# Changed names go to the engine while listeners still see a running compose.
	# A request from them is deferred once, and a quiet compose wakes until_rebuilt.
	_write_dirty( dirty )
	input_map_changed.emit( effective_map )
	_finish_after_write()


func _drop_queue() -> void:
	_rebuild_scheduled = false
	_kick_queued = false
	_rebuilding = false
	_task_id = -1
	_full = false
	_patch_names.clear()
	_layer_edit = _LAYER_EDIT_NONE
	_worker_dirty.clear()
	_engine_absent.clear()
	_drop_rebuild_lock()

	_release.emit()
	passes_changed.emit()
	rebuild_finished.emit()

#endregion Rebuild


#region Lock
#MARK: Lock
func                        __Lock___________________              ()->void:pass
# │ _            _
# │| |   ___  __| |__
# │| |__/ _ \/ _| / /
# │|____\___/\__|_\_\
# ╰───────────────────

# A linked change calls this before it touches the tree. The lock is held on return.
# An edit during a rebuild waits here, in the same chain as an event that arrived first.
func wait_change() -> void:
	if not _rebuild_lock_held and not _rebuilding and _change_lock.try_lock():
		return

	while true:
		await _release

		if not _rebuild_lock_held and not _rebuilding and _change_lock.try_lock():
			return


func release_change() -> void:
	_change_lock.unlock()


# One hold per rebuild. A mutator on this thread already holds [member _change_lock], so try_lock cannot tell them apart.
func _hold_rebuild_lock() -> void:
	if _rebuild_lock_held:
		return

	_change_lock.lock()
	_rebuild_lock_held = true


func _drop_rebuild_lock() -> void:
	if not _rebuild_lock_held:
		return

	_rebuild_lock_held = false
	_change_lock.unlock()

#endregion Lock


#region Run
#MARK: Run
func                        __Run____________________              ()->void:pass
# │ ___
# │| _ \_  _ _ _
# │|   / || | ' \
# │|_|_\\_,_|_||_|
# ╰────────────────






func _apply_worker() -> void:
	_task_id = -1
	if not is_instance_valid( root ):
		_drop_queue()
		return

	_write_dirty( _worker_dirty )
	_worker_dirty.clear()

	input_map_changed.emit( effective_map )
	_finish_after_write()


func _finish_after_write() -> void:
	# The engine write has returned. Waiters resume in arrival order, then one follow-up.
	_rebuilding = false
	_drop_rebuild_lock()

	_release.emit()

	if _rebuild_scheduled:
		if not _kick_queued:
			_kick_queued = true

			_rebuild_checked.call_deferred()

		passes_changed.emit()
		return

	passes_changed.emit()
	rebuild_finished.emit()

#endregion Run


#region Layers
#MARK: Layers
func                        __Layers_________________              ()->void:pass
# │ _
# │| |   __ _ _  _ ___ _ _ ___
# │| |__/ _` | || / -_) '_(_-<
# │|____\__,_|\_, \___|_| /__/
# ╰───────────|__/─────────────

# The cached list is the reverse of _collect_maps. A splice keeps it, and this runs when the list is dirty.
func _ensure_layers() -> void:
	_layers.clear()
	_layer_records.clear()
	_layer_place.clear()

	_collect_layers( root )
	_layers.reverse()
	_layer_records.reverse()
	_sync_layer_at( 0 )
	layers_dirty = false


# Same walk as _collect_maps. The record list stays aligned with the maps.
func _collect_layers( record:Responder ) -> void:
	if is_instance_valid( record.input_map ) and record.active:
		_layers.append( record.input_map )
		_layer_records.append( record )

	for child:Responder in record.children:
		# avoid a recursive call if the child has no children.
		if child.children.is_empty():
			if is_instance_valid( child.input_map ) and child.active:
				_layers.append( child.input_map )
				_layer_records.append( child )
		else:
			_collect_layers( child )


## add_responder has linked [param record] as the last child.
## That branch is not in the list yet, so its maps insert as one block.
func splice_branch( record:Responder ) -> void:
	if layers_dirty:
		return

	var maps:Array[CustomInputMap] = []
	var records:Array[Responder] = []
	_collect_branch( record, maps, records )
	if maps.is_empty():
		return

	_insert_block( _cached_place( record ), maps, records )


## set_input_map swapped one contributing map for another. The record keeps its place.
func replace_layer( record:Responder ) -> void:
	if layers_dirty:
		return

	if not _layer_place.has( record ):
		layers_dirty = true
		return

	var place:int = _layer_place[record]
	_layers[place] = record.input_map
	if place < _layer_edit:
		_layer_edit = place


## set_active(true), or a map gained while active, inserts this one record.
func insert_layer( record:Responder ) -> void:
	if layers_dirty or _layer_place.has( record ):
		return

	if not is_instance_valid( record.input_map ) or not record.active:
		return

	var maps:Array[CustomInputMap] = []
	var records:Array[Responder] = []
	maps.append( record.input_map )
	records.append( record )
	_insert_block( _cached_place( record ), maps, records )


## set_active(false), or a cleared map, drops this one record. Children stay.
func erase_layer( record:Responder ) -> void:
	if layers_dirty:
		return

	if not _layer_place.has( record ):
		return

	var place:int = _layer_place[record]
	_layers.remove_at( place )
	_layer_records.remove_at( place )
	@warning_ignore("return_value_discarded")
	_layer_place.erase( record )
	if place < _layer_edit:
		_layer_edit = place

	_sync_layer_at( place )


## remove_responder has cleared _tree on the detached branch. Survivors stay in order.
func drop_unlinked_layers() -> void:
	if layers_dirty:
		return

	var write:int = 0
	var edit:int = -1
	for index:int in _layer_records.size():
		var record:Responder = _layer_records[index]
		if is_instance_valid( record ) and record._tree == self:
			if write != index:
				_layer_records[write] = record
				_layers[write] = _layers[index]
			write += 1
		else:
			if is_instance_valid( record ):
				@warning_ignore("return_value_discarded")
				_layer_place.erase( record )
			if edit < 0:
				edit = write

	if write == _layer_records.size():
		return

	if _layers.resize( write ) != OK:
		push_error( "ResponderTree.drop_unlinked_layers: layer resize failed" )
		layers_dirty = true
		return

	if _layer_records.resize( write ) != OK:
		push_error( "ResponderTree.drop_unlinked_layers: record resize failed" )
		layers_dirty = true
		return

	if edit < _layer_edit:
		_layer_edit = edit

	_sync_layer_at( edit )


# Front-first contributors in [param record]'s branch. The branch is not cached yet.
func _collect_branch(
			record:Responder,
			maps:Array[CustomInputMap],
			records:Array[Responder] ) -> void:
	var kids:Array[Responder] = record.children
	for index:int in range( kids.size() - 1, -1, -1 ):
		_collect_branch( kids[index], maps, records )

	if is_instance_valid( record.input_map ) and record.active:
		maps.append( record.input_map )
		records.append( record )


# Contributors already cached, strictly before [param target]'s own slot.
func _cached_place( target:Responder ) -> int:
	var count:Array[int] = [0]
	# The bool says the target was reached. The count is what this place uses.
	@warning_ignore("return_value_discarded")
	_count_cached( root, target, count )
	return count[0]


# Returns once [param target]'s own slot is reached. Cached layers before that slot increment [param count].
func _count_cached( node:Responder, target:Responder, count:Array[int] ) -> bool:
	var kids:Array[Responder] = node.children
	for index:int in range( kids.size() - 1, -1, -1 ):
		if _count_cached( kids[index], target, count ):
			return true

	if node == target:
		return true

	if _layer_place.has( node ):
		count[0] += 1
	return false


# [param maps] and [param records] are one front-first block. Later entries shift up.
func _insert_block(
			place:int,
			maps:Array[CustomInputMap],
			records:Array[Responder] ) -> void:
	var add:int = maps.size()
	var end:int = _layers.size()
	if _layers.resize( end + add ) != OK:
		push_error( "ResponderTree._insert_block: layer resize failed" )
		layers_dirty = true
		return

	if _layer_records.resize( end + add ) != OK:
		if _layers.resize( end ) != OK:
			push_error( "ResponderTree._insert_block: layer shrink failed" )
		push_error( "ResponderTree._insert_block: record resize failed" )
		layers_dirty = true
		return

	for index:int in range( end - 1, place - 1, -1 ):
		_layers[index + add] = _layers[index]
		_layer_records[index + add] = _layer_records[index]

	for index:int in add:
		_layers[place + index] = maps[index]
		_layer_records[place + index] = records[index]

	if place < _layer_edit:
		_layer_edit = place

	_sync_layer_at( place )


func _sync_layer_at( from:int ) -> void:
	for index:int in range( from, _layer_records.size() ):
		_layer_place[_layer_records[index]] = index


# An inactive parent stays out of the table.
# An active child is still a layer of its own.
func _collect_maps( record:Responder, out:Array[CustomInputMap] ) -> void:
	if is_instance_valid( record.input_map ) and record.active:
		out.append( record.input_map )

	for child:Responder in record.children:
		# avoid a recursive call if the child has no children.
		if child.children.is_empty():
			if is_instance_valid( child.input_map ) and child.active:
				out.append( child.input_map )
		else:
			_collect_maps( child, out )

#endregion Layers


#region Compose
#MARK: Compose
func                        __Compose________________              ()->void:pass
# │  ___
# │ / __|___ _ __  _ __  ___ ___ ___
# │| (__/ _ \ '  \| '_ \/ _ (_-</ -_)
# │ \___\___/_|_|_| .__/\___/__/\___|
# ╰───────────────|_|─────────────────

# The main thread already holds the lock. This only composes, then posts the engine write.
# [param pending] is a set of names. The bool is never read.
func _compose_locked(
			full:bool,
			pending:Dictionary[StringName, bool] ) -> void:
	# Set of names the engine write will apply. The bool is never read.
	var dirty:Dictionary[StringName, bool] = {}
	if full:
		_compose_all( dirty )
	else:
		_compose_names( pending, dirty )

	_worker_dirty = dirty

	# The fallback path applies on the caller. A pool task posts the write back here.
	if _task_id < 0:
		return

	_apply_worker.call_deferred()


# Callers of _rebuild have a live root.
# Front write stays, then the startup map fills a name nobody wrote. A row that already matches is left in place.
# [param dirty] is a set of names. The bool is never read.
func _compose_all( dirty:Dictionary[StringName, bool] ) -> void:
	# Every name is resolved here. A later patch must not reuse this compose's splice index.
	_layer_edit = _LAYER_EDIT_NONE
	if layers_dirty:
		_ensure_layers()
	# Names a layer already wrote. Set. The bool is never read.
	var claimed:Dictionary[StringName, bool] = {}
	var filling:bool = effective_map.actions.is_empty()

	# An empty table has no stored winners. The next resolve fills them.
	if filling:
		_winner_action.clear()
		_winner_rev.clear()
		_winner_share.clear()
		_baseline_only.clear()
		_baseline_seen = null

	var baseline:CustomInputMap = EngineBridge.engine_baseline
	for layer:CustomInputMap in _layers:
		# Stock and the startup engine map are the rows a later compose must not copy.
		var share:bool = layer == DefaultInputMap or layer == baseline
		for action_name:StringName in layer.actions:
			if claimed.has( action_name ):
				continue

			claimed[action_name] = true
			var layer_row:InputAction = layer.actions[action_name]
			_resolve_name( action_name, layer_row, share, filling, dirty, false )

	# This baseline object is unchanged. Each dropped name it still has is resolved on its own.
	var baseline_holds:bool = false
	var uncovered:Array[StringName] = []
	if not filling and is_instance_valid( _baseline_seen ) and _baseline_seen == baseline:
		baseline_holds = true
		for action_name:StringName in _winner_action:
			if _baseline_only.has( action_name ) or claimed.has( action_name ):
				continue
			if baseline.actions.has( action_name ):
				uncovered.append( action_name )

	if baseline_holds:
		# Keep the baseline names claimed so the release scan leaves them.
		var covered:Array[StringName] = []
		for action_name:StringName in _baseline_only:
			if claimed.has( action_name ):
				covered.append( action_name )
				continue
			claimed[action_name] = true
		for action_name:StringName in covered:
			@warning_ignore("return_value_discarded")
			_baseline_only.erase( action_name )

		# These names fell through. The claim sweep has to finish first, or it would drop them from _baseline_only.
		for action_name:StringName in uncovered:
			claimed[action_name] = true
			var baseline_row:InputAction = baseline.actions[action_name]
			_resolve_name( action_name, baseline_row, true, filling, dirty, true )
	else:
		# Fold every baseline name no layer wrote, and remember that set.
		_baseline_seen = baseline
		_baseline_only.clear()
		for action_name:StringName in baseline.actions:
			if claimed.has( action_name ):
				continue

			claimed[action_name] = true
			var baseline_row:InputAction = baseline.actions[action_name]
			_resolve_name( action_name, baseline_row, true, filling, dirty, true )

	if effective_map.actions.size() == claimed.size():
		return

	var present:Array[StringName] = effective_map.actions.keys()
	for action_name:StringName in present:
		if claimed.has( action_name ):
			continue

		@warning_ignore("return_value_discarded")
		effective_map.actions.erase( action_name )
		dirty[action_name] = true
		_forget_name( action_name )


# Callers of _rebuild have a live root, and this runs only for a patch.
# A layer edit owns a few names. The other rows, including stock, stay where they are.
# [param names] and [param dirty] are sets. The bool is never read.
func _compose_names(
			names:Dictionary[StringName, bool],
			dirty:Dictionary[StringName, bool] ) -> void:
	var edit:int = _layer_edit
	_layer_edit = _LAYER_EDIT_NONE
	if layers_dirty:
		_ensure_layers()
		# The list was collected again. The splice index belongs to the old list.
		edit = 0

	if edit > _layers.size():
		edit = _layers.size()

	var baseline:CustomInputMap = EngineBridge.engine_baseline
	for action_name:StringName in names:
		# A map in front of the edit still owns the name. The stored winner stays.
		var front:CustomInputMap = null
		for index:int in edit:
			var layer:CustomInputMap = _layers[index]
			if layer.actions.has( action_name ):
				front = layer
				break

		if front != null:
			var front_row:InputAction = front.actions[action_name]
			var front_share:bool = front == DefaultInputMap or front == baseline
			var front_rev:int = front_row._revision if front_row != null else 0
			if _winner_action.has( action_name ) \
			and _winner_action[action_name] == front_row \
			and _winner_rev[action_name] == front_rev \
			and _winner_share[action_name] == front_share:
				continue

			_resolve_name( action_name, front_row, front_share, false, dirty, false )
			continue

		# Layers are stored front first. The first map at or behind the edit wins.
		var winner:CustomInputMap = null
		for index:int in range( edit, _layers.size() ):
			var layer:CustomInputMap = _layers[index]
			if layer.actions.has( action_name ):
				winner = layer
				break

		var source:CustomInputMap = winner
		var share:bool = false
		var baseline_fill:bool = false
		if winner == null and baseline.actions.has( action_name ):
			source = baseline
			share = true
			baseline_fill = true

		if source == null:
			if effective_map.actions.has( action_name ):
				@warning_ignore("return_value_discarded")
				effective_map.actions.erase( action_name )
				dirty[action_name] = true
				_forget_name( action_name )
			else:
				# InputMap is main-thread only. The write checks this name.
				_engine_absent[action_name] = true
				_forget_name( action_name )
			continue

		if winner != null:
			# Stock and the startup engine map are the rows a later compose must not copy.
			share = winner == DefaultInputMap or winner == baseline

		var source_row:InputAction = source.actions[action_name]
		_resolve_name( action_name, source_row, share, false, dirty, baseline_fill )


# Drop copies whose source action has been freed.
func sweep_cached_events() -> void:
	var dead:Array[int] = []
	for id:int in _dup_events:
		var owner:WeakRef = _dup_events[id][&"owner"]
		if owner.get_ref() == null:
			dead.append( id )

	for id:int in dead:
		@warning_ignore("return_value_discarded")
		_dup_events.erase( id )


# The same source, revision, and share flag still produced the stored row.
# [param dirty] is a set of names. The bool is never read.
func _resolve_name(
			action_name:StringName,
			source_row:InputAction,
			share:bool,
			filling:bool,
			dirty:Dictionary[StringName, bool],
			baseline_fill:bool ) -> void:
	if baseline_fill:
		_baseline_only[action_name] = true
	elif _baseline_only.has( action_name ):
		@warning_ignore("return_value_discarded")
		_baseline_only.erase( action_name )

	var rev:int = source_row._revision if source_row != null else 0
	if not filling \
	and _winner_action.has( action_name ) \
	and _winner_action[action_name] == source_row \
	and _winner_rev[action_name] == rev \
	and _winner_share[action_name] == share:
		return

	var events:Array[InputEvent] = []
	if source_row != null:
		if share:
			events = source_row.events
		else:
			# Duplicated events for source_row. The copy stays while source_row still holds
			# the same event objects. A field edit on one of those objects is not seen here.
			var id:int = source_row.get_instance_id()
			var reused:bool = false
			if _dup_events.has( id ):
				var row:Dictionary = _dup_events[id]
				var owner:WeakRef = row[&"owner"]
				var held:Array[InputEvent] = row[&"source"]
				var live:Variant = owner.get_ref()
				var probe:CustomInputMap = root.input_map
				if live == source_row and is_instance_valid( probe ) \
				and probe._same_event_objects( source_row.events, held ):
					events = row[&"events"]
					reused = true
				# This id belonged to a freed action. Drop every freed copy before the id is reused.
				elif live == null:
					sweep_cached_events()

			if not reused:
				var stored:Array[InputEvent] = []
				var source:Array[InputEvent] = []
				var evs:Array[InputEvent] = source_row.events
				for i:int in evs.size():
					var ev:InputEvent = evs[i]
					if is_instance_valid( ev ):
						source.append( ev )
						stored.append( ev.duplicate() as InputEvent )

				_dup_events[id] = {
					&"owner": weakref( source_row ),
					&"events": stored,
					&"source": source,
				}
				events = stored

	# Settles one composed row on effective_map.
	# events are the objects to store. The caller has already chosen them.
	# An existing row with the same deadzone and the same event objects stays,
	# so a later compose does not allocate it again.
	# filling skips the dictionary probe. A fresh table uses it.
	# A null source_row stores a null placeholder.
	var row_changed:bool = false
	if source_row == null:
		if filling \
		or not effective_map.actions.has( action_name ) \
		or effective_map.actions[action_name] != null:
			effective_map.actions[action_name] = null
			row_changed = true
	else:
		var row_deadzone:float = source_row.deadzone
		var keep_row:bool = false
		if not filling and effective_map.actions.has( action_name ):
			var existing:InputAction = effective_map.actions[action_name]
			if existing != null \
					and is_equal_approx( existing.deadzone, row_deadzone ) \
					and effective_map._same_event_objects( existing.events, events ):
				keep_row = true

		if not keep_row:
			effective_map.actions[action_name] = InputAction.new( row_deadzone, events, false )
			row_changed = true

	if row_changed:
		dirty[action_name] = true
	_winner_action[action_name] = source_row
	_winner_rev[action_name] = rev
	_winner_share[action_name] = share


# The name left the table. The next compose must not keep the old winner.
func _forget_name( action_name:StringName ) -> void:
	@warning_ignore_start("return_value_discarded")
	_winner_action.erase( action_name )
	_winner_rev.erase( action_name )
	_winner_share.erase( action_name )
	_baseline_only.erase( action_name )
	@warning_ignore_restore("return_value_discarded")


# An unchanged name is already on the engine.
# A name that left the table has to leave the engine with it.
# [param dirty] is a set of names. The bool is never read.
func _write_dirty( dirty:Dictionary[StringName, bool] ) -> void:
	for action_name:StringName in _engine_absent:
		if InputMap.has_action( action_name ):
			dirty[action_name] = true

	_engine_absent.clear()

	var present:Array[StringName] = []
	for action_name:StringName in dirty:
		if effective_map.actions.has( action_name ):
			present.append( action_name )
		elif InputMap.has_action( action_name ):
			InputMap.erase_action( action_name )

	# An empty list writes every name. Nothing left on the table is not that.
	if not present.is_empty():
		EngineBridge.apply_to_engine( effective_map, present )

#endregion Compose


#region Dispatch
#MARK: Dispatch
func                        __Dispatch_______________              ()->void:pass
# │ ___  _               _      _
# │|   \(_)____ __  __ _| |_ __| |_
# │| |) | (_-< '_ \/ _` |  _/ _| ' \
# │|___/|_/__/ .__/\__,_|\__\__|_||_|
# ╰──────────|_|──────────────────────

## True while a rebuild is queued, running, or still holding the lock after the request.
func holds_input() -> bool:
	return _rebuild_lock_held or _rebuild_scheduled or _rebuilding


## Suspends until the rebuild that was in progress when this call started has been written.
## A tree edit that was already waiting ahead of this event keeps the event for the next rebuild.
func wait_input() -> void:
	while _rebuild_lock_held or _rebuild_scheduled or _rebuilding:
		await _release
		if not _rebuild_scheduled:
			return


# Callers return when the viewport is missing. This pass assumes that viewport is live.
# A pass that arrives after a rebuild was requested waits until that rebuild has written the map.
func dispatch( slot:StringName, viewport:Viewport, event:InputEvent ) -> void:
	if not delivering:
		await wait_input()

	# The cached array is the snapshot. A write during this pass replaces it, so this event keeps these callables.
	# The typed arrays are the ones a pass reads. The dictionary is the write path.
	var calls:Array
	match slot:
		&"_input":
			calls = _input_calls
		&"_shortcut_input":
			calls = _shortcut_input_calls
		&"_unhandled_key_input":
			calls = _unhandled_key_input_calls
		&"_unhandled_input":
			calls = _unhandled_input_calls
		_:
			calls = _calls[slot]
	var live:Array = _live_gens[slot]
	var gen:int = _call_gen[slot]
	live.append( gen )
	for cb:Callable in calls:
		if not cb.is_valid():
			continue

		await cb.call( event )
		if viewport.is_input_handled():
			break

	# This pass may return before a pass it started. Release this generation, not whichever is on top.
	live.remove_at( live.rfind( gen ) )

#endregion Dispatch
