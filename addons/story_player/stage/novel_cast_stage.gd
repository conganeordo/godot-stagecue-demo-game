class_name NovelCastStage
extends Control
## Shared visual stage, independent of which presenter is mounted.

const LEGACY := "__legacy"
const LIGHTS := ["auto", "normal", "dim", "off"]
const BASE_SLOTS := {
	"left":{"x":0.27,"width":0.48}, "center":{"x":0.50,"width":0.48}, "right":{"x":0.73,"width":0.48},
	"_legacy":{"x":0.41,"width":0.62}
}
const MATTE_SHADER := preload("res://addons/story_player/stage/novel_portrait_matte.gdshader")

var dim_level := 0.42
var off_level := 0.06
var transition_seconds := 0.22
var reduce_motion := false:
	set(value):
		reduce_motion = value
		for view: Dictionary in visuals.values():
			if is_instance_valid(view.adapter):
				view.adapter.set_portrait_reduce_motion(value)
var slots := BASE_SLOTS.duplicate(true)
var resolve: Callable
var _matte: ShaderMaterial
var actors := {}
var visuals := {}
var lighting_mode := "auto"
var focus_keys: Array = []
var speaking := ""

func _exit_tree() -> void:
	for view: Dictionary in visuals.values():
		if is_instance_valid(view.adapter):
			view.adapter.release_portrait()

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_matte = ShaderMaterial.new()
	_matte.shader = MATTE_SHADER
	resized.connect(_resize_actors)

func configure_slots(extra: Dictionary) -> bool:
	var next := BASE_SLOTS.duplicate(true)
	for key: Variant in extra:
		if not _key(key) or key == "_legacy" or not extra[key] is Dictionary:
			return false
		var entry: Dictionary = extra[key]
		if not _between(entry.get("x"), 0.0, 1.0) or not _between(entry.get("width", 0.48), 0.10, 1.25):
			return false
		if not _between(entry.get("top", 0.12), -0.5, 1.0) or not _between(entry.get("bottom", 1.0), 0.1, 1.5):
			return false
		if float(entry.get("top", 0.12)) >= float(entry.get("bottom", 1.0)):
			return false
		var z: Variant = entry.get("z", 0)
		if not _between(z, -100, 100) or z != int(z) or not entry.get("flip", false) is bool:
			return false
		next[key] = entry.duplicate(true)
	for actor: Dictionary in actors.values():
		if not next.has(actor.slot):
			return false
	slots = next
	_refresh(true, 1.0)
	return true

func snap() -> void:
	_refresh(true, 1.0)

func clear() -> void:
	for key: String in visuals.keys():
		_forget(key)
	actors.clear()
	lighting_mode = "auto"
	focus_keys.clear()
	speaking = ""

func show_actor(key: String, asset: String, slot: String, speaker_id: String, instant: bool, rate: float) -> bool:
	if not _key(key) or asset.is_empty() or not slots.has(slot):
		return false
	if (slot == "_legacy") != (key == LEGACY):
		return false
	var entry := _get_art(asset)
	if not _has_art(entry):
		return false
	var actor: Dictionary = actors.get(key, {"light":"auto"})
	if actor.get("asset") != asset:
		actor.erase("live_pose")
		actor.erase("loop_clip")
	actor.merge({"asset":asset, "slot":slot, "speaker":speaker_id, "visible":true}, true)
	actors[key] = actor
	_sync(key, instant, rate, entry)
	_refresh(instant, rate)
	return true

func change_actor(key: String, kind: String, value: Variant, instant: bool, rate: float) -> bool:
	if not actors.has(key) or (key == LEGACY and kind != "framing"):
		return false
	var actor: Dictionary = actors[key]
	var entry := {}
	match kind:
		"asset":
			if not value is String:
				return false
			entry = _get_art(value)
			if not _has_art(entry):
				return false
			if actor.asset != value:
				actor.erase("live_pose")
				actor.erase("loop_clip")
		"slot":
			if not value is String or not slots.has(value) or value == "_legacy":
				return false
		"framing":
			if not NovelPortraitFraming.valid(value):
				return false
			value = value.duplicate(true)
		"visible":
			if not value is bool:
				return false
		"light":
			if not value is String or value not in LIGHTS:
				return false
		_:
			return false
	actor[kind] = value
	_sync(key, instant, rate, entry)
	if kind == "visible":
		_refresh(instant, rate)
	return true

func live_pose(key: String, pose_name: String, instant: bool) -> bool:
	if not actors.has(key) or not visuals.has(key) or not is_instance_valid(visuals[key].adapter):
		return false
	actors[key].live_pose = pose_name
	visuals[key].adapter.set_portrait_pose(pose_name,instant)
	return true

func animate(key: String, clip: String, loop: bool, instant: bool) -> bool:
	if not actors.has(key) or not visuals.has(key) or not is_instance_valid(visuals[key].adapter):
		return false
	var adapter: NovelPortraitAdapter = visuals[key].adapter
	if not loop or clip == "none":
		actors[key].erase("loop_clip")
	else:
		actors[key].loop_clip = clip
	if clip == "none" or (instant and not loop):
		adapter.stop_portrait_clip()
	else:
		adapter.play_portrait_clip(clip,loop,instant)
	return true

