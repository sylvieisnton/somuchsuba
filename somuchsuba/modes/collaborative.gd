extends RefCounted

var held = {}
var host
var app

func _init(root):
	app = root

func expand_pit():
	var extra = 44.0*maxi(0,app.rules.settings[1]-4)
	if extra == 0:
		return
	var walls = app.mode.get_node("StructureInvertedPoly")
	var points = PackedVector2Array()
	for p in walls.original_polygon:
		var shift = signf(p.x)*extra
		if p.y < -200:
			points.append(p)
		elif p.x > 0 and p.y == 256:
			points.append(Vector2(p.x,-130))
			points.append(Vector2(p.x+shift,10))
			points.append(p+Vector2(shift,0))
		elif p.x < 0 and p.y == 256:
			points.append(p+Vector2(shift,0))
			points.append(Vector2(p.x+shift,10))
			points.append(Vector2(p.x,-130))
		else:
			points.append(p+Vector2(shift,0))
	walls.original_polygon = points
	walls.polygon = points
	for shape in walls.static_body.get_children():
		if shape is CollisionShape2D:
			walls.static_body.remove_child(shape)
			shape.queue_free()
	walls.generate_walls()
	walls.apply_style_gap()
	app.mode.world_play_area.position.x -= extra
	app.mode.world_play_area.size.x += extra*2

func launched(sobo,velocity):
	if app.ui.page == "play" and not app.rules.settings[0]:
		if not app.lobby.hosting:
			app.network.send_packet(1,var_to_bytes(["fling",sobo.replay_id,velocity]),true)
		elif app.rules.settings[2]:
			release_others(sobo)

func release_others(sobo):
	for id in held.keys():
		if held[id] == sobo.replay_id:
			held.erase(id)

func remote_launch(id,key,v):
	var a = app.sync.find_sobo(key)
	if not is_instance_valid(a) or not v.is_finite():
		return
	var selectable = app.mode.sobos_selectable.has(a)
	var retained = held.get(id,-1) == key
	held.erase(id)
	if not selectable and not (retained and not app.rules.settings[2]):
		return
	if selectable:
		if app.mode.launching_sobo == a:
			if not app.rules.settings[2] and app.mode.launching:
				host = [a,a.get_suba_mean()[0]]
			app.mode.cancel_launch()
		app.mode.launch_sobo(a,v.limit_length(1.0))
	else:
		a.set_velocity(v.limit_length(1.0)*app.mode.max_launch_velocity)

func update_hold():
	if host != null and not app.native.player_input.click_down:
		var saved = host
		host = null
		if app.ui.page == "play" and is_instance_valid(app.mode) and is_instance_valid(saved[0]) and not saved[0].is_queued_for_deletion() and app.mode.sobos_in_stack.has(saved[0]):
			var vec = app.mode.get_pointer_launch_vector(saved[1],app.native.player_input.cursor_pos)
			saved[0].set_velocity(vec.limit_length(1)*app.mode.max_launch_velocity)
