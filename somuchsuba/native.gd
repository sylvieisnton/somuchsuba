extends RefCounted

var signal_bus
var game_mode_manager
var score_manager
var achievement_tracker
var sobo_manager
var player_input
var style_manager
var old_flags = []
var native_ui
var app

func _init(root):
	app = root

func bind_native():
	signal_bus = app.get_node_or_null("/root/SignalBus")
	game_mode_manager = app.get_node_or_null("/root/GameModeManager")
	score_manager = app.get_node_or_null("/root/ScoreManager")
	achievement_tracker = app.get_node_or_null("/root/AchievementTracker")
	sobo_manager = app.get_node_or_null("/root/SoboManager")
	player_input = app.get_node_or_null("/root/PlayerInput")
	style_manager = app.get_node_or_null("/root/StyleManager")
	return null not in [signal_bus, game_mode_manager, score_manager, achievement_tracker, sobo_manager, player_input, style_manager]

func start_native():
	app.ui.restore_home()
	app.ui.page = "starting"
	app.network.timeout = 0
	app.versus.queued = 0
	app.versus.merges = 0
	app.finished = false
	app.versus.standings.clear()
	app.collab.held.clear()
	app.pointers.peers.clear()
	app.versus.remaining = app.rules.settings[5]*60.0
	var before = game_mode_manager.current_scene
	native_ui.main_menu_screen.new_game_btn.release_press.emit()
	for frame in 300:
		await app.get_tree().process_frame
		if app.ui.page != "starting":
			return
		var current = game_mode_manager.current_scene
		if is_instance_valid(current) and current != before and current.is_node_ready() and not native_ui.visible:
			if not current.has_method("launch_sobo"):
				break
			app.mode = current
			old_flags = [score_manager.disable_score_submitting,achievement_tracker.disable_achievements,game_mode_manager.current_game_mode,game_mode_manager.current_game_mode.allows_saving]
			score_manager.disable_score_submitting = true
			achievement_tracker.disable_achievements = true
			game_mode_manager.current_game_mode.allows_saving = false
			if not app.rules.settings[0]:
				app.collab.expand_pit()
				app.mode.get_node("LaunchArrow").modulate = Color(app.pointers.PALETTE[app.lobby.seat])
			app.ui.page = "play"
			print("[SoMuchSuba] native match ",app.mode.get_path()," seat ",app.lobby.seat)
			return
	push_warning("SoMuchSuba requires a new game.")
	app.lobby.leave()

func restore_flags():
	if old_flags.is_empty():
		return
	score_manager.disable_score_submitting = old_flags[0]
	achievement_tracker.disable_achievements = old_flags[1]
	old_flags[2].allows_saving = old_flags[3]
	old_flags.clear()

func end_session():
	if is_instance_valid(app.mode) and app.mode == game_mode_manager.current_scene:
		game_mode_manager.end_game_mode()
		if not native_ui.visible:
			native_ui.open()
		native_ui.change_screen(native_ui.main_menu_screen)
	app.pointers.clear_pointers()
	app.collab.held.clear()
	app.collab.host = null
	restore_flags()
	app.ui.page = ""
	app.mode = null
