class_name NovelStageDirector
extends Control
## Staging layers stay below both built-in and host dialogue controls.

var world: Control
var scene_layer: Control
var effect: ColorRect
var filter_layer: ColorRect
var tint: ColorRect
var _scene: CanvasItem
var _scene_id := ""
var _camera: Tween
var _shake: Tween
var _flash: Tween
var _last_flash := -10000
var _target := Vector3(0,0,1)
var _shot := Vector3(0,0,1)
var _shake_shift := Vector2.ZERO

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	world = _layer(self)
	scene_layer = _layer(world)
	filter_layer = _color_layer(Color.WHITE)
	filter_layer.hide()
	effect = _color_layer(Color.TRANSPARENT)
	effect.hide()
	resized.connect(_transform)

func install_tint(color: Color) -> void:
	tint = ColorRect.new()
	tint.color = color
	tint.mouse_filter = MOUSE_FILTER_IGNORE
	world.add_child(tint)
	tint.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func set_overlay(clear: bool) -> void:
	if tint:
		tint.visible = not clear

func _layer(parent: Control) -> Control:
	var value := Control.new()
	value.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(value)
	value.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return value

func _color_layer(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	rect.color = color
	add_child(rect)
	rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return rect

func show_scene(id: String, scene: PackedScene, interactive: bool = false) -> bool:
	if _scene_id == id and is_instance_valid(_scene):
		return true
	var candidate := scene.instantiate()
	if not candidate is CanvasItem or (not candidate is Control and not candidate is Node2D):
		if candidate:
			candidate.queue_free()
		return false
	clear_scene()
	_scene = candidate as CanvasItem
	_scene_id = id
	scene_layer.add_child(_scene)
	if _scene is Control:
		_scene.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if not interactive:
		_disable_gui(_scene)
	return true

func _disable_gui(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.focus_mode = Control.FOCUS_NONE
	for child: Node in node.get_children():
		_disable_gui(child)

func clear_scene() -> void:
	if is_instance_valid(_scene):
		scene_layer.remove_child(_scene)
		_scene.queue_free()
	_scene = null
	_scene_id = ""

func set_filter(material: ShaderMaterial) -> void:
	filter_layer.material = material
	filter_layer.visible = material != null

func camera(zoom: float, x: float, y: float, seconds: float, instant: bool) -> void:
	_kill(_camera)
	_camera = null
	_target = Vector3(x,y,zoom)
	if instant or seconds <= 0.0:
		_set_shot(_target)
	else:
		_camera = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_camera.tween_method(_set_shot,_shot,_target,seconds)

func shake(strength: float, seconds: float) -> void:
	_kill(_shake)
	_shake = create_tween()
	_shake.tween_method(_shake_frame.bind(strength),0.0,1.0,seconds)

func flash(kind: String, seconds: float, alpha: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_flash < 900:
		return false
	_last_flash = now
	_kill(_flash)
	effect.color = Color(1,1,1,minf(alpha,0.32)) if kind == "white" else Color(0,0,0,alpha)
	effect.show()
	_flash = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash.tween_property(effect,"color:a",0.0,maxf(seconds,0.20))
	_flash.tween_callback(effect.hide)
	return true

func stop_transients() -> void:
	_kill(_shake)
	_kill(_flash)
	_shake = null
	_flash = null
	_shake_shift = Vector2.ZERO
	effect.hide()
	_transform()

func snap() -> void:
	_kill(_camera)
	_camera = null
	_set_shot(_target)
	stop_transients()

func clear() -> void:
	clear_scene()
	set_filter(null)
	_target = Vector3(0,0,1)
	snap()

func _set_shot(value: Vector3) -> void:
	_shot = value
	_transform()

func _shake_frame(t: float, strength: float) -> void:
	var fall := strength * (1.0 - t) * sin(PI * t)
	_shake_shift = Vector2(sin(t*TAU*3.0),cos(t*TAU*2.0)) * fall
	_transform()

func _transform() -> void:
	if not world:
		return
	world.pivot_offset = size * 0.5
	world.scale = Vector2.ONE * _shot.z
	world.position = Vector2(_shot.x*size.x,_shot.y*size.y) + _shake_shift

func _kill(tween: Tween) -> void:
	if tween and tween.is_valid():
		tween.kill()
