class_name NovelStageText
extends RefCounted
## Restricted text markup; no arbitrary BBCode, textures, URLs, or scripts.

static func parse(source: String, reduce_motion: bool = false) -> Dictionary:
	var plain := ""
	var formatted := ""
	var stack: Array[String] = []
	var pauses: Array[Dictionary] = []
	var i := 0
	while i < source.length():
		var c := source[i]
		if c == "[":
			var end := source.find("]",i+1)
			if end > i and end-i < 32:
				var tag := source.substr(i+1,end-i-1)
				if tag.begins_with("pause=") and pauses.size() < 24:
					var seconds := tag.trim_prefix("pause=")
					if seconds.is_valid_float() and float(seconds) > 0.0 and float(seconds) <= 1.5:
						pauses.append({"at":plain.length(),"seconds":float(seconds)})
						i = end + 1
						continue
				if stack.size() < 8 and (tag == "shake" or (tag.begins_with("color=#") and _color(tag.substr(7)))):
					var kind := "shake" if tag == "shake" else "color"
					stack.append(kind)
					if kind != "shake" or not reduce_motion:
						formatted += "[shake rate=14 level=3]" if kind == "shake" else "[" + tag + "]"
					i = end + 1
					continue
				if not stack.is_empty() and tag == "/" + stack.back():
					if tag != "/shake" or not reduce_motion:
						formatted += "[" + tag + "]"
					stack.pop_back()
					i = end + 1
					continue
		plain += c
		formatted += "[lb]" if c == "[" else c
		i += 1
	while not stack.is_empty():
		var kind: String = stack.pop_back()
		if kind != "shake" or not reduce_motion:
			formatted += "[/" + kind + "]"
	return {"plain":plain,"bbcode":formatted,"pauses":pauses}

static func _color(value: String) -> bool:
	if value.length() != 6:
		return false
	for i in value.length():
		if not "0123456789abcdefABCDEF".contains(value[i]):
			return false
	return true
