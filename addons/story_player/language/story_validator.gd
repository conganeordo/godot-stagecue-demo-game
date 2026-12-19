class_name NovelStoryValidator
extends RefCounted
## Author-only diagnostics. No files, scene dependencies, or host calls.

const _BUDGET := 16000
const _POLICIES := ["disabled","stop_at_choice","finish_with_defaults"]
const _ASSET_REFS := {
	"bg":[["backgrounds",0]], "actor":[["portraits",0]],
	"show":[["portraits",1],["slots",2],["speakers",3]],
	"pose":[["portraits",1]], "move":[["slots",1]],
	"say":[["speakers",0]], "say_rich":[["speakers",0]],"cg":[["backgrounds",0]],"filter":[["filters",0]], "music":[["music",0]], "sfx":[["sfx",0]], "voice":[["voices",0]]
}

static func validate_text(source: String, options: Dictionary = {}) -> Dictionary:
	return _report(NovelStageScript.compile(source),options,false)

static func validate_steps(steps: Array, options: Dictionary = {}) -> Dictionary:
	return _report(NovelStoryCompiler.compile_steps(steps),options,true)

static func validate_stage_steps(steps: Array, options: Dictionary = {}) -> Dictionary:
	return _report(NovelStageScript.compile_steps(steps),options,true)

static func _report(program: Dictionary, options: Dictionary, data: bool) -> Dictionary:
	var findings: Array[Dictionary] = program.diagnostics.duplicate(true)
	var policy: Variant = options.get("skip_policy","stop_at_choice")
	if policy not in _POLICIES:
		findings.append({"severity":"error","code":"config.skip_policy","message":"Unknown skip policy.","hint":"Use disabled, stop_at_choice, or finish_with_defaults.","line":0,"column":0,"path":"options.skip_policy"})
	var assets: Variant = options.get("assets")
	if assets is Dictionary:
		_check_assets(program.steps,assets,findings,data)
	if (policy == "finish_with_defaults" or program.get("version",1) == 2) and program.errors.is_empty() and not program.steps.is_empty():
		var flow := _flow(program.steps,program.labels)
		if not flow.complete:
			findings.append(_finding(program.steps[0],data,"info","skip.analysis_limit","Analysis reached its work limit.","Split very large scripts or rely on the runtime fallback. No flow conclusions were made."))
		else:
			if program.get("version",1) == 2:
				_check_expressions(program.steps,flow.states,findings,data)
			if policy == "finish_with_defaults":
				_check_defaults(program.steps,flow.states,findings,data)
	var totals := {"error":0,"warning":0,"info":0}
	for item: Dictionary in findings:
		totals[item.severity] += 1
	return {"ok":totals.error == 0,"counts":totals,"diagnostics":findings}

static func _finding(ins: Dictionary, data: bool, severity: String, code: String, text: String, hint: String, suffix: String = "") -> Dictionary:
	var item := NovelStoryCompiler.issue(severity,code,ins.line,ins.column,text,hint,suffix)
	if data:
		NovelStoryCompiler.as_data_location(item)
	return item

static func _check_assets(steps: Array, assets: Dictionary, findings: Array[Dictionary], data: bool) -> void:
	for ins: Dictionary in steps:
		for field: Array in _ASSET_REFS.get(ins.op,[]):
			var kind: String = field[0]
			var index: int = field[1]
			var list: Variant = assets.get(kind)
			if not (list is Array or list is PackedStringArray or list is Dictionary):
				continue # No authoritative list: the host may provide dynamic assets.
			var id: String = ins.a[index]
			if id.is_empty() and kind == "speakers":
				continue
			if id == "none" and ins.op in ["bg","actor","music","voice","cg","filter"]:
				continue
			if kind == "slots" and id in ["left","center","right"]:
				continue
			if not list.has(id):
				findings.append(_finding(ins,data,"warning","asset.unknown_" + kind,"'%s' is not in the supplied %s catalog." % [id,kind],"Check the ID or include it in the catalog if the host supplies it at runtime.","[%d]" % (index + 1)))

static func _check_defaults(steps: Array, incoming: Dictionary, findings: Array[Dictionary], data: bool) -> void:
	for pc in steps.size():
		var ins: Dictionary = steps[pc]
		if ins.op != "choice" or not incoming.has(pc):
			continue
		var args: Array = ins.a
		if args.size() == 1:
			findings.append(_finding(ins,data,"warning","skip.default_missing","Skip-to-ending must pause here: no default option is declared.","Append the unique destination of a choice as the second argument, or intentionally let the player choose."))
			continue
		for i in args[0].size():
			var option: Array = args[0][i]
			if option[1] != args[1] or option.size() == 2:
				continue
			var state: Dictionary = incoming[pc]
			var location := _option_location(ins,i) if option.size() == 3 else ins
			var gate := _known_option(option,state)
			if gate.state == "unknown":
				findings.append(_finding(location,data,"info","skip.default_dynamic","Availability of default '%s' depends on runtime values." % args[1],"Provide an unconditional default if this segment must always be skippable.","[2]" if option.size() == 4 else ""))
			elif gate.state == "value" and not gate.value:
				findings.append(_finding(location,data,"warning","skip.default_unavailable","Default '%s' is unavailable after the statically known assignments." % args[1],"Change the condition/assignment or choose an unconditional default. The runtime will wait for a manual choice.","[2]" if option.size() == 4 else ""))
			break

