extends Node

var mode
var finished = false
var elapsed = 0.0
var native
var rules
var ui
var lobby
var network
var steam_rooms
var pointers
var sync
var collab
var versus

func load_module(relative_path):
	var path = get_script().resource_path.get_base_dir().path_join(relative_path)
	var source = FileAccess.get_file_as_string(path)
	if source.is_empty():
		push_error("Missing module: "+path)
		return null
	var script = GDScript.new()
	script.source_code = source
	script.take_over_path(path)
	if script.reload() != OK:
		push_error("Could not compile "+path)
		return null
	return script.new(self)

func _ready():
	process_mode = Node.PROCESS_MODE_DISABLED
	native = load_module("native.gd")
	rules = load_module("settings.gd")
	ui = load_module("menu.gd")
	lobby = load_module("lobby.gd")
	network = load_module("network.gd")
	steam_rooms = load_module("steam.gd")
	pointers = load_module("cursors.gd")
	sync = load_module("sync.gd")
	collab = load_module("modes/collaborative.gd")
	versus = load_module("modes/competitive.gd")
	if null in [native, rules, ui, lobby, network, steam_rooms, pointers, sync, collab, versus]:
		push_error("SoMuchSuba installation is incomplete. Reinstall the full mod.")
		return
	if not native.bind_native():
		push_warning("SoMuchSuba requires the game runtime.")
		return
	rules.load_rules()
	steam_rooms.initialize()
	native.signal_bus.on_sobo_merge.connect(versus.merged)
	native.signal_bus.on_sobo_launch.connect(collab.launched)
	native.signal_bus.on_game_over.connect(versus.game_over)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _exit_tree():
	if process_mode == Node.PROCESS_MODE_DISABLED:
		return
	ui.restore_home()
	if is_instance_valid(ui.native_button):
		ui.native_button.queue_free()
	network.close()
	native.restore_flags()

func _input(event):
	ui.handle_input(event)

func _process(dt):
	ui.update_menu(dt)
	collab.update_hold()
	steam_rooms.tick(dt)
	network.poll(dt)
	if ui.page != "play":
		return
	pointers.tick_aim(dt)
	versus.tick_attack(dt)
	elapsed += dt
	if elapsed < (0.2 if rules.settings[0] else 0.066):
		return
	elapsed = 0
	if lobby.hosting:
		if not rules.settings[0]:
			sync.snapshot()
		versus.evaluate()
	elif rules.settings[0]:
		network.send_packet(1,var_to_bytes(["score",native.score_manager.current_score,finished]),false)
