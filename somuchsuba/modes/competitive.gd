extends RefCounted

var merges = 0
var queued = 0
var delay = 0.0
var remaining = 0.0
var standings = {}
var app

func _init(root):
	app = root

func merged(_a,_b,_result):
	if app.ui.page != "play" or not app.rules.settings[0] or app.finished:
		return
	merges += 1
	if merges % app.rules.settings[3] == 0:
		if app.lobby.hosting:
			attack(1)
		else:
			app.network.send_packet(1,var_to_bytes(["attack"]),true)

func attack(from):
	for id in app.lobby.roster:
		if id == from:
			continue
		if id == 1:
			queued += app.rules.settings[4]
		else:
			app.network.send_packet(id,var_to_bytes(["drop"]),true)

func drop():
	var size = [1,2,4].pick_random()
	var body = app.native.sobo_manager.create(size,Vector2(randf_range(-185,185),-140))
	app.mode.enter_stack(body)
	body.set_velocity(Vector2(0,125))
	queued -= 1
	delay = 0.36

func game_over():
	if app.ui.page == "play" and not app.finished:
		app.finished = true
		if app.lobby.hosting:
			standings[1] = [app.native.score_manager.current_score,true]
		else:
			app.network.send_packet(1,var_to_bytes(["score",app.native.score_manager.current_score,true]),true)

func evaluate():
	standings[1] = [app.native.score_manager.current_score,app.finished]
	var alive = []
	for id in app.lobby.roster:
		if not standings.get(id,[0,false])[1]:
			alive.append(id)
	var result = ""
	if not app.rules.settings[0]:
		if app.finished:
			result = "team score  "+str(app.native.score_manager.current_score)
	elif alive.size() <= 1:
		result = "draw" if alive.is_empty() else "player %d wins" % (app.lobby.roster.find(alive[0])+1)
	elif app.rules.settings[5] and remaining <= 0:
		var best = -1
		for id in alive:
			var points = standings.get(id,[0,false])[0]
			if points > best:
				result = "player %d wins" % (app.lobby.roster.find(id)+1)
				best = points
			elif points == best:
				result = "draw"
	if result != "":
		app.network.broadcast(["end",result])
		app.lobby.finish(result)

func tick_attack(dt):
	remaining -= dt
	delay -= dt
	if queued>0 and delay<=0 and not app.finished and not app.native.native_ui.visible:
		drop()
