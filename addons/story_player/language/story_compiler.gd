class_name NovelStoryCompiler
extends RefCounted

const OPS := ["bg", "actor", "music", "sfx", "say", "set", "goto", "if", "choice", "wait", "end", "show", "pose", "move", "frame", "exit", "visible", "light", "focus", "voice", "host_event", "camera", "shake", "flash", "cg", "filter", "pose_live", "animate", "say_rich"]
const ARITY := {"bg":1, "actor":1, "music":1, "sfx":1, "say":2, "set":2, "goto":1, "if":3, "choice":1, "wait":1, "end":1, "show":4, "pose":2, "move":2, "frame":2, "exit":1, "visible":2, "light":2, "focus":2, "voice":1,"host_event":2,"camera":4,"shake":2,"flash":3,"cg":1,"filter":1,"pose_live":2,"animate":3,"say_rich":2}

static func compile(source: String) -> Dictionary:
	var program: Array = []
	var labels := {}
	var declarations := {}
	var findings: Array[Dictionary] = []
	var version := false
	var lines := source.trim_prefix(String.chr(0xfeff)).split("\n")
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var loc := i + 1
		var offset := lines[i].find(line) + 1
		if not version:
			version = line == "@story 1"
			if not version:
				findings.append(issue("error","header.unsupported",loc,offset,"Expected @story 1.","Put @story 1 on the first non-comment line."))
				return _result(program,labels,findings)
			continue
		if line.begins_with(":"):
			var label := line.substr(1)
			if label.is_empty():
				findings.append(issue("error","label.empty",loc,offset,"Label is empty.","Give the label a name, e.g. :arrival."))
			elif labels.has(label):
				var first: int = declarations[label]
				var duplicate := issue("error","label.duplicate",loc,offset,"Duplicate label '%s'; first declared on line %d." % [label,first],"Rename this label or remove the duplicate.")
				duplicate.related_line = first
				findings.append(duplicate)
			else:
				labels[label] = program.size()
				declarations[label] = loc
			continue
		var op := line.get_slice(" ",0).get_slice("\t",0)
		if not OPS.has(op):
			findings.append(issue("error","op.unknown",loc,offset,"Unknown command '%s'." % op,"Check the command name; for dialogue use say [\"speaker\", \"Text\"]."))
			continue
		var parser := JSON.new()
		var raw := line.substr(op.length())
		var args_text := raw.strip_edges()
		var args_col := offset + op.length() + maxi(0,raw.find(args_text))
		if parser.parse(args_text) != OK:
			findings.append(issue("error","json.invalid",loc,offset,"%s: invalid JSON arguments (%s)." % [op,parser.get_error_message()],"Put one JSON array after the command, with double-quoted strings."))
			continue
		var problem := _argument_issue(op,parser.data,loc,args_col)
		if not problem.is_empty():
			findings.append(problem)
			continue
		program.append({"op":op,"a":parser.data,"line":loc,"column":offset})
	if not version:
		findings.append(issue("error","header.missing",1,1,"Missing @story 1 header.","Add @story 1 and at least one instruction."))
	elif program.is_empty() and findings.is_empty():
		findings.append(issue("error","script.empty",1,1,"No story instructions.","Add a dialogue or ending after the header."))
	for ins: Dictionary in program:
		var a: Array = ins.a
		var jump_refs: Array[Array] = []
		match ins.op:
			"goto": jump_refs.append([a[0],"[1]"])
			"if": jump_refs.append([a[2],"[3]"])
			"choice":
				for i in a[0].size():
					jump_refs.append([a[0][i][1],"[1][%d][1]" % i])
		for item: Array in jump_refs:
			var target: String = item[0]
			if labels.has(target) and int(labels[target]) < program.size():
				continue
			var empty_label := labels.has(target)
			var message := "Label '%s' has no following instruction." % target if empty_label else "Unknown destination '%s'." % target
			var hint := "Place at least one instruction after the target label." if empty_label else "Define :%s or use an existing label exactly as spelled." % target
			findings.append(issue("error","jump.empty_label" if empty_label else "jump.unknown",ins.line,ins.column,message,hint,item[1]))
	return _result(program,labels,findings)

