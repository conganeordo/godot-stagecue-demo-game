class_name NovelStageScript
extends RefCounted
## stageScript 2's author-facing surface, lowered to the same player program.

const PLAIN_ARITY := {"bg":1,"actor":1,"music":1,"sfx":1,"voice":1,"goto":1,"end":1,"wait":1,"show":4,"pose":2,"move":2,"frame":2,"exit":1,"light":2,"visible":2,"camera":4,"shake":2,"flash":3,"cg":1,"filter":1,"pose_live":2,"animate":3}
var _steps: Array = []
var _labels := {}
var _where := {}
var _findings: Array[Dictionary] = []
var _options: Array = []
var _option_lines: Array = []
var _default := ""
var _default_line := 0
var _first_option: Dictionary

static func compile(source: String) -> Dictionary:
	for raw: String in source.trim_prefix(String.chr(0xfeff)).split("\n"):
		var row := raw.strip_edges()
		if row.is_empty() or row.begins_with("#"):
			continue
		if row.begins_with("@stage"):
			var parser := NovelStageScript.new()
			return parser._parse(source)
		break
	return NovelStoryCompiler.compile(source)

func _parse(source: String) -> Dictionary:
	var header := false
	var lines := source.trim_prefix(String.chr(0xfeff)).split("\n")
	for i in lines.size():
		var raw: String = lines[i]
		var text := raw.strip_edges()
		if text.is_empty() or text.begins_with("#"):
			continue
		var line := i + 1
		var col := raw.find(text) + 1
		if not header:
			if text != "@stage 2":
				_issue("header.unsupported",line,col,"Expected @stage 2.","Use @stage 2 for stageScript, or @story 1 for the legacy form.")
				return _result()
			header = true
			continue
		if text.begins_with("? ") or text.begins_with("* "):
			_option(text,line,col)
			continue
		_flush()
		if text.begins_with("::"):
			_label(text.substr(2).strip_edges(),line,col)
			continue
		var op := _word(text)
		var tail := text.substr(op.length())
		var rest := tail.strip_edges()
		var start := col + op.length() + maxi(tail.find(rest),0)
		if op in NovelStoryCompiler.OPS and rest.begins_with("["):
			_json_command(op,rest,line,start)
		elif op == "set":
			_assignment(rest,line,start)
		elif op == "if":
			_branch(rest,line,start)
		elif PLAIN_ARITY.has(op):
			_plain(op,rest,line,start)
		else:
			_dialogue(text,line,col)
	_flush()
	if _steps.is_empty() and _findings.is_empty():
		_issue("script.empty",1,1,"No story instructions.","Start with a line of dialogue, e.g. 澪: 末班车到了。")
	for value: Dictionary in _steps:
		var args: Array = value.a
		var destinations: Array = []
		match value.op:
			"goto": destinations.append([args[0],value.line])
			"if","if_expr": destinations.append([args[2] if value.op == "if" else args[1],value.line])
			"choice":
				var rows: Array = value.get("option_lines",[])
				for i in args[0].size():
					destinations.append([args[0][i][1],rows[i] if not rows.is_empty() else value.line])
		for d: Array in destinations:
			if not _labels.has(d[0]):
				_issue("jump.unknown",d[1],value.column,"Unknown destination '%s'." % d[0],"Define ::%s or fix the destination." % d[0])
			elif int(_labels[d[0]]) >= _steps.size():
				_issue("jump.empty_label",d[1],value.column,"Label '%s' has no following instruction." % d[0],"Add a dialogue or end instruction under the label.")
	return _result()

func _label(label: String, line: int, col: int) -> void:
	if not NovelStageExpression.identifier(label):
		_issue("label.name",line,col,"Invalid label name '%s'." % label,"Use letters (including Chinese), digits and underscores without spaces, e.g. ::站台.")
	elif _labels.has(label):
		var first: int = _where[label]
		_issue("label.duplicate",line,col,"Duplicate label '%s'; first declared on line %d." % [label,first],"Rename this label or remove the duplicate.")
		_findings.back().related_line = first
	else:
		_labels[label] = _steps.size()
		_where[label] = line

func _dialogue(text: String, line: int, col: int) -> void:
	var ascii := text.find(":")
	var full := text.find("：")
	var split := full if ascii < 0 else ascii if full < 0 else mini(ascii,full)
	var speaker := text.substr(0,split).strip_edges() if split >= 0 else ""
	var message := text.substr(split+1).strip_edges() if split >= 0 else ""
	if split < 0 or speaker.is_empty() or message.is_empty():
		_issue("line.unrecognized",line,col,"Expected a dialogue line or a stageScript command.","Try 澪: 末班车到了。 or goto 车厢.")
		return
	_add("say",[speaker,message],line,col)

