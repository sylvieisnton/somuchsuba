extends RefCounted

const SAVE = "user://somuchsuba-online.cfg"
var settings = [0,2,1,5,1,0]
var app

func _init(root):
	app = root

func load_rules():
	var cfg = ConfigFile.new()
	if cfg.load(SAVE) == OK:
		for i in range(2,6):
			settings[i] = clampi(int(cfg.get_value("rules",str(i),settings[i])),[0,0,0,1,1,0][i],[0,0,1,99,10,60][i])

func save_rules():
	var cfg = ConfigFile.new()
	for i in range(2,6):
		cfg.set_value("rules",str(i),settings[i])
	cfg.save(SAVE)

func mode_name():
	return "Competitive" if settings[0] else "Collaborative"

func capacity():
	return 4 if settings[0] else 8