## A data source is checked by the same compiler, while preserving original
## zero-based indexes even after malformed entries.
static func compile_steps(steps: Array) -> Dictionary:
	var findings: Array[Dictionary] = []
	var source := PackedStringArray(["@story 1"])
	for i in steps.size():
		var token: Variant = steps[i]
		var line := i + 2
		var problem := {}
		if not token is Array or token.is_empty() or not token[0] is String:
			problem = issue("error","data.step",line,1,"Expected [command, arg, ...].","Use an array whose first element is a command string.")
		else:
			var op: String = token[0]
			if op == "label":
				if token.size() == 2 and token[1] is String and token[1].is_valid_identifier():
					source.append(":" + token[1])
				else:
					problem = issue("error","data.label",line,1,"Invalid data label.","Use [\"label\", \"arrival\"] with an identifier.","[1]")
			elif op in OPS:
				var args: Array = token.slice(1)
				problem = _argument_issue(op,args,line,1)
				if problem.is_empty():
					source.append(op + " " + JSON.stringify(args))
			else:
				problem = issue("error","op.unknown",line,1,"Unknown command '%s'." % op,"Check the command name.","[0]")
		if not problem.is_empty():
			findings.append(problem)
			source.append("# invalid entry")
	var encoded := "\n".join(source)
	var program := compile(encoded)
	program.source = encoded
	for item: Dictionary in program.diagnostics:
		if item.code != "script.empty" or findings.is_empty():
			findings.append(item)
	findings.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.line < b.line)
	for item: Dictionary in findings:
		as_data_location(item)
	program.diagnostics = findings
	program.errors = _errors(findings)
	return program

## Encode trusted host data into the same checked, hashable source used by scripts.
static func encode_steps(steps: Array) -> String:
	var source := PackedStringArray(["@story 1"])
	for token: Variant in steps:
		if not token is Array or token.is_empty() or not token[0] is String:
			return ""
		var op: String = token[0]
		if op == "label":
			if token.size() != 2 or not token[1] is String or not token[1].is_valid_identifier():
				return ""
			source.append(":" + token[1])
		elif op in OPS:
			var args: Array = token.slice(1)
			if not _argument_issue(op,args,0,0).is_empty():
				return ""
			source.append(op + " " + JSON.stringify(args))
		else:
			return ""
	return "\n".join(source)

static func issue(level: String, code: String, line: int, column: int, message: String, hint: String, suffix: String = "") -> Dictionary:
	return {"severity":level,"code":code,"line":line,"column":column,"message":message,"hint":hint,"field":suffix}

static func as_data_location(item: Dictionary) -> void:
	item.path = "steps[%d]%s" % [item.line - 2,item.field] if item.line >= 2 else "steps"
	item.line = 0
	item.column = 0
	if item.has("related_line"):
		item.related_path = "steps[%d]" % (int(item.related_line) - 2)
		item.erase("related_line")
		item.message = item.message.get_slice("; first declared on line",0) + "; first declared at %s." % item.related_path

static func _result(steps: Array, labels: Dictionary, findings: Array[Dictionary]) -> Dictionary:
	return {"steps":steps,"labels":labels,"errors":_errors(findings),"diagnostics":findings}

static func _errors(findings: Array[Dictionary]) -> Array[String]:
	var errors: Array[String] = []
	for item: Dictionary in findings:
		if item.severity == "error":
			var at := str(item.get("path",item.line))
			errors.append("%s: %s" % [at,item.message])
	return errors