func _plain(op: String, rest: String, line: int, col: int) -> void:
	var args := Array(rest.replace("\t"," ").split(" ",false))
	if args.size() != PLAIN_ARITY[op]:
		_issue("args.count",line,col,"%s expects %d argument(s)." % [op,PLAIN_ARITY[op]],"Check the command shape; use the JSON argument form for text containing spaces.")
		return
	if op == "frame":
		args[1] = {} if args[1] == "reset" else {"mode":args[1]}
	var numeric_indices: Array = {"wait":[0],"camera":[0,1,2,3],"shake":[0,1],"flash":[1,2]}.get(op,[])
	for i: int in numeric_indices:
		if not args[i].is_valid_float():
			_issue("args.value",line,col,"Expected a number in %s." % op,"Use a number within the command's supported range.")
			return
		args[i] = float(args[i])
	var boolean_index := 1 if op == "visible" else (2 if op == "animate" else -1)
	if boolean_index >= 0 and args[boolean_index] in ["true","false"]:
		args[boolean_index] = args[boolean_index] == "true"
	_validate(op,args,line,col)

func _json_command(op: String, value: String, line: int, col: int) -> void:
	var json := JSON.new()
	if json.parse(value) != OK:
		_issue("json.invalid",line,col,"Invalid JSON arguments for %s." % op,"Use a JSON parameter array with double-quoted strings.")
		return
	_validate(op,json.data,line,col)

func _validate(op: String, args: Variant, line: int, col: int) -> void:
	var error := NovelStoryCompiler._argument_issue(op,args,line,col)
	if not error.is_empty():
		_findings.append(error)
	else:
		_add(op,args,line,col)

func _assignment(rest: String, line: int, col: int) -> void:
	var split := rest.find("=")
	var name := rest.substr(0,split).strip_edges() if split >= 0 else ""
	if not NovelStageExpression.identifier(name):
		_issue("set.syntax",line,col,"Expected set variable = expression.","For example: set 次数 = 次数 + 1")
		return
	var right := rest.substr(split+1)
	var tree := _expression(right,line,col+split+1)
	if not tree.is_empty():
		_add("assign_expr",[name,tree],line,col)

func _branch(rest: String, line: int, col: int) -> void:
	var arrow := _arrow(rest)
	var label := rest.substr(arrow+2).strip_edges() if arrow >= 0 else ""
	if not NovelStageExpression.identifier(label):
		_issue("if.syntax",line,col,"Expected if condition -> label.","For example: if 持票 and 次数 >= 2 -> 车厢")
		return
	var tree := _expression(rest.substr(0,arrow),line,col)
	if not tree.is_empty():
		_add("if_expr",[tree,label],line,col)

func _option(text: String, line: int, col: int) -> void:
	var payload := text.substr(2)
	var arrow := _arrow(payload)
	if arrow < 0:
		_issue("choice.arrow",line,col,"Expected ? Text -> label.","Use * instead of ? for the one default row.")
		return
	var title := payload.substr(0,arrow).strip_edges()
	var target := payload.substr(arrow+2).strip_edges()
	var label := _word(target)
	if not NovelStageExpression.identifier(label) or title.is_empty():
		_issue("choice.option",line,col,"Option needs text and a destination label.","For example: ? 打开车门 -> 车厢")
		return
	if title.begins_with('"'):
		var json := JSON.new()
		if json.parse(title) != OK or not json.data is String:
			_issue("choice.text",line,col+2,"Invalid quoted option text.","Close the quotes or write plain dialogue text.")
			return
		title = json.data
	var row: Array = [title,label]
	var condition_tail := target.substr(label.length()).strip_edges()
	if not condition_tail.is_empty():
		if _word(condition_tail) != "if":
			_issue("choice.condition",line,col,"Expected 'if condition' after the destination.","For example: ? 进站 -> 车厢 if 持票 and 次数 > 0")
			return
		var offset := payload.find(condition_tail,arrow+2)
		var tree := _expression(condition_tail.substr(2),line,col+2+offset+2)
		if tree.is_empty():
			return
		row.append(tree)
	if _options.is_empty():
		_first_option = {"line":line,"column":col}
	if text.begins_with("*"):
		if not _default.is_empty():
			_issue("choice.default_ambiguous",line,col,"Only one default row is allowed in a choice.","Change * to ? on the alternatives.")
			return
		_default = label
		_default_line = line
	_options.append(row)
	_option_lines.append(line)

