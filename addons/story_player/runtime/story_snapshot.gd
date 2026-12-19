class_name NovelStorySnapshot
extends RefCounted
## Versioned semantic compatibility; close on logic changes unless the
## trusted host explicitly maps data to a named checkpoint.

static func fingerprint(program: Dictionary) -> String:
	var canonical: Array = []
	for step: Dictionary in program.steps:
		var args: Array = step.a.duplicate(true)
		match step.op:
			"assign_expr": args[1] = _expr(args[1])
			"if_expr": args[0] = _expr(args[0])
			"choice":
				for option: Array in args[0]:
					if option.size() == 3:
						option[2] = _expr(option[2])
		canonical.append([step.op,args])
	return JSON.stringify({"steps":canonical,"labels":program.labels}).sha256_text()

static func _expr(tree: Dictionary) -> Array:
	match tree.kind:
		"name","literal": return [tree.kind,tree.value]
		"unary": return [tree.kind,tree.op,_expr(tree.right)]
		"binary": return [tree.kind,tree.op,_expr(tree.left),_expr(tree.right)]
	return []

static func file_key(info: Dictionary,digest: String) -> String:
	return "%s@%s@%s" % [str(info.get("id","")),str(info.get("revision","1")),digest]

static func checkpoint_name(program: Dictionary, pc: int) -> String:
	var labels: Array = program.labels.keys()
	labels.sort()
	for name: String in labels:
		if program.labels[name] == pc:
			return name
	return ""

static func expected(snapshot: Dictionary, source: String, digest: String, info: Dictionary) -> bool:
	if snapshot.get("version") == 1:
		return snapshot.get("source") == source.sha256_text()
	return snapshot.get("version") == 2 and snapshot.get("semantic") == digest and snapshot.get("story_id") == str(info.get("id","")) and snapshot.get("revision") == str(info.get("revision","1"))

static func migrated(mapping: Variant,program: Dictionary) -> Dictionary:
	if not mapping is Dictionary or not mapping.get("checkpoint") is String or not mapping.get("flags") is Dictionary:
		return {}
	if not program.labels.has(mapping.checkpoint) or not mapping.get("stage",{}) is Dictionary:
		return {}
	var index: int = program.labels[mapping.checkpoint]
	if index < 0 or index >= program.steps.size():
		return {}
	var step: Dictionary = program.steps[index]
	if step.op not in ["say","say_rich","choice"]:
		return {}
	for key: Variant in mapping.flags:
		if not key is String or not NovelStoryCompiler._scalar(mapping.flags[key]) or not NovelStoryCompiler.safe_story_value(mapping.flags[key]):
			return {}
	var history: Array = []
	if step.op != "choice":
		history.append({"speaker":step.a[0],"text":step.a[1],"rich":step.op == "say_rich"})
	return {"story":{"pc":index,"mode":"choice" if step.op == "choice" else "line","flags":mapping.flags.duplicate(true),"history":history,"read":{}},"stage":mapping.get("stage",{}).duplicate(true)}

static func upgrade_read_marks(marks: Dictionary,old_prefix: String,new_prefix: String,program: Dictionary) -> void:
	for i in program.steps.size():
		var step: Dictionary = program.steps[i]
		if step.op in ["say","say_rich"] and marks.get("%s:%d" % [old_prefix,step.line],false) == true:
			marks["%s:@%d" % [new_prefix,i]] = true
