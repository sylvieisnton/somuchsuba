extends RefCounted

var local_role = OS.get_environment("SOMUCHSUBA_TEST")
var home_visibility = []
var rows = []
var native_button
var reference_button
var scan_time = 0.0
var page = ""
var notice = ""
var app

func _init(root):
	app = root

func find_title():
	if is_instance_valid(native_button):
		return
	app.native.native_ui = app.get_node_or_null("/root/Main/Ui/MainHBox/MainVBox/Menu")
	if not is_instance_valid(app.native.native_ui):
		return
	var sample = app.native.native_ui.main_menu_screen.new_game_btn
	if is_instance_valid(sample) and sample.is_node_ready():
		if install_entry(sample,sample.label) and local_role in ["host","guest"]:
			local_setup.call_deferred()

func local_setup():
	var window = app.get_window()
	window.mode = Window.MODE_WINDOWED
	var area = DisplayServer.screen_get_usable_rect()
	if area.size.x > 0:
		var half = int(area.size.x / 2)
		window.size = Vector2i(half-28,mini(area.size.y-90,int(half*0.8)))
		window.position = area.position + Vector2i(14+(half if local_role=="guest" else 0),54)
	window.title = "sobosuba  •  "+local_role
	app.lobby.address = "127.0.0.1"
	open_online()
	show_page("join" if local_role=="guest" else "host")
	print("[SoMuchSuba] local ",local_role," page ",page," address ",app.lobby.address," profile ",OS.get_user_data_dir())

func matching_child(model,entry,node):
	var indices = []
	while node != model:
		indices.push_front(node.get_index())
		node = node.get_parent()
	var result = entry
	for index in indices:
		if index >= result.get_child_count():
			return null
		result = result.get_child(index)
	return result

func copy_menu_control(model,title):
	var entry = model.duplicate(Node.DUPLICATE_SCRIPTS)
	if entry == null:
		return null
	var own_label = matching_child(model,entry,title)
	if not own_label is Label or not entry.is_ancestor_of(own_label):
		entry.free()
		return null
	for prop in model.get_property_list():
		if (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) and (prop.usage & PROPERTY_USAGE_STORAGE):
			var value = model.get(prop.name)
			if value is Node and model.is_ancestor_of(value):
				entry.set(prop.name,matching_child(model,entry,value))
			elif value is Array:
				var items = value.duplicate()
				for index in items.size():
					var child = items[index]
					if child is Node and model.is_ancestor_of(child):
						items[index] = matching_child(model,entry,child)
				entry.set(prop.name,items)
	entry.set("label",own_label)
	entry.tooltip_text = ""
	return entry

func install_entry(model,title):
	var entry = copy_menu_control(model,title)
	if not entry:
		return false
	entry.name = "SoMuchSubaOnline"
	entry.label.text = "multiplayer"
	entry.connect("release_press",open_online)
	reference_button = model
	native_button = entry
	model.add_sibling(entry)
	entry.label.text = "multiplayer"
	print("[SoMuchSuba] Added Multiplayer beside ",model.get_path())
	return true

func use_menu_font(control):
	if is_instance_valid(reference_button):
		var source = reference_button.get("label")
		if is_instance_valid(source):
			control.add_theme_font_override("font",source.get_theme_font("font"))
			control.add_theme_color_override("font_color",source.get_theme_color("font_color"))

func clear_rows():
	for row in rows:
		if is_instance_valid(row):
			row.hide()
			row.queue_free()
	rows.clear()

func restore_home():
	clear_rows()
	for saved in home_visibility:
		if is_instance_valid(saved[0]):
			saved[0].visible = saved[1]
	home_visibility.clear()

func open_online():
	if page == "play":
		app.lobby.leave.call_deferred()
		return
	if is_instance_valid(app.native.game_mode_manager.current_scene):
		return
	if page != "" or not is_instance_valid(native_button):
		return
	for item in native_button.get_parent().get_children():
		if item is Control:
			home_visibility.append([item,item.visible])
			item.hide()
	show_page("multi")

func back_home():
	show_page("")
	restore_home()

func add_row(row):
	var anchor = native_button if rows.is_empty() else rows.back()
	anchor.add_sibling(row)
	rows.append(row)
	row.show()

func native_action(txt,action):
	var row = copy_menu_control(reference_button,reference_button.label)
	if not row:
		push_error("SoMuchSuba: failed to create native menu control")
		return null
	row.name = "Online"+txt.to_pascal_case()
	row.label.text = txt.to_lower()
	row.connect("release_press",action,CONNECT_DEFERRED)
	add_row(row)
	row.label.text = txt.to_lower()
	return row

func native_note(txt):
	var note = reference_button.label.duplicate(0)
	note.text = txt
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size",reference_button.label.get_theme_font_size("font_size"))
	use_menu_font(note)
	add_row(note)

