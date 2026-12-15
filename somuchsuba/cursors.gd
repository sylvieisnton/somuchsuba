extends RefCounted

const PALETTE = ["69ebcf","ffab62","c197ff","ff779c","73bfff","ffea71","a3f578","ffffff"]
var arrows = {}
var cursors = {}
var aim_age = {}
var aim_clock = 0.0
var peers = {}
var app

func _init(root):
	app = root

func aim():
	var a = app.mode.launching_sobo if app.mode.launching else app.mode.hovered_sobo
	var dragging = app.mode.launching and is_instance_valid(a) and not app.native.native_ui.visible
	var key = a.replay_id if is_instance_valid(a) else 0
	var origin = a.get_suba_mean()[0] if dragging else Vector2.ZERO
	var vec = app.mode.normalized_launch_vector if dragging else Vector2.ZERO
	return [key,dragging,vec,app.native.player_input.cursor_pos,origin,not app.native.native_ui.visible and not app.finished]

func valid_aim(info):
	return info is Array and info.size()==6 and info[0] is int and info[1] is bool and info[2] is Vector2 and info[2].is_finite() and info[3] is Vector2 and info[3].is_finite() and info[4] is Vector2 and info[4].is_finite() and info[5] is bool

func remember_aim(id,info):
	if not app.lobby.roster.has(id) or id == app.lobby.roster[app.lobby.seat] or not valid_aim(info):
		return
	peers[id] = info
	aim_age[id] = 0.0

func remote_arrow(id):
	if not arrows.has(id):
		var original = app.mode.get_node("LaunchArrow")
		var arrow = original.duplicate(Node.DUPLICATE_SCRIPTS)
		original.get_script().set("_0",original)
		arrow.name = "RemoteAim"+str(id)
		app.mode.add_child(arrow)
		original.get_script().set("_0",original)
		arrow.modulate = Color(PALETTE[app.lobby.roster.find(id)])
		arrow.stretch_sfx.volume_db = -80.0
		arrows[id] = arrow
	return arrows[id]

func update_pointers(dt):
	for id in aim_age:
		aim_age[id] += dt
		var info = peers[id]
		var shown = info[5] and aim_age[id] < 0.6 and not app.native.native_ui.visible
		if not cursors.has(id):
			var cursor = Sprite2D.new()
			cursor.name = "RemoteCursor"+str(id)
			cursor.texture = app.native.style_manager.current_style.cursor_texture
			if not cursor.texture:
				cursor.texture = load(ProjectSettings.get_setting("display/mouse_cursor/custom_image"))
			cursor.modulate = Color(PALETTE[app.lobby.roster.find(id)])
			cursor.z_index = 1000
			app.mode.add_child(cursor)
			cursor.global_position = info[3]
			cursors[id] = cursor
		var cursor = cursors[id]
		if shown:
			cursor.global_position = cursor.global_position.lerp(info[3],1.0-exp(-40.0*dt)) if cursor.visible else info[3]
			cursor.scale = Vector2.ONE/maxf(0.01,app.mode.get_global_transform_with_canvas().get_scale().x)
		cursor.visible = shown
		var dragging = shown and info[1] and info[2].length_squared()>0.0001
		if not dragging:
			if arrows.has(id):
				arrows[id].hide()
			continue
		var a = app.sync.find_sobo(info[0]) if not app.rules.settings[0] else null
		var origin = a.get_suba_mean()[0] if is_instance_valid(a) else info[4]
		var arrow = remote_arrow(id)
		arrow.show()
		arrow.set_arrow(origin,info[2].limit_length(1.0)*arrow.max_length)

func send_pointers():
	if app.lobby.hosting:
		var batch = {1:aim()}
		for id in aim_age:
			if aim_age[id]<0.5:
				batch[id] = peers[id]
		app.network.broadcast(["pointers",batch],false,1)
	else:
		app.network.send_packet(1,var_to_bytes(["aim"]+aim()),false,1)

func tick_aim(dt):
	update_pointers(dt)
	aim_clock += dt
	if aim_clock >= 1.0/30.0:
		aim_clock = fmod(aim_clock,1.0/30.0)
		send_pointers()

func clear_pointers():
	for arrow in arrows.values():
		if is_instance_valid(arrow):
			arrow.queue_free()
	arrows.clear()
	for cursor in cursors.values():
		if is_instance_valid(cursor):
			cursor.queue_free()
	cursors.clear()
	aim_age.clear()
	peers.clear()
	aim_clock = 0.0
