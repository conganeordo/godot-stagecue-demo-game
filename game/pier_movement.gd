extends RefCounted
## The host owns movement entirely; invalidate held keys on focus/owner changes.

const DIRECTIONS := {
	KEY_A: Vector2.LEFT, KEY_D: Vector2.RIGHT, KEY_W: Vector2.UP, KEY_S: Vector2.DOWN,
	KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN,
}
const SPEED := 245.0
var held := {}

func input(event: InputEventKey) -> bool:
	if not DIRECTIONS.has(event.keycode):
		return false
	if event.pressed and not event.echo:
		held[event.keycode] = true
	elif not event.pressed:
		held.erase(event.keycode)
	return true

func clear() -> void:
	held.clear()

func step(position: Vector2, bounds: Rect2, delta: float) -> Vector2:
	if held.is_empty():
		return position
	var direction := Vector2.ZERO
	for key: int in held:
		direction += DIRECTIONS[key]
	return (position + direction.normalized() * SPEED * delta).clamp(bounds.position, bounds.end)
