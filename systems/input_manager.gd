class_name _InputManager
extends Node

##[codeblock lang=text]
##│ ___                _     __  __
##│|_ _|_ _  _ __ _  _| |_  |  \/  |__ _ _ _  __ _ __ _ ___ _ _
##│ | || ' \| '_ \ || |  _| | |\/| / _` | ' \/ _` / _` / -_) '_|
##│|___|_||_| .__/\_,_|\__| |_|  |_\__,_|_||_\__,_\__, \___|_|
##╰─────────|_|───────────────────────────────────|___/───────────
##[/codeblock]Owns one link tree and is the node the viewport calls.
##
## Registered as the [code]InputManager[/code] autoload. The class name is
## [code]_InputManager[/code] so the global name can match the autoload.
##[br][br]
## Layers are link responders. This node stays the last child of the scene root
## and forwards each input pass to the tree. The tree merges the active maps
## and writes the result onto the engine [InputMap].

const ResponderTree = preload( "responder_tree.gd" )
const Responder = preload( "responder.gd" )

## Stock root layer ([code]default_input_map.tres[/code] beside this script).
const DEFAULT_INPUT_MAP_UID:StringName = &"uid://6hh6cxvfe0kf"

# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

# cache the viewport
var viewport:Viewport

## The link tree this autoload dispatches.
var tree:ResponderTree

## Cached stock map from [constant DEFAULT_INPUT_MAP_UID].
static var _default_input_map:CustomInputMap

## The table the link tree last wrote.
var effective_map:CustomInputMap:
	get:
		if is_instance_valid(tree):
			return tree.effective_map
		return null


#            ███████ ██  ██████  ███    ██  █████  ██      ███████             #
#            ██      ██ ██       ████   ██ ██   ██ ██      ██                  #
#            ███████ ██ ██   ███ ██ ██  ██ ███████ ██      ███████             #
#                 ██ ██ ██    ██ ██  ██ ██ ██   ██ ██           ██             #
#            ███████ ██  ██████  ██   ████ ██   ██ ███████ ███████             #
func                        _________SIGNALS_________              ()->void:pass

## Emitted after the engine [InputMap] has been replaced.
signal input_map_changed( effective:CustomInputMap )

## Emitted when a rebuild has finished and no further rebuild is queued.
signal rebuild_finished


#             ███████ ██    ██ ███████ ███    ██ ████████ ███████              #
#             ██      ██    ██ ██      ████   ██    ██    ██                   #
#             █████   ██    ██ █████   ██ ██  ██    ██    ███████              #
#             ██       ██  ██  ██      ██  ██ ██    ██         ██              #
#             ███████   ████   ███████ ██   ████    ██    ███████              #
func                        __________EVENTS_________              ()->void:pass

func _on_parent_child_order_changed() -> void:
	var parent:Node = get_parent()
	if is_instance_valid( parent ):
		if get_index() != parent.get_child_count() - 1:
			parent.move_child( self, -1 )


## Turns a viewport callback on while its walk has a record.
## The input callback also stays on while another walk has a record, or a rebuild is open.
func _on_passes_changed() -> void:
	set_process_input(
			not tree.input_walk.is_empty()
			or not tree.shortcut_input_walk.is_empty()
			or not tree.unhandled_key_input_walk.is_empty()
			or not tree.unhandled_input_walk.is_empty()
			or tree.holds_input() )
	set_process_shortcut_input( not tree.shortcut_input_walk.is_empty() )
	set_process_unhandled_key_input( not tree.unhandled_key_input_walk.is_empty() )
	set_process_unhandled_input( not tree.unhandled_input_walk.is_empty() )


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

func _enter_tree() -> void:
	# FIXME: It seems impossible to enter the tree without a parent.
	# Also seems prudent to cache the parent
	var parent:Node = get_parent()
	if is_instance_valid(parent) \
	and not parent.child_order_changed.is_connected( _on_parent_child_order_changed ):
		var _order_hook:int = parent.child_order_changed.connect(
				_on_parent_child_order_changed,
				CONNECT_DEFERRED )

	tree = ResponderTree.new()
	# The composed map is this manager's composed map.
	var _map_hook:int = tree.input_map_changed.connect( input_map_changed.emit )
	# A finished tree rebuild is a finished manager rebuild.
	var _done_hook:int = tree.rebuild_finished.connect( rebuild_finished.emit )
	var _pass_hook:int = tree.passes_changed.connect( _on_passes_changed )

	# Cache the viewport
	viewport = get_viewport()

	# ResponderTree._init queued the rebuild before this connection existed.
	_on_passes_changed()