func remove_actor(key: String, instant: bool, rate: float) -> bool:
	if not actors.erase(key):
		return false
	_sync(key, instant, rate)
	_refresh(instant, rate)
	return true

func set_focus(mode: String, keys: Array, instant: bool, rate: float) -> bool:
	if not _valid_focus(mode, keys):
		return false
	lighting_mode = mode
	focus_keys = keys.duplicate()
	if mode == "auto":
		for actor: Dictionary in actors.values():
			actor.light = "auto"
	_refresh(instant, rate)
	return true

func set_speaker(id: String, instant: bool, rate: float) -> void:
	speaking = id
	_refresh(instant, rate)

func export_state() -> Dictionary:
	return {"actors":actors.duplicate(true),"mode":lighting_mode,"focus":focus_keys.duplicate(),"speaker":speaking}

func valid_state(data: Variant) -> bool:
	if not data is Dictionary or not data.get("actors") is Dictionary or not data.get("speaker") is String:
		return false
	if not _valid_focus(data.get("mode"), data.get("focus")):
		return false
	for key: Variant in data.actors:
		var actor: Variant = data.actors[key]
		if not _key(key) or not actor is Dictionary or not actor.get("asset") is String or not actor.get("speaker") is String or not actor.get("visible") is bool:
			return false
		if not slots.has(actor.get("slot")) or (actor.slot == "_legacy") != (key == LEGACY):
			return false
		if actor.get("light") not in LIGHTS or actor.asset.is_empty():
			return false
		for key_name: String in ["live_pose","loop_clip"]:
			if actor.has(key_name) and not actor[key_name] is String:
				return false
		if actor.has("framing") and not NovelPortraitFraming.valid(actor.framing):
			return false
	return true

func restore_state(data: Dictionary) -> void:
	clear()
	lighting_mode = data.mode
	focus_keys = data.focus.duplicate()
	speaking = data.speaker
	for key: String in data.actors:
		var a: Dictionary = data.actors[key]
		actors[key] = {"asset":a.asset, "slot":a.slot, "speaker":a.speaker, "visible":a.visible, "light":a.light}
		for key_name: String in ["live_pose","loop_clip"]:
			if a.has(key_name):
				actors[key][key_name] = a[key_name]
		if a.has("framing"):
			actors[key].framing = a.framing.duplicate(true)
	_refresh(true, 1.0)

func visual_for(key: String) -> TextureRect:
	return visuals[key].sprite if visuals.has(key) else null

func adapter_for(key: String) -> NovelPortraitAdapter:
	return visuals[key].adapter if visuals.has(key) else null

func _has_art(art: Dictionary) -> bool:
	return art.get("texture") is Texture2D or art.get("adapter") is PackedScene

func _get_art(id: String) -> Dictionary:
	return resolve.call(id) if resolve.is_valid() else {}

func _valid_focus(mode: Variant, keys: Variant) -> bool:
	if mode not in ["auto","manual"] or not keys is Array or (mode == "auto" and not keys.is_empty()):
		return false
	for key: Variant in keys:
		if not _key(key) or key == LEGACY:
			return false
	return true

static func _key(value: Variant) -> bool:
	return value is String and value.is_valid_identifier()

