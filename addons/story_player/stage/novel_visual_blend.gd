class_name NovelVisualBlend
extends Node
## Interruptible source-over image blend. A fixed front rect keeps existing
## consumers and layout hooks valid. Retired textures are bounded and released.
const MAX_IMAGES := 4
const EPS := 0.001

var front: TextureRect
var _older: Array[Dictionary] = []
var _front_weight := 0.0
var _motion: Tween

var _portrait_clip := false
var _portrait_crop := Rect2(0,0,1,1)
var _portrait_align := 1.0

func configure_portrait(crop: Rect2, align: float) -> void:
	var holder: Control = front.get_parent()
	if not _portrait_clip:
		_portrait_clip = true
		holder.resized.connect(_layout_portrait)
	_portrait_crop = crop
	_portrait_align = align
	_layout_portrait()

func _layout_portrait() -> void:
	if not _portrait_clip:
		return
	_place_portrait(front)
	for layer: Dictionary in _older:
		_place_portrait(layer.rect)

func _place_portrait(target: TextureRect) -> void:
	if target.texture == null:
		return
	var full := target.texture.get_size().max(Vector2.ONE)
	var window: Vector2 = target.get_parent().size
	var source := full * _portrait_crop.size
	var scale := minf(window.x/source.x,window.y/source.y)
	if scale <= 0.0:
		return
	var visible := source * scale
	target.set_anchors_preset(Control.PRESET_TOP_LEFT)
	target.stretch_mode = TextureRect.STRETCH_SCALE
	var origin := _portrait_crop.position
	if target.flip_h:
		origin.x = 1.0 - _portrait_crop.end.x
	target.position = Vector2((window.x-visible.x)*0.5,(window.y-visible.y)*_portrait_align) - origin * full * scale
	target.size = full * scale

func present(texture: Texture2D, art_material: Material, instant: bool, seconds: float) -> void:
	if texture == null:
		clear()
		return
	if instant or seconds <= 0.0 or front.texture == null:
		_cancel()
		_drop_older()
		front.texture = texture
		front.material = art_material
		_front_weight = 1.0
		front.modulate.a = 1.0
		_layout_portrait()
		return
	if front.texture == texture and front.material == art_material:
		return  # Same texture must not restart a half-finished fade.
	_cancel()
	_preserve_front()
	front.texture = texture
	front.material = art_material
	_front_weight = 0.0
	front.modulate.a = 0.0
	_layout_portrait()
	var from := PackedFloat32Array()
	for layer: Dictionary in _older:
		from.append(layer.weight)
	_render()
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_method(_mix.bind(from),0.0,1.0,seconds)
	_motion.tween_callback(_settle)

func set_flip(flipped: bool) -> void:
	front.flip_h = flipped
	for layer: Dictionary in _older:
		layer.rect.flip_h = flipped
	_layout_portrait()

func snap() -> void:
	_cancel()
	_settle()

func clear() -> void:
	_cancel()
	_drop_older()
	front.texture = null
	front.material = null
	front.modulate.a = 1.0
	_front_weight = 0.0

func _preserve_front() -> void:
	var all := _front_weight
	for layer: Dictionary in _older:
		all += layer.weight
	if _front_weight >= EPS:
		if _older.size() >= MAX_IMAGES - 1:
			var smallest := 0
			for i in range(1,_older.size()):
				if _older[i].weight < _older[smallest].weight:
					smallest = i
			_drop(smallest)
		var previous := TextureRect.new()
		var holder := front.get_parent()
		previous.mouse_filter = Control.MOUSE_FILTER_IGNORE
		previous.expand_mode = front.expand_mode
		previous.stretch_mode = front.stretch_mode
		previous.texture = front.texture
		previous.material = front.material
		previous.flip_h = front.flip_h
		holder.add_child(previous)
		holder.move_child(previous,front.get_index())
		previous.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_older.append({"rect":previous,"weight":_front_weight})
		if _portrait_clip:
			_place_portrait(previous)
	var kept := 0.0
	for layer: Dictionary in _older:
		kept += layer.weight
	if kept > 0.0 and kept < all:
		for layer: Dictionary in _older:
			layer.weight *= all / kept

func _render() -> void:
	front.modulate.a = _front_weight
	var unoccluded := 1.0 - _front_weight
	for i in range(_older.size() - 1,-1,-1):
		var layer := _older[i]
		layer.rect.modulate.a = clampf(layer.weight / unoccluded,0.0,1.0) if unoccluded > EPS else 0.0
		unoccluded -= layer.weight

func _mix(progress: float, from: PackedFloat32Array) -> void:
	_front_weight = progress
	for i in _older.size():
		_older[i].weight = (1.0 - progress) * from[i]
	_render()

func _settle() -> void:
	_drop_older()
	_front_weight = 1.0 if front.texture != null else 0.0
	front.modulate.a = 1.0
	_motion = null

func _cancel() -> void:
	if _motion and _motion.is_valid():
		_motion.kill()
	_motion = null

func _drop_older() -> void:
	while not _older.is_empty():
		_drop(_older.size() - 1)

func _drop(index: int) -> void:
	var rect: TextureRect = _older[index].rect
	rect.get_parent().remove_child(rect)
	rect.queue_free()
	_older.remove_at(index)