func native_field(value,hint):
	var field = app.get_node("/root/Console").find_child("CommandLine",true,false).duplicate(0)
	field.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	field.editable = true
	field.process_mode = Node.PROCESS_MODE_ALWAYS
	field.max_length = 45
	field.text = value
	field.placeholder_text = hint
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_size_override("font_size",reference_button.label.get_theme_font_size("font_size"))
	use_menu_font(field)
	add_row(field)
	return field

func handle_input(event):
	if page not in ["rules","join"]:
		return
	if event is InputEventMouseButton:
		for field in rows:
			if not field is LineEdit or not field.is_visible_in_tree():
				continue
			var point = field.get_global_transform_with_canvas().affine_inverse()*event.position
			if not Rect2(Vector2.ZERO,field.size).has_point(point):
				continue
			if event.button_index == MOUSE_BUTTON_LEFT:
				app.get_viewport().set_input_as_handled()
				if event.pressed:
					field.grab_focus()
					field.select_all()
				return
			if page == "rules" and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				app.get_viewport().set_input_as_handled()
				step_number(field,1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1)
				return
	elif event is InputEventKey and event.pressed and page == "rules":
		var active = app.get_viewport().gui_get_focus_owner()
		if not active is LineEdit or not rows.has(active):
			return
		if event.keycode in [KEY_UP,KEY_DOWN]:
			step_number(active,1 if event.keycode==KEY_UP else -1)
			app.get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_TAB,KEY_ENTER,KEY_KP_ENTER]:
			var next = rows[posmod(rows.find(active)+( -2 if event.shift_pressed else 2),6)]
			next.grab_focus()
			next.select_all()
			app.get_viewport().set_input_as_handled()

func step_number(field,delta):
	var i = int(rows.find(field)/2)
	field.text = str(clampi(int(field.text)+delta,[1,1,0][i],[99,10,60][i]))
	field.grab_focus()
	field.select_all()

func toggle_release():
	app.rules.settings[2] = 1-app.rules.settings[2]
	show_page("rules")

func open_competitive(fields):
	for i in 3:
		var value = fields[i].text.strip_edges()
		if not value.is_valid_int() or int(value) < [1,1,0][i] or int(value) > [99,10,60][i]:
			fields[i].grab_focus()
			fields[i].select_all()
			return
		app.rules.settings[3+i] = int(value)
	app.lobby.host()

func native_page():
	match page:
		"multi":
			native_action("join",show_page.bind("join"))
			native_action("host",show_page.bind("host"))
			native_action("back",back_home)
		"host":
			native_action("competitive",choose.bind(1))
			native_action("collaborative",choose.bind(0))
			native_action("back",show_page.bind("multi"))
		"join":
			var field = native_field(app.lobby.address,"host IP address")
			field.text_changed.connect(app.lobby.save_address)
			field.text_submitted.connect(app.lobby.connect_host,CONNECT_DEFERRED)
			native_action("connect",func(): app.lobby.connect_host(field.text))
			native_action("back",show_page.bind("multi"))
			field.grab_focus()
		"rules":
			if app.rules.settings[0]:
				var fields = []
				for i in 3:
					native_note(["merges per attack (1-99)","blobs per rival (1-10)","minutes (0 for endless, max 60)"][i])
					fields.append(native_field(str(app.rules.settings[3+i]),""))
					fields.back().max_length = 2
				native_action("open lobby",open_competitive.bind(fields))
				fields[0].grab_focus()
				fields[0].select_all()
			else:
				native_action("force release on fling: "+("on" if app.rules.settings[2] else "off"),toggle_release)
				native_action("open lobby",app.lobby.host)
			native_action("back",show_page.bind("host"))
		"lobby":
			if app.lobby.roster.is_empty():
				native_note("connecting…")
			else:
				native_note(app.rules.mode_name().to_lower()+"  ·  %d/%d players  ·  P%d" % [app.lobby.roster.size(),app.rules.capacity(),app.lobby.seat+1])
				if app.lobby.hosting and app.lobby.roster.size() >= 2:
					native_action("start match",app.lobby.begin)
				else:
					native_note("waiting for players" if app.lobby.hosting else "waiting for host")
			native_action("leave",app.lobby.leave)
	if notice != "":
		native_note(notice)
		notice = ""

func choose(kind):
	app.rules.settings[0] = kind
	show_page("rules")

func show_page(next):
	clear_rows()
	page = next
	if page != "":
		native_page()

func open_results(result):
	if page != "results":
		return
	for item in native_button.get_parent().get_children():
		if item is Control:
			home_visibility.append([item,item.visible])
			item.hide()
	native_note(result)
	native_action("back",close_results)

func close_results():
	app.lobby.leave()

func update_menu(dt):
	if is_instance_valid(native_button) and page in ["","play"]:
		native_button.visible = page == "play" or not is_instance_valid(app.native.game_mode_manager.current_scene)
		var text = "leave match" if page == "play" else "multiplayer"
		if native_button.label.text != text:
			native_button.label.text = text
	if page == "":
		scan_time -= dt
		if scan_time <= 0:
			scan_time = 0.25
			find_title()