func _flush() -> void:
	if _options.is_empty():
		return
	if not _default.is_empty():
		var count := 0
		for row: Array in _options:
			if row[1] == _default:
				count += 1
		if count > 1:
			_issue("choice.default_ambiguous",_default_line,1,"Default destination '%s' is shared by multiple options." % _default,"Give the default its own destination label.")
	_add("choice",[_options] if _default.is_empty() else [_options,_default],_first_option.line,_first_option.column)
	_steps.back().option_lines = _option_lines
	_options = []
	_option_lines = []
	_default = ""
	_default_line = 0

func _expression(text: String, line: int, col: int) -> Dictionary:
	var result := NovelStageExpression.parse(text,col)
	if not result.error.is_empty():
		_issue("expr.syntax",line,result.error.column,result.error.message,"Use literals, variables, and/or/not, +/-, comparisons, and parentheses.")
		return {}
	return result.tree

func _add(op: String, args: Array, line: int, column: int) -> void:
	_steps.append({"op":op,"a":args,"line":line,"column":column})

func _issue(code: String, line: int, col: int, message: String, hint: String) -> void:
	_findings.append(NovelStoryCompiler.issue("error",code,line,col,message,hint))

func _result() -> Dictionary:
	var errors: Array[String] = []
	for item: Dictionary in _findings:
		errors.append("%d:%d: %s" % [item.line,item.column,item.message])
	return {"steps":_steps,"labels":_labels,"errors":errors,"diagnostics":_findings,"version":2}

static func _word(text: String) -> String:
	return text.get_slice(" ",0).get_slice("\t",0)

static func _arrow(text: String) -> int:
	var quoted := false
	var escaped := false
	for i in text.length():
		var c := text[i]
		if quoted and escaped:
			escaped = false
			continue
		if quoted and c == "\\":
			escaped = true
			continue
		if c == '"':
			quoted = not quoted
		elif not quoted and c == "-" and i+1 < text.length() and text[i+1] == ">":
			return i
	return -1


## Data mirrors the text surface while keeping cells safely quoted.
static func compile_steps(rows: Array) -> Dictionary:
	var lines := PackedStringArray(["@stage 2"])
	var rejected: Array[Dictionary] = []
	for i in rows.size():
		var row: Variant = rows[i]
		var built := _format_step(row)
		if built.is_empty():
			rejected.append(NovelStoryCompiler.issue("error","data.stage_step",i+2,1,"Invalid stageScript data row.","Use [command, arg, ...]; expression cells must be single-line strings."))
			built = "# invalid data row"
		lines.append(built)
	var source := "\n".join(lines)
	var program := compile(source)
	var findings: Array[Dictionary] = []
	for item: Dictionary in program.diagnostics:
		if item.code != "script.empty" or rejected.is_empty():
			findings.append(item)
	findings.append_array(rejected)
	findings.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.line < b.line)
	var errors: Array[String] = []
	for item: Dictionary in findings:
		NovelStoryCompiler.as_data_location(item)
		errors.append("%s: %s" % [item.path,item.message])
	program.diagnostics = findings
	program.errors = errors
	program.source = source
	return program

static func _format_step(row: Variant) -> String:
	if not row is Array or row.is_empty() or not row[0] is String:
		return ""
	var op: String = row[0]
	match op:
		"label":
			return "::" + row[1] if row.size() == 2 and row[1] is String and NovelStageExpression.identifier(row[1]) else ""
		"set_expr":
			if row.size() == 3 and row[1] is String and NovelStageExpression.identifier(row[1]) and _cell(row[2]):
				return "set %s = %s" % [row[1],row[2]]
		"if_expr":
			if row.size() == 3 and _cell(row[1]) and row[2] is String and NovelStageExpression.identifier(row[2]):
				return "if %s -> %s" % [row[1],row[2]]
		"option":
			if row.size() < 3 or row.size() > 5 or not row[1] is String or not row[2] is String or not NovelStageExpression.identifier(row[2]):
				return ""
			if row.size() >= 4 and not _cell(row[3]):
				return ""
			if row.size() == 5 and not row[4] is bool:
				return ""
			var marker := "*" if row.size() == 5 and row[4] else "?"
			var condition: String = " if " + row[3] if row.size() >= 4 and not row[3].strip_edges().is_empty() else ""
			return "%s %s -> %s%s" % [marker,JSON.stringify(row[1]),row[2],condition]
		_:
			if op in NovelStoryCompiler.OPS and NovelStoryCompiler._argument_issue(op,row.slice(1),0,0).is_empty():
				return op + " " + JSON.stringify(row.slice(1))
	return ""

static func _cell(value: Variant) -> bool:
	return value is String and not value.contains("\n") and not value.contains("\r")
