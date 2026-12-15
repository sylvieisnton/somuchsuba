extends RefCounted

const PROTOCOL = "somuchsuba"
const FRIENDS_ONLY = 1
const IMMEDIATE_FRIEND = 4
const VIRTUAL_PORT = 42
var app
var api
var lobby_id = 0
var owner_id = 0
var pending = ""
var requested = 0
var invitation = 0
var elapsed = 0.0
var check_members = 0.0
var local_test = false
var search_offset = 0

func _init(root):
	app = root

func initialize():
	local_test = app.ui.local_role in ["host","guest"]
	if local_test:
		return
	var manager = app.get_node_or_null("/root/SteamManager")
	if not manager or not ClassDB.class_exists("SteamMultiplayerPeer"):
		return
	if manager.steam_ready:
		bind_steam()
	elif manager.has_signal("steam_initialized"):
		manager.connect("steam_initialized",bind_steam,CONNECT_ONE_SHOT)

func bind_steam():
	if api != null:
		return
	api = app.get_node("/root/SteamManager").steam
	api.lobby_created.connect(created)
	api.lobby_joined.connect(joined)
	api.join_requested.connect(on_invite)
	api.lobby_kicked.connect(kicked)
	api.initRelayNetworkAccess()
	var args = OS.get_cmdline_args()
	args.append_array(api.getLaunchCommandLine().split(" ",false))
	var index = args.find("+connect_lobby")
	if index >= 0 and index+1 < args.size():
		invitation = int(args[index+1])

func available():
	return api != null and app.get_node("/root/SteamManager").steam_ready

func on_invite(id,_friend):
	if lobby_id == 0 and pending == "":
		invitation = id

func tick(dt):
	if local_test or api == null:
		return
	if invitation and app.ui.page in ["","multi","join"] and is_instance_valid(app.ui.native_button) and not is_instance_valid(app.native.game_mode_manager.current_scene):
		var id = invitation
		invitation = 0
		if app.ui.page == "":
			app.ui.open_online()
		if app.ui.page in ["multi","join"]:
			join_room(id)
	if pending != "":
		elapsed += dt
		if elapsed > 20:
			fail("Steam lobby request timed out")
			return
	if lobby_id == 0 or app.ui.page == "results":
		return
	check_members -= dt
	if check_members <= 0:
		check_members = 1.0
		if not available() or api.getLobbyOwner(lobby_id) != owner_id:
			fail("Steam host left")
			return
		if app.lobby.hosting and app.network.net:
			for peer_id in app.lobby.roster.slice(1):
				if not authorized(peer_id):
					app.network.net.disconnect_peer(peer_id)
					if app.lobby.roster.has(peer_id):
						app.lobby.departed(peer_id)

func start_room(capacity):
	if not available():
		fail("Launch Sobosuba through Steam and sign in")
		return
	pending = "create"
	elapsed = 0
	api.createLobby(FRIENDS_ONLY,capacity)

func created(result,id):
	if pending != "create":
		if result == 1 and id != lobby_id:
			api.leaveLobby(id)
		return
	pending = ""
	if result != 1:
		fail("Steam could not create a lobby")
		return
	lobby_id = id
	owner_id = api.getSteamID()
	if not app.network.open_steam(true,owner_id):
		fail("Steam host unavailable")
		return
	if not api.setLobbyData(id,"somuchsuba",PROTOCOL):
		fail("Could not set Steam lobby version")
		return
	api.setLobbyData(id,"mode",app.rules.mode_name())
	api.setLobbyData(id,"state","open")
	app.lobby.roster = [1]
	app.ui.show_page("lobby")

func join_room(id):
	if not available() or id <= 0 or pending != "" or lobby_id or app.ui.page not in ["multi","join"]:
		return
	requested = id
	pending = "join"
	elapsed = 0
	app.lobby.hosting = false
	app.lobby.roster = []
	app.ui.show_page("lobby")
	api.joinLobby(id)

func joined(id,_permissions,_locked,response):
	if id == lobby_id and lobby_id != 0:
		return
	if pending != "join" or (id != requested and id != 0):
		if response == 1 and pending != "create":
			api.leaveLobby(id)
		return
	pending = ""
	if response != 1 or id == 0:
		fail("Steam lobby full or unavailable")
		return
	lobby_id = id
	owner_id = api.getLobbyOwner(id)
	if api.getLobbyData(id,"somuchsuba") != PROTOCOL:
		fail("Both players need SoMuchSuba 0.6.0")
		return
	if api.getLobbyData(id,"state") != "open" or owner_id == api.getSteamID() or not owner_id:
		fail("Match already started or host unavailable")
		return
	if not app.network.open_steam(false,owner_id):
		fail("Could not connect to the Steam host")

func authorized(peer_id):
	if local_test:
		return true
	if not lobby_id or not available():
		return false
	var steam_id = app.network.net.get_steam_id_for_peer_id(peer_id)
	if not steam_id or steam_id == owner_id:
		return false
	for i in api.getNumLobbyMembers(lobby_id):
		if api.getLobbyMemberByIndex(lobby_id,i) == steam_id:
			return true
	return false

func lock_room():
	if lobby_id:
		api.setLobbyJoinable(lobby_id,false)
		api.setLobbyData(lobby_id,"state","playing")

func invite():
	if lobby_id and api.isOverlayEnabled():
		api.activateGameOverlayInviteDialog(lobby_id)
	else:
		app.ui.notice = "Enable the Steam overlay or ask friends to use join"
		app.ui.show_page("lobby")

func browse(offset=0):
	search_offset = offset
	app.ui.show_page("join")

func list_friends():
	if not available():
		app.ui.native_note("Steam is offline")
		return
	var rooms = {}
	for i in api.getFriendCount(IMMEDIATE_FRIEND):
		var friend_id = api.getFriendByIndex(i,IMMEDIATE_FRIEND)
		var game = api.getFriendGamePlayed(friend_id)
		var room = int(game.get("lobby",0))
		if room <= 0 or int(game.get("id",0)) != api.getAppID() or rooms.has(room):
			continue
		if api.getLobbyData(room,"state") == "playing":
			continue
		rooms[room] = api.getFriendPersonaName(friend_id).left(26)
	if rooms.is_empty():
		app.ui.native_note("no friends hosting")
	if search_offset >= rooms.size():
		search_offset = 0
	for room in rooms.keys().slice(search_offset,search_offset+4):
		app.ui.native_action("join "+rooms[room],join_room.bind(room))
	if rooms.size()>4:
		app.ui.native_action("more",browse.bind(search_offset+4))
	app.ui.native_action("refresh",browse)

func kicked(id,_admin,_disconnect):
	if id == lobby_id:
		fail("Steam lobby closed")

func fail(reason):
	app.ui.notice = reason
	app.lobby.leave()

func close():
	pending = ""
	requested = 0
	elapsed = 0
	check_members = 0
	owner_id = 0
	var old = lobby_id
	lobby_id = 0
	if old and api:
		api.leaveLobby(old)