static func _option_location(ins: Dictionary, i: int) -> Dictionary:
	var rows: Array = ins.get("option_lines",[])
	return ins if rows.is_empty() else {"line":rows[i],"column":int(ins.a[0][i][2].col)}

static func _check_expressions(steps: Array, states: Dictionary, findings: Array[Dictionary], data: bool) -> void:
	var assigned := {}
	for ins: Dictionary in steps:
		if ins.op in ["set","assign_expr"]:
			assigned[ins.a[0]] = true
	for pc in steps.size():
		if not states.has(pc):
			continue
		var ins: Dictionary = steps[pc]
		var known: Dictionary = states[pc]
		match ins.op:
			"assign_expr":
				_check_expression(ins,NovelStageExpression.evaluate(ins.a[1],known,true),assigned,findings,data)
			"if_expr":
				_check_expression(ins,NovelStageExpression.predicate(ins.a[0],known,true),assigned,findings,data)
			"choice":
				var choices: Array = ins.a[0]
				for i in choices.size():
					if choices[i].size() == 3:
						_check_expression(_option_location(ins,i),NovelStageExpression.predicate(choices[i][2],known,true),assigned,findings,data)

static func _check_expression(ins: Dictionary, result: Dictionary, assigned: Dictionary, findings: Array[Dictionary], data: bool) -> void:
	if result.state == "error":
		var position := {"line":ins.line,"column":result.column}
		findings.append(_finding(position,data,"error","expr.type",result.message,"Use matching scalar types and boolean conditions. Adjust the script's assignments."))
	elif result.state == "unknown" and result.has("name") and not assigned.has(result.name):
		var position := {"line":ins.line,"column":result.column}
		findings.append(_finding(position,data,"info","expr.variable_unseen","Variable '%s' is not assigned in this story." % result.name,"Check the spelling or assign it before use. Unassigned variables cause an error at playback, unless their operand is short-circuited."))

static func _known_option(option: Array, known: Dictionary) -> Dictionary:
	if option.size() == 2:
		return {"state":"value","value":true}
	if option.size() == 3:
		return NovelStageExpression.predicate(option[2],known,true)
	if not known.has(option[2]):
		return {"state":"unknown"}
	return {"state":"value","value":known[option[2]] == option[3]}

## Conservative must-analysis. Only values assigned unambiguously by the
## script survive a join. Absence of a value never means false.
static func _flow(steps: Array, labels: Dictionary) -> Dictionary:
	var states: Dictionary = {0:{}}
	var queue: Array[int] = [0]
	var enqueued := {0:true}
	var head := 0
	while head < queue.size():
		if head >= _BUDGET:
			return {"states":states,"complete":false}
		var pc := queue[head]
		head += 1
		enqueued.erase(pc)
		var step: Dictionary = steps[pc]
		var a: Array = step.a
		var next: Array[int] = []
		var known: Dictionary = states[pc]
		match step.op:
			"end": continue
			"goto": next.append(labels[a[0]])
			"if":
				if not known.has(a[0]) or known[a[0]] == a[1]:
					next.append(labels[a[2]])
				if not known.has(a[0]) or known[a[0]] != a[1]:
					next.append(pc + 1)
			"if_expr":
				var gate := NovelStageExpression.predicate(a[0],known,true)
				if gate.state != "value" or gate.value:
					next.append(labels[a[1]])
				if gate.state != "value" or not gate.value:
					next.append(pc + 1)
			"choice":
				for option: Array in a[0]:
					var gate := _known_option(option,known)
					if gate.state != "value" or gate.value:
						next.append(labels[option[1]])
			"host_event":
				known = {} # An approved native callback may change runtime facts.
				next.append(pc + 1)
			"set":
				known = known.duplicate()
				known[a[0]] = a[1]
				next.append(pc + 1)
			"assign_expr":
				var value := NovelStageExpression.evaluate(a[1],known,true)
				known = known.duplicate()
				if value.state == "value":
					known[a[0]] = value.value
				else:
					known.erase(a[0])
				next.append(pc + 1)
			_: next.append(pc + 1)
		for to in next:
			if to >= steps.size():
				continue
			if not states.has(to):
				states[to] = known.duplicate()
			else:
				var prior: Dictionary = states[to]
				var joined := prior.duplicate()
				for key: Variant in prior:
					if not known.has(key) or known[key] != prior[key]:
						joined.erase(key)
				if prior == joined:
					continue
				states[to] = joined
			if not enqueued.has(to):
				queue.append(to)
				enqueued[to] = true
	return {"states":states,"complete":true}
