extends RefCounted

var net
const PORT = 24782
var timeout = 0.0
var app

func _init(root):
	app = root

func listen(capacity):
	net = ENetMultiplayerPeer.new()
	if net.create_server(PORT, capacity - 1) != OK:
		net = null
		return false
	net.peer_connected.connect(app.lobby.arrived)
	net.peer_disconnected.connect(app.lobby.departed)
	return true

func join_server(address):
	timeout = 0
	net = ENetMultiplayerPeer.new()
	if net.create_client(address, PORT) != OK:
		net = null
		return false
	return true

func close():
	if net:
		net.close()
	net = null

func send_packet(id,data,reliable,channel=0):
	net.transfer_channel = channel
	net.set_target_peer(id)
	net.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	net.put_packet(data)

func broadcast(msg,reliable=true,channel=0):
	var data = var_to_bytes(msg)
	for id in app.lobby.roster.slice(1):
		send_packet(id,data,reliable,channel)

func receive(id,msg):
	if not msg is Array or msg.is_empty() or not msg[0] is String:
		return
	if app.lobby.hosting:
		if app.ui.page != "play" or not app.lobby.roster.has(id):
			return
		match msg[0]:
			"attack":
				if app.rules.settings[0]: app.versus.attack(id)
			"score":
				if msg.size()==3 and msg[1] is int and msg[2] is bool:
					app.versus.standings[id] = [msg[1],msg[2]]
			"aim":
				var info = msg.slice(1)
				if app.pointers.valid_aim(info):
					app.pointers.remember_aim(id,info)
					if not app.rules.settings[0]:
						var a = app.sync.find_sobo(info[0])
						if info[1] and is_instance_valid(a) and app.mode.sobos_selectable.has(a):
							app.collab.held[id] = info[0]
						elif not info[1]:
							app.collab.held.erase(id)
			"fling":
				if not app.rules.settings[0] and msg.size()==3 and msg[1] is int and msg[2] is Vector2:
					app.collab.remote_launch(id,msg[1],msg[2])
	elif id == 1:
		match msg[0]:
			"room":
				if app.ui.page == "lobby" and msg.size()==4 and msg[1] is Array and msg[1].size()==6 and msg[2] is Array and msg[2].size()<=8 and msg[3] is int and msg[3]>=0 and msg[3]<msg[2].size():
					app.rules.settings = msg[1]
					app.lobby.roster = msg[2]
					app.lobby.seat = msg[3]
					app.ui.show_page("lobby")
			"begin":
				if app.ui.page == "lobby" and msg.size()==2 and app.lobby.roster.size()>=2:
					app.rules.settings = msg[1]
					app.native.start_native()
			"drop":
				if app.ui.page == "play": app.versus.queued += app.rules.settings[4]
			"sync":
				if app.ui.page == "play" and not app.rules.settings[0] and msg.size()==3:
					app.sync.sync_board(msg[1],msg[2])
			"pointers":
				if app.ui.page == "play" and msg.size()==2 and msg[1] is Dictionary:
					for peer in msg[1]:
						app.pointers.remember_aim(peer,msg[1][peer])
			"end":
				if msg.size()==2: app.lobby.finish(msg[1])

func poll(dt):
	if not net:
		return
	if app.ui.page == "results":
		if net.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			net.poll()
		return
	if app.ui.page == "play" and (not is_instance_valid(app.mode) or app.mode != app.native.game_mode_manager.current_scene):
		app.lobby.leave()
		return
	net.poll()
	timeout += dt
	if app.lobby.ending or net.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED or (app.lobby.roster.is_empty() and timeout>12):
		app.ui.notice = "connection closed"
		app.lobby.leave()
		return
	for k in mini(128,net.get_available_packet_count()):
		var id = net.get_packet_peer()
		var data = net.get_packet()
		if data.size() <= (256 if app.lobby.hosting else 524288):
			receive(id,bytes_to_var(data))