static func _argument_issue(op: String, args: Variant, line: int, column: int) -> Dictionary:
	if not args is Array:
		return issue("error","args.array",line,column,"%s requires a JSON parameter array." % op,"Wrap the command arguments in square brackets.")
	if not _arity(op,args.size()):
		var wanted := "1 or 2" if op == "choice" else str(ARITY[op])
		return issue("error","args.count",line,column,"%s expects %s arguments; got %d." % [op,wanted,args.size()],"Check the command's positional arguments.")
	if op == "choice":
		if not args[0] is Array or args[0].is_empty():
			return issue("error","choice.options",line,column,"A choice needs at least one option.","Use choice [[[\"Text\",\"label\"]]].","[1]")
		if args.size() == 2 and (not args[1] is String or args[1].is_empty()):
			return issue("error","choice.default_type",line,column,"The default must be a nonempty destination string.","Use the label matching one of the choices, or omit the default.","[2]")
		var count := 0
		for i in args[0].size():
			var option: Variant = args[0][i]
			var place := "[1][%d]" % i
			if not option is Array or option.size() not in [2,4] or not option[0] is String or not option[1] is String:
				return issue("error","choice.option",line,column,"Invalid option at index %d." % i,"Use [text, label] or [text, label, variable, value].",place)
			if option.size() == 4 and (not option[2] is String or option[2].is_empty() or not _scalar(option[3])):
				return issue("error","choice.condition",line,column,"Invalid condition at option index %d." % i,"Use a nonempty variable name and a string, number, or boolean value.",place + "[2]")
			if args.size() == 2 and args[1] == option[1]:
				count += 1
		if args.size() == 2 and count == 0:
			return issue("error","choice.default_unknown",line,column,"Default '%s' is not an option destination." % args[1],"Use a destination already present in this choice, or omit the default.","[2]")
		if count > 1:
			return issue("error","choice.default_ambiguous",line,column,"Multiple options share the default destination '%s'." % args[1],"Use a destination unique to one option (route labels may then jump to the same scene).","[2]")
		return {}
	if _valid(op,args):
		return {}
	var hint := str({"say":"Use [speaker, text] with two strings.","wait":"Use a number of seconds between 0 and 60.","if":"Use [variable, value, label], with a string, numeric or boolean comparison value.","set":"Use [variable, value], with a string, numeric or boolean value.","show":"Use [instance, asset_id, slot, speaker_id].","move":"Use [instance, slot].","frame":"Use [instance, {mode, zoom, offset, position, anchor, crop, keep_edge}] with valid normalized values.","focus":"Use [\"auto\", []] or [\"manual\", [instance, …]]."}.get(op,"Check the command argument types and accepted values."))
	return issue("error","args.value",line,column,"Invalid %s arguments." % op,hint)

static func _arity(op: String, count: int) -> bool:
	return count == ARITY[op] or (op == "choice" and count == 2)

static func _cast_key(value: Variant) -> bool:
	return value is String and value.is_valid_identifier() and value != "__legacy"

static func _valid(op: String, a: Array) -> bool:
	match op:
		"host_event": return a[0] is String and a[0].is_valid_identifier() and a[1] is Dictionary and safe_story_value(a[1])
		"camera": return _bounded(a[0],0.8,2.5) and _bounded(a[1],-0.50,0.50) and _bounded(a[2],-0.50,0.50) and _bounded(a[3],0.0,3.0)
		"shake": return _bounded(a[0],0.0,24.0) and _bounded(a[1],0.10,0.90)
		"flash": return a[0] in ["white","black"] and _bounded(a[1],0.20,2.0) and _bounded(a[2],0.0,1.0)
		"pose_live": return _cast_key(a[0]) and a[1] is String
		"animate": return _cast_key(a[0]) and a[1] is String and a[2] is bool
		"show": return _cast_key(a[0]) and a[1] is String and not a[1].is_empty() and _cast_key(a[2]) and a[3] is String
		"pose": return _cast_key(a[0]) and a[1] is String and not a[1].is_empty()
		"move": return _cast_key(a[0]) and _cast_key(a[1])
		"frame": return (a[0] == NovelCastStage.LEGACY or _cast_key(a[0])) and NovelPortraitFraming.valid(a[1])
		"exit": return _cast_key(a[0])
		"visible": return _cast_key(a[0]) and a[1] is bool
		"light": return _cast_key(a[0]) and a[1] in ["auto", "normal", "dim", "off"]
		"focus":
			if a[0] not in ["auto","manual"] or not a[1] is Array or (a[0] == "auto" and not a[1].is_empty()):
				return false
			for key: Variant in a[1]:
				if not _cast_key(key):
					return false
			return true
		"wait": return (a[0] is float or a[0] is int) and a[0] >= 0 and a[0] <= 60
		"set": return a[0] is String and _scalar(a[1])
		"if": return a[0] is String and _scalar(a[1]) and a[2] is String
		_:
			for item: Variant in a:
				if not item is String:
					return false
			return true

static func _bounded(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= low and value <= high

static func _scalar(value: Variant) -> bool:
	return value is String or value is bool or value is int or value is float

static func safe_story_value(value: Variant, depth: int = 0) -> bool:
	if depth > 7:
		return false
	match typeof(value):
		TYPE_BOOL: return true
		TYPE_INT,TYPE_FLOAT: return is_finite(float(value)) and absf(float(value)) <= NovelStageExpression.MAX_NUMBER
		TYPE_STRING: return String(value).length() <= 4096
		TYPE_ARRAY:
			if value.size() > 64:
				return false
			for item: Variant in value:
				if not safe_story_value(item,depth+1):
					return false
			return true
		TYPE_DICTIONARY:
			if value.size() > 64:
				return false
			for key: Variant in value:
				if not key is String or key.length() > 128 or not safe_story_value(value[key],depth+1):
					return false
			return true
	return false