static func _between(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= low and value <= high

func _refresh(instant: bool, rate: float) -> void:
	var keys := actors.keys()
	# Order siblings, rather than using CanvasItem z, so no actor can
	# draw above the dialogue UI even with a custom foreground slot.
	keys.sort_custom(func(a: String,b: String) -> bool:
		var az := int(slots[actors[a].slot].get("z",0))
		var bz := int(slots[actors[b].slot].get("z",0))
		return a < b if az == bz else az < bz
	)
	var i := 0
	for key: String in keys:
		_sync(key, instant, rate)
		if visuals.has(key):
			move_child(visuals[key].holder, i)
			i += 1
	if instant:
		for key: String in visuals.keys():
			if not actors.has(key):
				_forget(key)

func _resize_actors() -> void:
	_refresh(true, 1.0)

func _target_light(key: String, actor: Dictionary) -> float:
	match actor.light:
		"normal": return 1.0
		"dim": return dim_level
		"off": return off_level
	if key == LEGACY:
		return 1.0
	if lighting_mode == "manual":
		return 1.0 if focus_keys.has(key) else dim_level
	var found := false
	if not speaking.is_empty():
		for id: String in actors:
			var other: Dictionary = actors[id]
			if id != LEGACY and other.visible and other.speaker == speaking:
				found = true
				break
	return 1.0 if not found or actor.speaker == speaking else dim_level

func _new_visual() -> Dictionary:
	var holder := Control.new()
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	holder.clip_contents = true
	add_child(holder)
	var rect := TextureRect.new()
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	holder.add_child(rect)
	rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var blend := NovelVisualBlend.new()
	blend.front = rect
	holder.add_child(blend)
	return {"holder":holder, "sprite":rect, "blend":blend, "tween":null, "adapter":null, "asset":"", "last":[], "art":{}, "crop_data":[]}

func _layout_adapter(v: Dictionary) -> void:
	var node: NovelPortraitAdapter = v.adapter
	if not is_instance_valid(node) or v.crop_data.is_empty():
		return
	var holder: Control = v.holder
	var crop: Rect2 = v.crop_data[0]
	node.set_anchors_preset(PRESET_TOP_LEFT)
	var full := holder.size / crop.size
	node.size = full
	node.position = -crop.position * full

func _sync(key: String, instant: bool, rate: float, art: Dictionary = {}) -> void:
	var exists := actors.has(key)
	if not exists and not visuals.has(key):
		return
	var actor: Dictionary = actors.get(key, {})
	var is_new := not visuals.has(key)
	if is_new:
		if art.is_empty():
			art = _get_art(actor.asset)
		if not _has_art(art):
			return
		visuals[key] = _new_visual()
	var v: Dictionary = visuals[key]
	var holder: Control = v.holder
	var sprite: TextureRect = v.sprite
	var blend: NovelVisualBlend = v.blend
	if is_new:
		holder.resized.connect(_layout_adapter.bind(v))
	var duration := transition_seconds / maxf(0.25, rate)
	var geom := holder.get_rect()
	var level := holder.modulate.r
	var alpha := 0.0
	if exists:
		if v.asset != actor.asset:
			if art.is_empty():
				art = _get_art(actor.asset)
			v.art = art
			if art.get("texture") is Texture2D:
				_release_adapter(v)
				var material := _matte if art.get("matte",false) else null
				blend.present(art.texture,material,instant or not actor.visible,duration)
				v.asset = actor.asset
			elif art.get("adapter") is PackedScene:
				var node: Node = art.adapter.instantiate()
				if node is NovelPortraitAdapter:
					_release_adapter(v)
					blend.clear()
					v.adapter = node
					holder.add_child(node)
					node.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
					node.mouse_filter = Control.MOUSE_FILTER_IGNORE
					node.set_portrait_reduce_motion(reduce_motion)
					if actor.has("live_pose"):
						node.set_portrait_pose(actor.live_pose,instant)
					if actor.has("loop_clip"):
						node.play_portrait_clip(actor.loop_clip,true,instant)
					v.asset = actor.asset
				else:
					if node:
						node.queue_free()
					push_warning("Portrait adapter needs a NovelPortraitAdapter root: " + actor.asset)
		if instant:
			blend.snap()
		var spec: Dictionary = slots[actor.slot]
		blend.set_flip(spec.get("flip",false))
		var source := sprite.texture.get_size() if sprite.texture else Vector2(float(v.art.get("source_aspect",0.67)),1.0) * 1000.0
		var frame := NovelPortraitFraming.composition(size,spec,source,v.art,actor.get("framing",{}))
		geom = frame.geometry
		var crop_data := [frame.crop,frame.align]
		if v.crop_data != crop_data:
			v.crop_data = crop_data
			blend.configure_portrait(frame.crop,frame.align)
		_layout_adapter(v)
		# Legacy adapter scenes may draw accents outside their own root until a
		# genuine framing crop is requested. Static picture layers stay clipped.
		holder.clip_contents = not is_instance_valid(v.adapter) or frame.crop != Rect2(0,0,1,1)
		level = _target_light(key, actor)
		alpha = 1.0 if actor.visible else 0.0
	var target := Color(level, level, level, alpha)
	if not instant and v.last == [geom,target,exists]:
		return
	v.last = [geom,target,exists]
	if is_instance_valid(v.adapter):
		v.adapter.portrait_focus_changed(level)
	if v.tween and v.tween.is_valid():
		v.tween.kill()
	v.tween = null
	if instant or duration <= 0.0:
		if not exists:
			_forget(key)
			return
		holder.position = geom.position
		holder.size = geom.size
		holder.modulate = target
		return
	if is_new:
		holder.position = geom.position
		holder.size = geom.size
		holder.modulate = Color(level,level,level,0.0)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder,"position",geom.position,duration)
	tween.tween_property(holder,"size",geom.size,duration)
	tween.tween_property(holder,"modulate",target,duration)
	if not exists:
		tween.chain().tween_callback(_forget.bind(key))
	v.tween = tween

func _forget(key: String) -> void:
	if not visuals.has(key):
		return
	var v: Dictionary = visuals[key]
	if v.tween and v.tween.is_valid():
		v.tween.kill()
	v.blend.clear()
	_release_adapter(v)
	remove_child(v.holder)
	v.holder.queue_free()
	visuals.erase(key)

func _release_adapter(v: Dictionary) -> void:
	if is_instance_valid(v.adapter):
		v.adapter.release_portrait()
		v.holder.remove_child(v.adapter)
		v.adapter.queue_free()
	v.adapter = null
