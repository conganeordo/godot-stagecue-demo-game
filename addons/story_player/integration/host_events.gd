class_name NovelHostEvents
extends RefCounted
## Keeps trusted Godot callables out of the data-only compiler and session.

var _registered := {}
var _bindings := {}
var _hooks := {}

func register(id: String, callback: Callable, external: bool, run_on_skip: bool) -> bool:
	if not id.is_valid_identifier() or not callback.is_valid():
		return false
	_registered[id] = {"callback":callback,"external":external,"run_on_skip":run_on_skip}
	return true

func unregister(id: String) -> void:
	_registered.erase(id)

func bind_session(bindings: Dictionary, hooks: Dictionary) -> void:
	_bindings = bindings
	_hooks = hooks

func retire(owner: Node, epoch: int, session: NovelStorySession, reason: String) -> void:
	if session and session.mode not in ["idle","ended","failed","cancelled"] and _hooks.has("cancelled"):
		_emit_cancelled.call_deferred(weakref(owner),_hooks.cancelled,_context(epoch,session,{"reason":reason}))
	bind_session({}, {})

func _emit_cancelled(ref: WeakRef, callback: Callable, context: Dictionary) -> void:
	var owner: Variant = ref.get_ref()
	if is_instance_valid(owner):
		_emit(owner,callback,context)

func lifecycle(owner: Node, epoch: int, session: NovelStorySession, name: String, details: Dictionary) -> void:
	_emit(owner,_hooks.get(name,Callable()),_context(epoch,session,details))

func invoke(owner: Node, epoch: int, session: NovelStorySession, id: String, data: Dictionary) -> void:
	var entry: Dictionary = _bindings.get(id,{})
	if entry.is_empty():
		entry = _registered.get(id,{})
		if not entry.get("external",false):
			return
	if session.skipping and not entry.get("run_on_skip",false):
		return
	_emit(owner,entry.callback,_context(epoch,session,{"id":id,"data":data}))

func _context(epoch: int, session: NovelStorySession, details: Dictionary) -> Dictionary:
	var context := details.duplicate(true)
	context.epoch = epoch
	context.flags = session.flags.duplicate(true) if session else {}
	context.skipping = session.skipping if session else false
	return context

func _emit(owner: Node, callback: Callable, context: Dictionary) -> void:
	if callback.is_valid():
		callback.call(owner,context)
