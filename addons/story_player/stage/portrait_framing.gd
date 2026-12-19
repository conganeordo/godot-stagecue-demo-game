class_name NovelPortraitFraming
extends RefCounted
## JSON-safe normalized framing shared by catalog, script, host and snapshots.
const MODES := ["full", "upper", "lower", "custom"]
const ANCHORS := ["auto", "bottom", "center", "top"]
const FIELDS := ["mode", "anchor", "zoom", "position", "offset", "crop", "keep_edge"]

static func valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if key not in FIELDS:
			return false
	if value.get("mode", "full") not in MODES or value.get("anchor", "auto") not in ANCHORS:
		return false
	if not _number(value.get("zoom",1.0),0.35,3.0) or not value.get("keep_edge",true) is bool:
		return false
	if value.has("position") and not _pair(value.position,0.0,1.0):
		return false
	if value.has("offset") and not _pair(value.offset,-1.0,1.0):
		return false
	if value.has("crop") and not valid_crop(value.crop):
		return false
	return true

static func valid_crop(value: Variant) -> bool:
	if not value is Array or value.size() != 4:
		return false
	return _number(value[0],0.0,0.95) and _number(value[1],0.0,0.95) and _number(value[2],0.05,1.0) and _number(value[3],0.05,1.0) and value[0]+value[2] <= 1.00001 and value[1]+value[3] <= 1.00001

static func _number(value: Variant, a: float, b: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= a and float(value) <= b

static func _pair(value: Variant, a: float, b: float) -> bool:
	return value is Array and value.size() == 2 and _number(value[0],a,b) and _number(value[1],a,b)

static func vector(value: Array) -> Vector2:
	return Vector2(value[0],value[1])

static func rect(value: Array) -> Rect2:
	return Rect2(value[0],value[1],value[2],value[3])

static func composition(stage: Vector2, slot: Dictionary, source: Vector2, art: Dictionary, override: Dictionary) -> Dictionary:
	var preferred: Variant = art.get("framing",{})
	var framing: Dictionary = preferred.duplicate(true) if valid(preferred) else {}
	framing.merge(override,true)
	var bounds: Variant = art.get("source_bounds",[])
	var image := rect(bounds) if valid_crop(bounds) else Rect2(0,0,1,1)
	var mode: String = framing.get("mode","full")
	# A bust has no legs; inset crop would reveal the same source cut edge.
	if mode == "lower" and not art.get("complete_body",false):
		mode = "full"
	var sub := Rect2(0,0,1,1)
	match mode:
		"upper": sub = Rect2(0,0,1,0.57)
		"lower": sub = Rect2(0,0.52,1,0.48)
		"custom":
			if framing.has("crop"):
				sub = rect(framing.crop)
	var area := Rect2(image.position + sub.position * image.size, sub.size * image.size)
	var anchor: String = framing.get("anchor","auto")
	var auto_lower := mode == "lower" and anchor == "auto"
	if anchor == "auto":
		anchor = "bottom"
	var align := 0.0 if anchor == "top" else (0.5 if anchor == "center" else 1.0)
	var top := float(slot.get("top",0.08 if stage.y < 480.0 else 0.10))
	var bottom := float(slot.get("bottom",1.0))
	var viewport_fit := Vector2(stage.x * float(slot.get("width",0.48)), maxf(1.0,stage.y * (bottom-top)))
	var active_size := (source * area.size).max(Vector2.ONE)
	var scale := minf(viewport_fit.x / active_size.x, viewport_fit.y / active_size.y)
	if auto_lower:
		# A full-height lower-body close-up keeps the shoes on a common floor
		# even when two sources have different torso width. Limit only extreme
		# aspect ratios; portraits remain uniformly scaled and individually clipped.
		var width_cap := minf(stage.x * 0.92,viewport_fit.x * 1.8)
		scale = minf(width_cap / active_size.x,stage.y / active_size.y)
	var visible_size := active_size * scale * float(framing.get("zoom",1.0))
	var default_point := Vector2(float(slot.x), lerpf(top,bottom,align))
	if auto_lower:
		default_point.y = 1.0
	elif anchor == "top" and mode == "lower":
		default_point.y = 0.0
	var point := (vector(framing.position) if framing.has("position") else default_point) * stage
	point += vector(framing.get("offset",[0.0,0.0])) * stage
	var y := point.y - visible_size.y * align
	if framing.get("keep_edge",true):
		if mode == "lower":
			# A crop at the waist should leave the top border, not float in the image.
			y = minf(y,0.0)
		elif sub.end.y < 0.999 or not art.get("complete_body",false):
			# A cut skirt/torso must continue through the bottom of the camera frame.
			y = maxf(y,stage.y-visible_size.y)
	return {"geometry":Rect2(Vector2(point.x-visible_size.x*0.5,y),visible_size),"crop":area,"align":align}
