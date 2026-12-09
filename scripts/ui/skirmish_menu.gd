extends Control
## Escarmouche : choix de la carte, de l'armée et du niveau du bot, puis lancement.

const MAPS_DIR := "res://maps/campaign" # fichiers skirmish_*.json

var _maps: Array = [] # [{path, map, bots}]
var _map_i := 0
var _faction := "ruche"
var _level := "medium"
var _two_bots := false
var _map_btns: Array[Button] = []
var _fac_btns := {}
var _lvl_btns := {}
var _two_row: HBoxContainer
var _two_btn: Button
var _preview: MapPreview
var _info: Label


func _ready() -> void:
	var saved: Dictionary = Save.data.settings.get("skirmish", {})
	_faction = str(saved.get("faction", _faction))
	_level = str(saved.get("level", _level))
	for f in Array(DirAccess.get_files_at(MAPS_DIR)):
		var fname := str(f).trim_suffix(".remap")
		if fname.begins_with("skirmish_") and fname.ends_with(".json"):
			var path := MAPS_DIR + "/" + fname
			var m := MapData.load_from(path)
			var n := m.entities.filter(func(e: Dictionary) -> bool: return str(e.get("kind", "")) == "bot_start").size()
			if n > 0:
				_maps.append({"path": path, "map": m, "bots": n})
	_maps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.path) < str(b.path))
	for i in _maps.size():
		if _maps[i].path == str(saved.get("map", "")):
			_map_i = i

	var root := Ui.screen_root(self)
	root.add_child(Ui.header("ESCARMOUCHE"))
	var row := Ui.hbox(22)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(row)

	# Cartes
	var left := Ui.panel(Vector2(420, 0))
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lv := Ui.vbox(10)
	left.add_child(lv)
	lv.add_child(Ui.title("CARTE", 20, Ui.CYAN))
	for i in _maps.size():
		var it: Dictionary = _maps[i]
		var b := Ui.button("%s   ·   %s" % [str(it.map.NAME).to_upper(), "2 bots" if it.bots > 1 else "1 contre 1"], false, Vector2(0, 54))
		b.add_theme_font_size_override("font_size", 17)
		b.toggle_mode = true
		b.pressed.connect(_pick_map.bind(i))
		lv.add_child(b)
		_map_btns.append(b)
	_preview = MapPreview.new()
	_preview.custom_minimum_size = Vector2(380, 200)
	lv.add_child(_preview)
	row.add_child(left)

	# Réglages
	var right := Ui.panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rv := Ui.vbox(14)
	right.add_child(rv)
	rv.add_child(Ui.title("ARMÉE DU BOT", 20, Ui.CYAN))
	var fr := Ui.hbox(10)
	for f in [["ruche", "LA RUCHE"], ["human", "HUMAINS"], ["random", "ALÉATOIRE"]]:
		var b := Ui.button(f[1], false, Vector2(190, 58))
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			_faction = f[0]
			_refresh())
		fr.add_child(b)
		_fac_btns[f[0]] = b
	rv.add_child(fr)
	rv.add_child(Ui.title("DIFFICULTÉ", 20, Ui.CYAN))
	var lr := Ui.hbox(10)
	for l in BotAI.LEVEL_ORDER:
		var b := Ui.button(BotAI.level_name(l).to_upper(), false, Vector2(150, 58))
		b.add_theme_font_size_override("font_size", 17)
		b.toggle_mode = true
		if l == "titan":
			b.add_theme_color_override("font_color", Ui.RED)
		b.pressed.connect(func() -> void:
			_level = l
			_refresh())
		lr.add_child(b)
		_lvl_btns[l] = b
	rv.add_child(lr)
	_two_row = Ui.hbox(10)
	_two_btn = Ui.button("", false, Vector2(380, 54))
	_two_btn.toggle_mode = true
	_two_btn.pressed.connect(func() -> void:
		_two_bots = not _two_bots
		_refresh())
	_two_row.add_child(_two_btn)
	rv.add_child(_two_row)
	_info = Ui.label("", 18, Ui.MUTED)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(_info)
	var go := Ui.button("LANCER LA PARTIE", true, Vector2(0, 72))
	go.add_theme_font_size_override("font_size", 26)
	go.pressed.connect(_launch)
	go.disabled = _maps.is_empty()
	rv.add_child(go)
	row.add_child(right)
	_refresh()


func _pick_map(i: int) -> void:
	_map_i = i
	_refresh()


func _refresh() -> void:
	for i in _map_btns.size():
		_map_btns[i].button_pressed = i == _map_i
	for k in _fac_btns:
		_fac_btns[k].button_pressed = k == _faction
	for k in _lvl_btns:
		_lvl_btns[k].button_pressed = k == _level
	if _maps.is_empty():
		_info.text = "Aucune carte d'escarmouche trouvée."
		return
	var it: Dictionary = _maps[_map_i]
	_preview.grid = MapLoader.from_layout(it.map.LAYOUT)
	_preview.ground = it.map.GROUND
	_preview.queue_redraw()
	_two_row.visible = int(it.bots) > 1
	_two_btn.button_pressed = _two_bots
	_two_btn.text = "ADVERSAIRES : 2 BOTS" if _two_bots else "ADVERSAIRES : 1 BOT"
	var lv: Dictionary = BotAI.LEVELS[_level]
	var desc := {
		"easy": "Le bot se développe lentement et attaque tard avec de petits groupes. Idéal pour découvrir le mode.",
		"medium": "Un adversaire équilibré : il défend sa base et lance des attaques de plus en plus grosses.",
		"hard": "Économie rapide, base bien défendue, premières attaques vers 4 minutes.",
		"titan": "Le bot récolte beaucoup plus vite que toi et attaque très tôt avec des armées énormes. Bonne chance.",
	}
	var fac := {"ruche": "La Ruche : des nuées d'aliens bon marché, des nids et des épines défensives.",
			"human": "Humains : la même armée que toi (soldats, grenadiers, buggys, chars), casernes et tourelles.",
			"random": "Armée tirée au sort au début de la partie."}
	_info.text = "%s\n\n%s\n\nPremière attaque vers %d min · %d ouvriers max · armée jusqu'à %d unités." % [
			fac[_faction], desc[_level], roundi(float(lv.first_attack) / 60.0), int(lv.workers), int(lv.army_cap)]
	if _two_row.visible and not _two_bots:
		_info.text += "\n\nSur cette carte 2v2, tu peux affronter un seul bot ou les deux (en coop, chaque joueur a sa base)."


func _launch() -> void:
	var it: Dictionary = _maps[_map_i]
	var opts := {"map": str(it.path), "faction": _faction, "faction2": _faction, "level": _level,
			"two_bots": _two_bots and int(it.bots) > 1}
	Save.data.settings["skirmish"] = {"map": str(it.path), "faction": _faction, "level": _level}
	Save.save_data()
	Ui.play_skirmish(opts)
