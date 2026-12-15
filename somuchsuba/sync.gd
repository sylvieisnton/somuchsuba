extends RefCounted

var app

func _init(root):
	app = root

func find_sobo(key):
	for a in app.native.sobo_manager.all_sobos:
		if is_instance_valid(a) and not a.is_queued_for_deletion() and a.replay_id == key:
			return a
	return null

func snapshot():
	var state = []
	for group in [app.mode.sobos_emerging,app.mode.sobos_selectable,app.mode.sobos_in_stack]:
		var list = []
		for a in group:
			if is_instance_valid(a) and not a.is_queued_for_deletion():
				var st = a.capture_sobo_state()
				list.append([a.replay_id,a.data.size,st.suba_positions,st.suba_linear_velocities,st.extra_mass_ball_position,st.extra_mass_ball_linear_velocity,a.merged])
		state.append(list)
	app.network.broadcast(["sync",state,app.native.score_manager.current_score],false)

func sync_board(state,score):
	var seen = {}
	for role in 3:
		for record in state[role]:
			var key = record[0]
			var a = find_sobo(key)
			if is_instance_valid(a) and a.data.size != record[1]:
				discard(a)
				a = null
			if not is_instance_valid(a):
				a = app.native.sobo_manager.create(record[1],record[2][0],key)
			seen[a] = true
			var group = [app.mode.sobos_emerging,app.mode.sobos_selectable,app.mode.sobos_in_stack][role]
			if not group.has(a):
				if app.mode.launching_sobo == a:
					if not app.rules.settings[2] and app.mode.launching:
						continue
					app.mode.cancel_launch()
				app.mode.remove_from_role_lists(a)
				app.mode.float_bar.sobos.erase(a)
				match role:
					0: app.mode.enter_emerging(a)
					1: app.mode.enter_selectable(a)
					2: app.mode.enter_stack(a)
			var st = a.capture_sobo_state()
			if record[2].size() != st.suba_positions.size() or record[3].size() != st.suba_linear_velocities.size():
				continue
			st.suba_positions = record[2]
			st.suba_linear_velocities = record[3]
			st.extra_mass_ball_position = record[4]
			st.extra_mass_ball_linear_velocity = record[5]
			if record.size() > 6:
				st.merged = record[6]
			a.apply_sobo_state(st)
	for a in app.mode.sobos_emerging.duplicate()+app.mode.sobos_selectable.duplicate()+app.mode.sobos_in_stack.duplicate():
		if not seen.has(a):
			discard(a)
	if app.native.score_manager.current_score != score:
		app.native.score_manager.set_score(score)

func discard(a):
	if app.mode.launching_sobo == a:
		app.mode.cancel_launch()
	app.mode.remove_from_role_lists(a)
	app.mode.float_bar.sobos.erase(a)
	a.queue_free()
