class_name NovelStorySession
extends RefCounted

signal event(op: String, args: Array)
signal finished(result: Dictionary)
signal failed(message: String)

var code: Dictionary
var flags := {}
var history: Array[Dictionary] = []
var read_lines := {}
var pc := 0
var mode := "idle"
var options: Array = []
var remaining := 0.0
var line_id := ""
var file_id := ""
var choice_default := ""
var choice_issue := ""
var skipping := false
const SKIP_LIMIT := 256

func start(program: Dictionary, identity: String, opened: Callable = Callable()) -> bool:
	if not program.get("errors", ["Invalid story"]).is_empty():
		failed.emit(str(program.errors))
		return false
	code = program
	file_id = identity
	flags.clear()
	history.clear()
	pc = 0
	choice_default = ""
	choice_issue = ""
	skipping = false
	mode = "starting"
	if opened.is_valid():
		opened.call()
	if mode != "cancelled":
		_pump()
	return mode not in ["failed","cancelled"]

func cancel() -> void:
	mode = "cancelled"

func advance() -> void:
	if mode == "line":
		read_lines[line_id] = true
		pc += 1
		_pump()

func choose(index: int) -> void:
	if mode != "choice" or index < 0 or index >= options.size():
		return
	pc = code.labels[options[index][1]]
	_pump()

func tick(seconds: float) -> void:
	if mode != "wait":
		return
	remaining -= seconds
	if remaining <= 0.0:
		pc += 1
		_pump()

func default_choice_index() -> int:
	if choice_default.is_empty():
		return -1
	for i in options.size():
		if options[i][1] == choice_default:
			return i
	return -1

func _choice_data(args: Array, vars: Dictionary) -> Dictionary:
	var result: Array = []
	for i in args[0].size():
		var option: Array = args[0][i]
		if option.size() == 3:
			var checked := NovelStageExpression.predicate(option[2],vars)
			if checked.state == "error":
				return {"options":[],"error":checked,"row":i}
			if checked.value:
				result.append([option[0],option[1]])
		elif option.size() == 2 or (vars.has(option[2]) and vars[option[2]] == option[3]):
			result.append([option[0],option[1]])
	return {"options":result}

func _expression_failed(result: Dictionary, line: int) -> void:
	mode = "failed"
	failed.emit("Line %d:%d: %s" % [line,result.column,result.message])

func _set_choice(args: Array, available: Array, issue: String = "") -> void:
	mode = "choice"
	options = available
	choice_default = args[1] if args.size() == 2 else ""
	choice_issue = issue

## A previously offered decision may become blocked while the host changes
## a flag. It stays at this checkpoint until valid choices return.
func refresh_choice() -> bool:
	if mode != "choice":
		return false
	var step: Dictionary = code.steps[pc]
	var evaluated := _choice_data(step.a,flags)
	var issue := _choice_problem(step,evaluated)
	if options == evaluated.options and choice_issue == issue:
		return false
	_set_choice(step.a,evaluated.options,issue)
	event.emit("choice_refresh",options)
	return true

func _choice_problem(step: Dictionary, evaluated: Dictionary) -> String:
	if evaluated.has("error"):
		return "Line %d:%d: %s" % [step.get("option_lines",[step.line])[evaluated.row],evaluated.error.column,evaluated.error.message]
	return "Line %d: no eligible choice." % step.line if evaluated.options.is_empty() else ""

func skip_to_boundary(use_defaults: bool = false) -> String:
	if skipping:
		return "busy"
	skipping = true
	var result := _traverse_skip(use_defaults)
	skipping = false
	return result

func _traverse_skip(use_defaults: bool) -> String:
	var seen := {}
	var traversed := 0
	while true:
		match mode:
			"line","wait":
				pass
			"choice":
				if not choice_issue.is_empty():
					return "choice_blocked"
				if not use_defaults:
					return "choice"
				if choice_default.is_empty():
					return "missing_default"
				if default_choice_index() < 0:
					return "unavailable_default"
			"ended": return "finished"
			"failed": return "failed"
			_: return "inactive"
		var key := [pc,JSON.stringify(flags)]
		if traversed >= SKIP_LIMIT or seen.has(key):
			mode = "failed"
			failed.emit("Skip exceeded the step limit or revisited the same story state.")
			return "failed"
		seen[key] = true
		traversed += 1
		match mode:
			"line": advance()
			"wait": tick(remaining)
			"choice": choose(default_choice_index())
	return "inactive"

