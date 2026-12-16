extends Control

var motif := 0
var pigment := Color("#a96cff")


func _draw() -> void:
	var sx := size.x / 200.0
	var sy := size.y / 98.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))
	draw_rect(Rect2(7, 7, 186, 83), Color("#141329"))
	draw_rect(Rect2(7, 7, 186, 83), Color(pigment, .48), false, 1.0, true)
	draw_rect(Rect2(8, 8, 184, 13), Color("#1d1c35"))
	for i in range(3):
		draw_circle(Vector2(15 + i * 6, 14), 1.25, Color(pigment, .88 - i * .2), true, -1.0, true)
	draw_line(Vector2(162, 14), Vector2(180, 14), Color(pigment, .7), 1.0, true)
	draw_rect(Rect2(8, 21, 35, 68), Color("#1b1830"))
	for i in range(5):
		draw_circle(Vector2(15, 29 + i * 10), 1.5, Color(pigment, .5), true, -1.0, true)
		draw_line(Vector2(21, 29 + i * 10), Vector2(34 - i % 2 * 4, 29 + i * 10), Color(pigment, .44), 1.15, true)
	match motif:
		0:
			draw_colored_polygon(PackedVector2Array([Vector2(48, 77), Vector2(85, 52), Vector2(119, 62), Vector2(146, 40), Vector2(187, 65), Vector2(187, 85), Vector2(48, 85)]), Color("#2a2453"))
			draw_colored_polygon(PackedVector2Array([Vector2(48, 83), Vector2(86, 70), Vector2(118, 76), Vector2(150, 57), Vector2(187, 71), Vector2(187, 85), Vector2(48, 85)]), Color(pigment, .40))
			draw_rect(Rect2(53, 29, 52, 34), Color("#263057"))
			draw_rect(Rect2(53, 29, 52, 34), Color(pigment, .7), false, 1.0, true)
			for i in range(3):
				draw_line(Vector2(59, 35 + i * 7), Vector2(94 - i * 4, 35 + i * 7), Color(pigment, .63), 1.3, true)
			draw_rect(Rect2(126, 64, 28, 8), Color("#e1ae71"))
			draw_line(Vector2(141, 64), Vector2(141, 53), Color("#b6e4fc"), 2.0, true)
			draw_circle(Vector2(141, 52), 2.8, Color("#79cfff"), true, -1.0, true)
			draw_circle(Vector2(129, 74), 4.0, Color("#111025"), true, -1.0, true)
			draw_circle(Vector2(150, 74), 4.0, Color("#111025"), true, -1.0, true)
		1:
			draw_rect(Rect2(53, 29, 130, 41), Color("#231e47"))
			var line := PackedVector2Array()
			for i in range(27):
				line.append(Vector2(55.+i*4.8, 58.+sin(i*.33)*8.-i*.64+cos(i*.69)*4.))
			draw_polyline(line, pigment, 2.0, true)
			for i in range(3):
				draw_rect(Rect2(53+i*45, 76, 39, 9), Color(pigment, .3))
		2:
			for i in range(3):
				draw_rect(Rect2(52, 31+i*18, 130, 12), Color(pigment, .13 + i*.055))
				draw_circle(Vector2(60, 37+i*18), 2.8, pigment, true, -1.0, true)
				draw_line(Vector2(68, 37+i*18), Vector2(110, 37+i*18), Color(pigment, .62), 1.2, true)
				draw_line(Vector2(161, 37+i*18), Vector2(171, 37+i*18), Color(pigment, .8), 2.0, true)
		_:
			for i in range(7):
				var x := 53.+i*19.
				var y := 55.+sin(i*.92)*12.
				draw_line(Vector2(x, y), Vector2(x+12., y), pigment, 1.2, true)
				draw_line(Vector2(x, y+4.), Vector2(x+8., y+4.), Color(pigment, .4), 1.2, true)
			draw_line(Vector2(53, 73), Vector2(179, 73), Color(pigment, .29), 1.0, true)
