class_name NovelStoryBuilder
extends RefCounted
## No demo dependencies. The compiled data goes through the normal player.
## Callables live only in these trusted GDScript build objects, never the source.

const HOOKS := ["opened","choice","finished","cancelled","restored"]
var _rows: Array = []
var _events := {}
var _hooks := {}

func rows() -> Array:
	return _rows.duplicate(true)

func build() -> Dictionary:
	return NovelStageScript.compile_steps(rows())

func event_bindings() -> Dictionary:
	return _events.duplicate()

func hooks() -> Dictionary:
	return _hooks.duplicate()

func command(op: String, args: Array) -> NovelStoryBuilder:
	_rows.append([op] + args.duplicate(true))
	return self

func label(id: String) -> NovelStoryBuilder: return command("label",[id])
func say(speaker: String, text: String) -> NovelStoryBuilder: return command("say",[speaker,text])
func wait(seconds: float) -> NovelStoryBuilder: return command("wait",[seconds])
func go_to(id: String) -> NovelStoryBuilder: return command("goto",[id])
func end(route: String) -> NovelStoryBuilder: return command("end",[route])
func background(asset: String) -> NovelStoryBuilder: return command("bg",[asset])
func legacy_portrait(asset: String) -> NovelStoryBuilder: return command("actor",[asset])
func music(asset: String) -> NovelStoryBuilder: return command("music",[asset])
func sound_effect(asset: String) -> NovelStoryBuilder: return command("sfx",[asset])
func voice(asset: String) -> NovelStoryBuilder: return command("voice",[asset])

func show_actor(id: String, asset: String, slot: String = "center", speaker: String = "") -> NovelStoryBuilder:
	return command("show",[id,asset,slot,id if speaker.is_empty() else speaker])

func pose(id: String, asset: String) -> NovelStoryBuilder: return command("pose",[id,asset])
func move(id: String, slot: String) -> NovelStoryBuilder: return command("move",[id,slot])
func frame_actor(id: String, framing: Dictionary) -> NovelStoryBuilder: return command("frame",[id,framing])
func exit_actor(id: String) -> NovelStoryBuilder: return command("exit",[id])
func visible(id: String, on: bool) -> NovelStoryBuilder: return command("visible",[id,on])
func light(id: String, state: String) -> NovelStoryBuilder: return command("light",[id,state])
func focus_many(ids: Array[String]) -> NovelStoryBuilder: return command("focus",["manual",ids])
func focus_speaker() -> NovelStoryBuilder: return command("focus",["auto",[]])

func value(id: String, scalar: Variant) -> NovelStoryBuilder:
	return command("set",[id,scalar])

func assign(id: String, expression: NovelBranchExpression) -> NovelStoryBuilder:
	return command("set_expr",[id,expression.source() if expression else "<invalid expression>"])

func branch(condition: NovelBranchExpression, destination: String) -> NovelStoryBuilder:
	return command("if_expr",[condition.source() if condition else "<invalid expression>",destination])

## The original equality condition has legacy missing-variable semantics.
func branch_if_equal(variable: String, value_to_match: Variant, destination: String) -> NovelStoryBuilder:
	return command("if",[variable,value_to_match,destination])

func choose(options: Array[NovelStoryOption]) -> NovelStoryBuilder:
	if options.is_empty():
		return command("choice",[[]])
	for item: NovelStoryOption in options:
		_rows.append(item.as_row() if item else ["option"])
	return self

## Legacy option rows: [text, destination] or [text, destination, flag, value].
func legacy_choice(options: Array, default: String = "") -> NovelStoryBuilder:
	return command("choice",[options] if default.is_empty() else [options,default])

func camera(zoom: float, x: float = 0.0, y: float = 0.0, seconds: float = 0.4) -> NovelStoryBuilder: return command("camera",[zoom,x,y,seconds])
func shake(strength: float = 7.0, seconds: float = 0.35) -> NovelStoryBuilder: return command("shake",[strength,seconds])
func flash(kind: String, seconds: float = 0.28, opacity: float = 0.3) -> NovelStoryBuilder: return command("flash",[kind,seconds,opacity])
func cg(asset: String) -> NovelStoryBuilder: return command("cg",[asset])
func filter(id: String) -> NovelStoryBuilder: return command("filter",[id])
func pose_live(id: String, pose_name: String) -> NovelStoryBuilder: return command("pose_live",[id,pose_name])
func animate(id: String, motion: String, loop: bool = false) -> NovelStoryBuilder: return command("animate",[id,motion,loop])
func rich_say(speaker: String, text: String) -> NovelStoryBuilder: return command("say_rich",[speaker,text])

func host_event(id: String, data: Dictionary = {}) -> NovelStoryBuilder:
	return command("host_event",[id,data])

func on_event(id: String, callback: Callable, run_on_skip: bool = false) -> NovelStoryBuilder:
	if id.is_valid_identifier() and callback.is_valid():
		_events[id] = {"callback":callback,"run_on_skip":run_on_skip}
	return self

func native_step(id: String, callback: Callable, data: Dictionary = {}, run_on_skip: bool = false) -> NovelStoryBuilder:
	return on_event(id,callback,run_on_skip).host_event(id,data)

func on_lifecycle(hook: String, callback: Callable) -> NovelStoryBuilder:
	if hook in HOOKS and callback.is_valid():
		_hooks[hook] = callback
	return self