func _pump() -> void:
	if mode == "cancelled":
		return
	mode = "running"
	for _i in 256:
		if mode == "cancelled":
			return
		if pc < 0 or pc >= code.steps.size():
			break
		var step: Dictionary = code.steps[pc]
		var a: Array = step.a
		match step.op:
			"goto":
				pc = code.labels[a[0]]
				continue
			"if":
				if flags.get(a[0]) == a[1]:
					pc = code.labels[a[2]]
					continue
			"set": flags[a[0]] = a[1]
			"assign_expr":
				var computed := NovelStageExpression.evaluate(a[1],flags)
				if computed.state == "error":
					_expression_failed(computed,step.line)
					return
				flags[a[0]] = computed.value
			"if_expr":
				var gate := NovelStageExpression.predicate(a[0],flags)
				if gate.state == "error":
					_expression_failed(gate,step.line)
					return
				if gate.value:
					pc = code.labels[a[1]]
					continue
			"wait":
				mode = "wait"
				remaining = float(a[0])
				event.emit("wait", [])
				return
			"say","say_rich":
				mode = "line"
				line_id = "%s:@%d" % [file_id, pc]
				var tagged: bool = step.op == "say_rich"
				var line := {"speaker":a[0],"text":a[1]}
				if tagged:
					line.rich = true
				history.append(line)
				if not skipping:
					event.emit("say", a + [true] if tagged else a)
				return
			"choice":
				var computed := _choice_data(a,flags)
				if computed.has("error"):
					_expression_failed(computed.error,step.get("option_lines",[step.line])[computed.row])
					return
				var available: Array = computed.options
				if available.is_empty():
					mode = "failed"
					failed.emit("Line %d: no eligible choice." % step.line)
					return
				_set_choice(a,available)
				if not skipping:
					event.emit("choice", options)
				return
			"end":
				mode = "ended"
				var result := {"route":a[0], "flags":flags.duplicate(true)}
				if skipping:
					result.skipped = true
				finished.emit(result)
				return
			_: event.emit(step.op, a)
		pc += 1
	mode = "failed"
	failed.emit("Story has no ending here, or exceeded the immediate instruction limit.")

func checkpoint() -> Dictionary:
	if mode not in ["line", "choice"]:
		return {}
	return {"pc":pc, "mode":mode, "flags":flags.duplicate(true), "history":history.slice(-80).duplicate(true), "read":read_lines.duplicate(true), "choice_blocked":mode == "choice" and not choice_issue.is_empty()}

func restore(data: Dictionary) -> bool:
	var cursor: Variant = data.get("pc")
	if not cursor is float and not cursor is int:
		return false
	if cursor != int(cursor) or cursor < 0 or cursor >= code.steps.size():
		return false
	var state: Variant = data.get("flags")
	var log: Variant = data.get("history")
	var seen: Variant = data.get("read")
	if not (state is Dictionary and log is Array and seen is Dictionary):
		return false
	var step: Dictionary = code.steps[int(cursor)]
	var mode_to_restore: Variant = data.get("mode")
	if not ((mode_to_restore == "line" and step.op in ["say","say_rich"]) or (mode_to_restore == "choice" and step.op == "choice")):
		return false
	for item: Variant in log:
		if not (item is Dictionary and item.get("speaker") is String and item.get("text") is String):
			return false
	var evaluated := _choice_data(step.a,state) if step.op == "choice" else {"options":[]}
	var issue := _choice_problem(step,evaluated) if step.op == "choice" else ""
	if not issue.is_empty() and data.get("choice_blocked",false) != true:
		return false
	flags = state.duplicate(true)
	history.assign(log.slice(-80))
	read_lines.merge(seen)
	pc = int(cursor)
	mode = data.mode
	if mode == "line":
		line_id = "%s:@%d" % [file_id, pc]
		event.emit("say", step.a + [true] if step.op == "say_rich" else step.a)
	else:
		if not history.is_empty():
			var previous: Dictionary = history.back()
			event.emit("say", [previous.speaker, previous.text, previous.get("rich",false)])
		_set_choice(step.a,evaluated.options,issue)
		event.emit("choice", options)
	return true