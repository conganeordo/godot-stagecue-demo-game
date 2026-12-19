extends Node2D

const WALK_AREA := Rect2(100, 272, 737, 153)
const KEEPER := Vector2(456, 330)
const SPAWN := Vector2(189, 367)
var runner := SPAWN
var near_keeper := false

func repaint(at: Vector2, near: bool) -> void:
	runner = at
	near_keeper = near
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0,0,960,540),Color("#102938"))
	draw_rect(Rect2(0,203,960,282),Color("#15505a"))
	for i in 12:
		var y := 217.0 + i * 23.0
		var x := float((i * 311) % 710)
		draw_line(Vector2(x,y),Vector2(x+124,y),Color("#2d7480"),2.0)
	draw_rect(Rect2(73,254,800,196),Color("#322f32"))
	draw_rect(Rect2(81,257,784,180),Color("#685449"))
	for i in 8:
		var y := 262.0 + i * 23.5
		draw_line(Vector2(85,y),Vector2(861,y),Color("#89725d"),2.0)
		for j in 3:
			var x := 230.0 + j * 206.0 + (i % 2) * 64.0
			draw_line(Vector2(x,y),Vector2(x,y+22),Color("#58483e"),2.0)
	draw_rect(Rect2(760,206,80,49),Color("#344648"))
	draw_rect(Rect2(754,201,92,16),Color("#283340"))
	draw_rect(Rect2(781,218,26,20),Color("#f6c07f"))
	draw_line(Vector2(104,257),Vector2(849,257),Color("#a99373"),4.0)
	for point in [Vector2(107,251),Vector2(328,251),Vector2(543,251),Vector2(847,251)]:
		draw_rect(Rect2(point-Vector2(5,9),Vector2(10,39)),Color("#58454b"))
	draw_circle(KEEPER+Vector2(0,1),39,Color("#f0b5743b"))
	draw_arc(KEEPER+Vector2(0,1),40,0,TAU,60,Color("#ffd294") if near_keeper else Color("#8c6d58"),2.0,true)
	_person(KEEPER,Color("#f3ae68"),Color("#3d535a"),true)
	_person(runner,Color("#a2e3c7"),Color("#246b73"),false)

func _person(at: Vector2, head: Color, coat: Color, keeper: bool) -> void:
	draw_set_transform(at)
	draw_circle(Vector2(0,9),14,Color("#24333980"))
	draw_rect(Rect2(-9,-13,18,23),coat)
	draw_rect(Rect2(-8,8,6,8),Color("#153541"))
	draw_rect(Rect2(2,8,6,8),Color("#153541"))
	draw_rect(Rect2(-7,-23,14,14),head)
	if keeper:
		draw_rect(Rect2(-11,-25,22,5),Color("#f8c88c"))
	else:
		draw_rect(Rect2(-6,-10,12,4),head)
	draw_set_transform(Vector2.ZERO)
