extends RefCounted

var hosting = false
var roster = []
var seat = 0
var ending = false
var app

func _init(root):
	app = root

func host():
	if app.network.net or app.steam_rooms.pending != "":
		return
	app.rules.save_rules()
	hosting = true
	seat = 0
	roster = []
	app.ui.show_page("lobby")
	if app.steam_rooms.local_test:
		if not app.network.open_local(true):
			app.steam_rooms.fail("Local test already running")
			return
		roster = [1]
		app.ui.show_page("lobby")
	else:
		app.steam_rooms.start_room(app.rules.capacity())

func join_local():
	if not app.steam_rooms.local_test or app.network.net:
		return
	hosting = false
	roster = []
	if not app.network.open_local(false):
		app.steam_rooms.fail("Could not connect to the local test")
		return
	app.ui.show_page("lobby")

func arrived(id):
	if not app.steam_rooms.authorized(id):
		app.network.net.disconnect_peer(id)
		return
	if roster.has(id):
		return
	if app.ui.page != "lobby" or roster.size() >= app.rules.capacity():
		app.network.net.disconnect_peer(id)
		return
	roster.append(id)
	lobby_update()

func departed(id):
	if app.ui.page == "results" or not roster.has(id):
		return
	roster.erase(id)
	if app.ui.page == "lobby":
		lobby_update()
	else:
		ending = true

func lobby_update():
	app.ui.show_page("lobby")
	for i in range(1,roster.size()):
		app.network.send_packet(roster[i],var_to_bytes(["room",app.rules.settings,roster,i]),true)

func leave():
	if app.ui.page == "results":
		app.ui.restore_home()
	app.network.close()
	roster = []
	hosting = false
	ending = false
	if app.ui.page in ["starting","play","results"]:
		app.native.end_session()
	else:
		app.ui.show_page("multi")

func begin():
	if not hosting or roster.size() < 2 or app.ui.page != "lobby":
		return
	app.steam_rooms.lock_room()
	app.network.net.refuse_new_connections = true
	app.rules.settings[1] = roster.size()
	app.network.broadcast(["begin",app.rules.settings])
	app.native.start_native()

func finish(result):
	if app.ui.page != "play":
		return
	app.ui.page = "results"
	app.finished = true
	if not app.native.native_ui.visible:
		app.native.native_ui.open()
	app.native.native_ui.change_screen(app.native.native_ui.main_menu_screen)
	app.ui.open_results.call_deferred(result)