func _exit_tree() -> void:
	var parent:Node = get_parent()
	if is_instance_valid( parent ) \
	and parent.child_order_changed.is_connected( _on_parent_child_order_changed ):
		parent.child_order_changed.disconnect( _on_parent_child_order_changed )

	if is_instance_valid( tree ) \
	and tree.passes_changed.is_connected( _on_passes_changed ):
		tree.passes_changed.disconnect( _on_passes_changed )

	tree = null
	clear_default_input_map_cache()


func _input( event:InputEvent ) -> void:
	assert( is_instance_valid(tree), "missing ResponderTree" )
	assert( is_instance_valid(viewport), "missing Viewport" )
	if tree.holds_input() and not tree.delivering:
		# This pass runs first.
		# Marking handled stops the viewport, which does not await this function.
		viewport.set_input_as_handled()
		await tree.wait_input()

		# A responder may queue another rebuild during the replay.
		# That pass must not wait again.
		tree.delivering = true
		viewport.push_input( event, true )
		tree.delivering = false
		return

	# The viewport does not await this callback.
	# A sync listener finishes before the call returns.
	@warning_ignore("missing_await")
	tree.dispatch( &"_input", viewport, event )


func _shortcut_input( event:InputEvent ) -> void:
	assert( is_instance_valid(tree), "missing ResponderTree" )
	assert( is_instance_valid(viewport), "missing Viewport" )

	# No hold here.
	# _input marks the event handled, so this pass does not run until the replay.
	@warning_ignore("missing_await")
	tree.dispatch( &"_shortcut_input", viewport, event )


func _unhandled_key_input( event:InputEvent ) -> void:
	assert( is_instance_valid(tree), "missing ResponderTree" )
	assert( is_instance_valid(viewport), "missing Viewport" )

	# No hold here.
	# _input marks the event handled, so this pass does not run until the replay.
	@warning_ignore("missing_await")
	tree.dispatch( &"_unhandled_key_input", viewport, event )


func _unhandled_input( event:InputEvent ) -> void:
	assert( is_instance_valid(tree), "missing ResponderTree" )
	assert( is_instance_valid(viewport), "missing Viewport" )

	# No hold here.
	# _input marks the event handled, so this pass does not run until the replay.
	@warning_ignore("missing_await")
	tree.dispatch( &"_unhandled_input", viewport, event )


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## True while a held event is inside its replay [method Viewport.push_input].
## That call finishes before this returns false.
func is_action_delayed() -> bool:
	return is_instance_valid(tree) and tree.delivering


## Append [param record] under the link root.
func add_responder( record:Responder ) -> void:
	assert(is_instance_valid(tree), "missing ResponderTree")
	# Finishes before return unless a rebuild holds the lock.
	# Then the change waits inside the call.
	@warning_ignore("missing_await")
	tree.root.add_responder( record )


## Detach [param record] from the link tree.
func remove_responder( record:Responder ) -> void:
	# Quit exits this last autoload first, so a later unmount finds no tree.
	if not is_instance_valid(tree):
		return
	# Finishes before return unless a rebuild holds the lock.
	# Then the change waits inside the call.
	@warning_ignore("missing_await")
	tree.remove_responder( record )


## Queue one rebuild on the link tree.
func request_rebuild() -> void:
	assert(is_instance_valid(tree), "missing ResponderTree")
	tree.request_rebuild()


## Wait until the link tree has finished a queued rebuild.
func until_rebuilt() -> void:
	assert(is_instance_valid(tree), "missing ResponderTree")
	await tree.until_rebuilt()


## Stock root [CustomInputMap]. Loaded on first use.
static func get_default_input_map() -> CustomInputMap:
	if is_instance_valid( _default_input_map ):
		return _default_input_map
	var loaded:Resource = ResourceLoader.load(
			DEFAULT_INPUT_MAP_UID,
			"",
			ResourceLoader.CACHE_MODE_IGNORE )
	if loaded is CustomInputMap:
		_default_input_map = loaded as CustomInputMap
		return _default_input_map
	push_error( "InputManager.get_default_input_map: failed to load the stock map" )
	_default_input_map = CustomInputMap.new()
	return _default_input_map


## Drop the static stock map.
static func clear_default_input_map_cache() -> void:
	if is_instance_valid( _default_input_map ):
		_default_input_map.clear()
	_default_input_map = null
