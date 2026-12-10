extends Control
## Escarmouche : choix de la carte, de l'armée et du niveau du bot, puis lancement.

const MAPS_DIR := "res://maps/campaign" # fichiers skirmish_*.json

var _maps: Array = [] # [{path, map, bots}]
var _map_i := 0
var _faction := "ruche"
var _level := "medium"
var _bots := 1
var _style := "normal"
var _style_btns := {}
var _count_btns: Array[Button] = []
var _map_btns: Array[Button] = []
var _fac_btns := {}
var _lvl_btns := {}
var _count_row: HFlowContainer
var _count_title: Control
var _preview: MapPreview
var _info: Label


func _ready() -> void:
	var saved: Dictionary = Save.data.settings.get("skirmish", {})
	_faction = str(saved.get("faction", _faction))
	_level = str(saved.get("level", _level))
	_style = str(saved.get("style", _style))
	_bots = int(saved.get("bots", 1))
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
	var left := Ui.panel(Vector2(360, 0))
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lscroll := ScrollContainer.new()
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(lscroll)
	var lv := Ui.vbox(8)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.add_child(lv)
	lv.add_child(Ui.title("CARTE", 20, Ui.CYAN))
	for i in _maps.size():
		var it: Dictionary = _maps[i]
		var b := Ui.button("%s  ·  %s" % [str(it.map.NAME).to_upper(), "1v1 à 1v%d" % it.bots if it.bots > 1 else "1v1"], false, Vector2(0, 46))
		b.add_theme_font_size_override("font_size", 15)
		b.toggle_mode = true
		b.pressed.connect(_pick_map.bind(i))
		lv.add_child(b)
		_map_btns.append(b)
	_preview = MapPreview.new()
	_preview.custom_minimum_size = Vector2(320, 150)
	lv.add_child(_preview)
	row.add_child(left)

	# Réglages
	var right := Ui.panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rscroll := ScrollContainer.new()
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(rscroll)
	var rv := Ui.vbox(10)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.add_child(rv)
	rv.add_child(Ui.title("ARMÉE DU BOT", 20, Ui.CYAN))
	var fr := _flow()
	for f in [["ruche", "LA RUCHE"], ["human", "HUMAINS"], ["random", "ALÉATOIRE"]]:
		var b := Ui.button(f[1], false, Vector2(165, 52))
		b.add_theme_font_size_override("font_size", 17)
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			_faction = f[0]
			_refresh())
		fr.add_child(b)
		_fac_btns[f[0]] = b
	rv.add_child(fr)
	rv.add_child(Ui.title("DIFFICULTÉ", 20, Ui.CYAN))
	var lr := _flow()
	for l in BotAI.LEVEL_ORDER:
		var b := Ui.button(BotAI.level_name(l).to_upper(), false, Vector2(132, 52))
		b.add_theme_font_size_override("font_size", 15)
		b.toggle_mode = true
		if l == "titan":
			b.add_theme_color_override("font_color", Ui.RED)
		b.pressed.connect(func() -> void:
			_level = l
			_refresh())
		lr.add_child(b)
		_lvl_btns[l] = b
	rv.add_child(lr)
	rv.add_child(Ui.title("STYLE DE JEU", 20, Ui.CYAN))
	var sr := _flow()
	for sid in BotAI.STYLE_ORDER + ["random"]:
		var b := Ui.button(("ALÉATOIRE" if sid == "random" else BotAI.style_name(sid).to_upper()), false, Vector2(132, 52))
		b.add_theme_font_size_override("font_size", 15)
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			_style = sid
			_refresh())
		sr.add_child(b)
		_style_btns[sid] = b
	rv.add_child(sr)
	_count_title = Ui.title("ADVERSAIRES", 20, Ui.CYAN)
	rv.add_child(_count_title)
	_count_row = _flow()
	for n in [1, 2, 3]:
		var b := Ui.button("1 CONTRE %d" % n, false, Vector2(132, 52))
		b.add_theme_font_size_override("font_size", 15)
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			_bots = n
			_refresh())
		_count_row.add_child(b)
		_count_btns.append(b)
	rv.add_child(_count_row)
	_info = Ui.label("", 16, Ui.MUTED)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(300, 0)
	rv.add_child(_info)
	row.add_child(right)
	# Bouton de lancement toujours visible, sous les deux panneaux.
	var go := Ui.button("LANCER LA PARTIE", true, Vector2(0, 60))
	go.add_theme_font_size_override("font_size", 24)
	go.pressed.connect(_launch)
	go.disabled = _maps.is_empty()
	root.add_child(go)
	_refresh()


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	return f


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
	for k in _style_btns:
		_style_btns[k].button_pressed = k == _style
	if _maps.is_empty():
		_info.text = "Aucune carte d'escarmouche trouvée."
		return
	var it: Dictionary = _maps[_map_i]
	_preview.grid = MapLoader.from_layout(it.map.LAYOUT)
	_preview.ground = it.map.GROUND
	_preview.queue_redraw()
	_bots = clampi(_bots, 1, int(it.bots))
	_count_row.visible = int(it.bots) > 1
	_count_title.visible = _count_row.visible
	for i in _count_btns.size():
		_count_btns[i].visible = i < int(it.bots)
		_count_btns[i].button_pressed = i + 1 == _bots
	var lv: Dictionary = BotAI.LEVELS[_level]
	var desc := {
		"easy": "Facile : il se développe lentement, pose quelques défenses et lance de petites attaques sans trop réfléchir.",
		"medium": "Moyen : il observe ton armée quand il la croise, adapte un peu ses unités, n'attaque que s'il pense gagner et se replie quand le combat tourne mal.",
		"hard": "Difficile : il voit toute ton armée, forme les unités qui la contrent, vise tes ouvriers et tes bâtiments isolés, concentre le feu et évite les combats perdus d'avance.",
		"titan": "Titanesque : le cerveau du niveau difficile avec une économie bien plus rapide et des armées énormes. Bonne chance.",
	}
	var fac := {"ruche": "La Ruche : des aliens façon Zerg (nuées rapides, cafards blindés, hydres, rôdeurs, mutas, ultras).",
			"human": "Humains : la même armée que toi (soldats, grenadiers, snipers, buggys, chars, mastodontes), casernes et tourelles.",
			"random": "Armée tirée au sort au début de la partie."}
	var sty := {"normal": "Équilibré : il se développe puis attaque par grosses vagues.",
			"offensive": "Offensif : beaucoup de casernes, des raids sur tes ouvriers dès 1 min 30 et une première attaque très tôt.",
			"defensive": "Défensif : sa base se hérisse de tourelles, il garde une garnison et attaque tard mais en force.",
			"random": "Style tiré au sort pour chaque bot."}
	var mul: float = BotAI.STYLES[_style].first_attack if BotAI.STYLES.has(_style) else 1.0
	_info.text = "%s %s\n\n%s\n\nPremière attaque vers %d min · %d ouvriers max · armée jusqu'à %d unités." % [
			fac[_faction], sty[_style], desc[_level], roundi(float(lv.first_attack) * mul / 60.0), int(lv.workers), int(lv.army_cap)]
	if _bots > 1:
		_info.text += "\n\nLes %d bots sont alliés entre eux. Bon courage !" % _bots


func _launch() -> void:
	var it: Dictionary = _maps[_map_i]
	var opts := {"map": str(it.path), "faction": _faction, "faction2": _faction, "level": _level,
			"style": _style, "bots": clampi(_bots, 1, int(it.bots))}
	Save.data.settings["skirmish"] = {"map": str(it.path), "faction": _faction, "level": _level, "style": _style, "bots": _bots}
	Save.save_data()
	Ui.play_skirmish(opts)
