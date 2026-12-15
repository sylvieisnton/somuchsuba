extends RefCounted

var address = ""
var hosting = false
var roster = []
var seat = 0
var ending = false
var app

func _init(root):
	app = root

func save_address(value):
	address = value.strip_edges()

func host():
	app.rules.save_rules()
	if not app.network.listen(app.rules.capacity()):
		app.ui.notice = "Could not open UDP port %d." % app.network.PORT
		app.ui.show_page("rules")
		return
	hosting = true
	seat = 0
	roster = [1]
	app.ui.show_page("lobby")

func connect_host(value):
	save_address(value)
	if not address.is_valid_ip_address():
		app.ui.notice = "Enter the host's IP address."
		app.ui.show_page("join")
		return
	if not app.network.join_server(address):
		app.ui.notice = "Could not connect."
		app.ui.show_page("join")
		return
	hosting = false
	roster = []
	app.elapsed = 0
	app.ui.show_page("lobby")

func arrived(id):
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
