extends Node2D
## Écran de jeu : relie la simulation (GameWorld) à l'affichage, aux contrôles et au HUD.

const TILE := MapView.TILE

var world: GameWorld
var level: Dictionary
var map_script: Variant
var selected: Array[Worker] = [] # ouvriers sélectionnés
var sel_units: Array[Unit] = [] # unités de combat sélectionnées
var focused_site: BuildSite = null # bâtiment sélectionné (le premier du groupe)
var sel_sites: Array[BuildSite] = [] # bâtiments sélectionnés (double touche = tous ceux du même type)
var _last_tap_ms := -1000
var _last_tap_key := ""
var sel_base := false # base sélectionnée
var build_kind := "" # "" = pas en mode construction ; "orbital" = ciblage du pouvoir
var speed := 1
var test_panel: TestPanel
var paused := false
var survival := false
var new_record := false
var tutorial: Tutorial = null
var coop := false
var _snapshot_timer := 0.0
var _ended := false
var _granted_waves := 0
var _granted_kills := 0
var _granted_stats := {}
var _last_wave := 0

@onready var map_view: MapView = $MapView
@onready var units_view: UnitsView = $UnitsView
@onready var camera: CameraController = $Camera
@onready var hud: GameHud = GameHud.new()


func _ready() -> void:
	if not Ui.skirmish.is_empty():
		# Escarmouche : identifiant -1 (pas d'étoiles ni de niveau suivant).
		map_script = MapData.load_from(str(Ui.skirmish.map))
		level = {"id": -1, "waves": 0, "difficulty": 1.0, "interval": Balance.WAVE_INTERVAL}
	elif Ui.custom_map != null:
		map_script = Ui.custom_map
		level = {"id": 0, "waves": map_script.waves, "difficulty": map_script.difficulty, "interval": map_script.interval}
	else:
		level = Content.level(Ui.current_level)
		map_script = MapData.load_from(level.map)
	survival = Ui.survival
	coop = Net.online
	world = GameWorld.new(MapLoader.from_layout(map_script.LAYOUT), _build_config())
	if coop:
		if Net.is_host:
			world.record_net_events = true
			Net.command_received.connect(_on_remote_command)
		else:
			world.workers.clear() # le client reçoit tout de l'hôte
			Net.snapshot_received.connect(func(snap: Dictionary) -> void: NetSync.apply(world, snap))
			Net.command_refused.connect(func(reason: String) -> void: hud.flash(reason, Ui.RED))
		Net.partner_left.connect(func() -> void: Ui.toast("Ton partenaire s'est déconnecté — tu continues seul", Ui.RED))
		Net.disconnected.connect(func() -> void:
			Ui.toast("Connexion à l'hôte perdue", Ui.RED)
			Ui.goto("menu"))
	if survival:
		world.waves.infinite = true
	map_view.setup(world.grid, map_script.GROUND)
	units_view.world = world
	units_view.skin_tint = Content.skin(Save.data.skin).tint

	camera.set_bounds(Rect2(Vector2.ZERO, Vector2(world.grid.width, world.grid.height) * TILE).grow(TILE))
	camera.center_on(world.base_center() * TILE)
	camera.is_over_ui = func(p: Vector2) -> bool: return hud.is_over_ui(p)
	camera.tapped.connect(_on_tapped)
	camera.selection_updated.connect(_on_selection_updated)
	camera.selection_ended.connect(_on_selection_ended)
	camera.selection_cancelled.connect(func() -> void:
		units_view.selection_rect = Rect2()
		_chain_cells.clear()
		_chain_count = 0
		_chain_warned = false)

	$HUD.add_child(hud)
	hud.setup(self)
	units_view.shake.connect(camera.add_shake)
	units_view.base_hit.connect(hud.flash_damage)
	units_view.scenario_event.connect(hud.on_scenario_event)
	if Ui.testing and level.id == 0:
		test_panel = TestPanel.new(self)
		$HUD.add_child(test_panel)
		test_panel.position = Vector2(14, 150)
		# Fermé au départ pour ne pas cacher le briefing ; F2 ou le bouton l'ouvre (état gardé entre deux tests).
		test_panel.visible = bool(EditorPrefs.get_v("test_panel_open", false))
		test_panel.visibility_changed.connect(func() -> void: EditorPrefs.set_v("test_panel_open", test_panel.visible))
		var tb := EditorUi.button("TEST  F2", "Outils de test de la mission")
		tb.theme = EditorUi.theme()
		tb.position = Vector2(14, 112)
		tb.pressed.connect(func() -> void: test_panel.visible = not test_panel.visible)
		$HUD.add_child(tb)
	if Ui.testing and int(Ui.test_opts.get("speed", 1)) > 1:
		speed = int(Ui.test_opts.speed)
	var skip_brief: bool = Ui.testing and bool(Ui.test_opts.get("skip_briefing", false))
	if (world.mission.type != "waves" or str(world.mission.data.get("briefing", "")) != "") and not skip_brief:
		if not coop:
			var brief := str(world.mission.data.get("briefing", ""))
			if not world.bots.is_empty():
				var foes := world.bots.map(func(b: BotAI) -> String: return BotAI.faction_name(b.faction))
				var styles := world.bots.map(func(b: BotAI) -> String: return BotAI.style_name(b.style).to_lower())
				brief += "\n\nAdversaire%s : %s — niveau %s, style %s." % ["s" if foes.size() > 1 else "", ", ".join(foes),
						BotAI.level_name(world.bots[0].level), ", ".join(styles)]
			hud.show_briefing(map_script.NAME, Mission.TYPE_NAMES[world.mission.type], brief, world.scenario.brief_text())
	if level.id == 1 and not survival and not coop and not Save.data.get("tutorial_done", false):
		tutorial = Tutorial.new()
		tutorial.theme = Ui.theme
		$HUD.add_child(tutorial)
		tutorial.setup(self)


## Bonus de technos et augments appliqués à la partie.
func _build_config() -> Dictionary:
	var cfg := {
		"waves": level.waves,
		"difficulty": 1.0 if Ui.survival else level.difficulty,
		"wave_interval": level.get("interval", Balance.WAVE_INTERVAL),
		"start_metal": Balance.START_METAL + int(Content.tech("reserves").value) * Save.tech_level("reserves"),
		"start_workers": Balance.START_WORKERS,
		"base_hp": roundi(Balance.BASE_HP * (1.0 + Content.tech("hull").value * Save.tech_level("hull"))),
		"damage_mult": 1.0 + Content.tech("ammo").value * Save.tech_level("ammo"),
		"worker_speed_mult": 1.0 + Content.tech("logistics").value * Save.tech_level("logistics"),
		"carry_bonus": Save.tech_level("logistics"),
		"orbital": Save.tech_level("orbital") > 0,
		"laser": Save.owns("tower_laser"),
		"objectives": [] if survival else map_script.objectives,
		"coop": Net.online,
		"local_faction": "p2" if Net.is_client() else "p1",
		"mission": {} if survival else map_script.mission,
		"entities": [] if survival else map_script.entities,
		"scenario": {} if survival else map_script.scenario,
		"wave_plan": {} if survival else map_script.wave_plan,
		"factions": {} if survival else map_script.factions,
		"skirmish": Ui.skirmish,
	}
	# Paramètres de la mission (éditeur) : remplacent les valeurs de base, les technos s'ajoutent.
	var p: Dictionary = {} if survival else map_script.mission.get("params", {})
	if p.has("metal"):
		cfg.start_metal += int(p.metal) - Balance.START_METAL
	if p.has("essence"):
		cfg.start_essence = int(p.essence)
	if p.has("workers"):
		cfg.start_workers = int(p.workers)
	if p.has("base_hp"):
		cfg.base_hp = roundi(cfg.base_hp * float(p.base_hp) / Balance.BASE_HP)
	if Ui.testing and not Ui.test_opts.is_empty() and not coop:
		var t: Dictionary = Ui.test_opts
		cfg["test"] = t
		if int(t.get("metal", -1)) >= 0:
			cfg.start_metal = int(t.metal)
		if int(t.get("essence", -1)) >= 0:
			cfg.start_essence = int(t.essence)
	var used: Array[String] = []
	if Net.is_client():
		return cfg # en coop, c'est la partie de l'hôte (ses technos et augments) qui compte
	if Save.augment_count("starter_kit") > 0:
		cfg.start_metal += 150
		used.append("starter_kit")
	if Save.augment_count("extra_workers") > 0:
		cfg.start_workers += 2
		used.append("extra_workers")
	if Save.augment_count("shield") > 0:
		cfg.base_hp += 300
		used.append("shield")
	for id in used:
		Save.change_augment(id, -1)
	if not used.is_empty():
		Ui.toast.call_deferred("%d augment(s) activé(s)" % used.size(), Ui.GREEN)
	return cfg


func _process(delta: float) -> void:
	if world.depleted.size() != _depleted_seen:
		_depleted_seen = world.depleted.size()
		map_view.queue_redraw()
		hud.console.minimap.setup(self)
		hud.flash("Un gisement est épuisé", Ui.GOLD)
	if Net.is_client():
		NetSync.interpolate(world, delta)
	elif not paused or coop:
		for i in speed:
			world.tick(delta)
		if coop:
			_snapshot_timer -= delta
			if _snapshot_timer <= 0.0:
				_snapshot_timer = 0.1
				Net.send_snapshot(NetSync.snapshot(world))
	if focused_site != null and sel_sites.any(func(x: BuildSite) -> bool: return not x.alive):
		var alive := sel_sites.filter(func(x: BuildSite) -> bool: return x.alive)
		if alive.is_empty():
			_clear_selection()
		else:
			select_sites(alive)
	if selected.any(func(w: Worker) -> bool: return not w.alive) or sel_units.any(func(u: Unit) -> bool: return not u.alive):
		_set_selection(selected.filter(func(w: Worker) -> bool: return w.alive), sel_units.filter(func(u: Unit) -> bool: return u.alive))
	_update_rally_display()
	if world.waves.wave != _last_wave:
		_last_wave = world.waves.wave
		Sfx.play("wave", -2.0, 1.0)
		Sfx.vibrate(60)
		if WaveManager.is_boss_wave(_last_wave):
			hud.flash("ALERTE : BOSS EN APPROCHE", Ui.RED)
			Sfx.vibrate(150)
		else:
			hud.flash("VAGUE %d EN APPROCHE" % _last_wave, Ui.RED)
	if world.state != GameWorld.State.PLAYING and not _ended:
		_ended = true
		hud.show_end(world.state == GameWorld.State.WON)


# --- Sélection ------------------------------------------------------------------------
# Modèle façon StarCraft : on sélectionne soit la base, soit un bâtiment, soit des ouvriers/unités.
# La grille d'actions en bas à droite dépend de la sélection.

func selection_kind() -> String:
	if sel_base:
		return "base"
	if focused_site != null:
		return "site"
	if not selected.is_empty() or not sel_units.is_empty():
		return "mobile"
	return "none"


## Clé qui change quand le contenu de la sélection change (pour reconstruire la console).
func selection_key() -> String:
	match selection_kind():
		"base":
			return "base"
		"site":
			return "site%d-%s-%d-%d" % [focused_site.id, focused_site.built, focused_site.level, sel_sites.size()]
		"mobile":
			return "mob" + ",".join(selected.map(func(w: Worker) -> String: return "w%d" % w.id)) \
					+ ",".join(sel_units.map(func(u: Unit) -> String: return "u%d" % u.id))
	return "none"


## Identifiant du producteur sélectionné (base ou caserne/usine terminée), sinon 0.
func selected_producer_id() -> int:
	if sel_base:
		return GameWorld.BASE_ID
	if focused_site != null and focused_site.built and focused_site.is_producer():
		return focused_site.id
	return 0


func select_base() -> void:
	_clear_selection()
	sel_base = true
	units_view.sel_base = true


func focus_site(s: BuildSite) -> void:
	select_sites([s])


func select_sites(list: Array) -> void:
	_clear_selection()
	sel_sites.assign(list)
	focused_site = sel_sites[0]
	units_view.focused_site = focused_site
	units_view.sel_sites = sel_sites


## Double touche : tout ce qui est du même type que l'objet touché.
func _select_same_type(key: String) -> void:
	var parts := key.split(":")
	match parts[0]:
		"u":
			_set_selection([], world.units.filter(func(x: Unit) -> bool: return x.alive and x.controllable() and x.type == parts[1]))
		"w":
			_set_selection(world.workers.filter(func(x: Worker) -> bool: return x.alive))
		"s":
			var same := world.sites.filter(func(x: BuildSite) -> bool: return x.alive and x.built and x.kind == parts[1])
			if not same.is_empty():
				select_sites(same)
	var n := selected.size() + sel_units.size() + sel_sites.size()
	if n > 1:
		hud.flash("%d sélectionnés" % n, Ui.CYAN)


## Renvoie true si ce toucher est le second d'une double touche sur le même type.
func _double_tap(key: String) -> bool:
	var now := Time.get_ticks_msec()
	var dbl := key == _last_tap_key and now - _last_tap_ms < 350
	_last_tap_key = "" if dbl else key
	_last_tap_ms = now
	if dbl:
		_select_same_type(key)
	return dbl


func _set_selection(ws: Array, us: Array = []) -> void:
	_clear_selection()
	selected.assign(ws)
	sel_units.assign(us)
	units_view.selected = selected
	units_view.sel_units = sel_units
	build_menu = ""


func _clear_selection() -> void:
	amove_mode = false
	selected.clear()
	sel_units.clear()
	focused_site = null
	sel_sites.clear()
	sel_base = false
	units_view.focused_site = null
	units_view.sel_sites = sel_sites
	units_view.sel_base = false
	units_view.selected = selected
	units_view.sel_units = sel_units
	map_view.set_selected(Vector2i(-1, -1))
	if build_kind != "" and build_kind != "orbital":
		set_build_kind("")
	rally_mode = false
	_sell_armed = -1
	build_menu = ""


## Bouton « ARMÉE » : sélectionne toutes les unités de combat.
func select_army() -> void:
	var army: Array = world.units.filter(func(x: Unit) -> bool: return x.alive and x.controllable())
	if army.is_empty():
		hud.flash("Aucune unité de combat : forme-en à la caserne ou à l'usine", Ui.MUTED)
		return
	_set_selection([], army)
	var c := Vector2.ZERO
	for x: Unit in army:
		c += x.pos
	camera.center_on(c / army.size() * TILE)
	Sfx.play("click", -6.0)


var _depleted_seen := 0
var _idle_index := 0


## Bouton « ouvriers inactifs » : sélectionne tous les inactifs. La caméra se centre sur l'un
## d'eux ; chaque nouvelle touche passe au suivant (la sélection reste sur tout le groupe).
func select_idle_worker() -> void:
	var idle := world.idle_workers()
	if idle.is_empty():
		hud.flash("Aucun ouvrier inactif", Ui.MUTED)
		return
	_idle_index = (_idle_index + 1) % idle.size()
	_set_selection(idle)
	camera.center_on(idle[_idle_index].pos * TILE)
	var pl := "s" if idle.size() > 1 else ""
	hud.flash("%d ouvrier%s inactif%s sélectionné%s" % [idle.size(), pl, pl, pl], Ui.GOLD)
	Sfx.play("click", -6.0)


var _sell_armed := -1
var _sell_armed_until := 0
var rally_mode := false


## Vente en deux temps : 1re touche = demande de confirmation (3 s), 2e touche = vente.
func _ask_sell(s: BuildSite) -> void:
	if world.mission.defend_ids.has(s.id):
		hud.flash("Bâtiment de mission : impossible de le vendre", Ui.RED)
		return
	if _sell_armed == s.id and Time.get_ticks_msec() < _sell_armed_until:
		_sell_armed = -1
		sell_focused()
	else:
		_sell_armed = s.id
		_sell_armed_until = Time.get_ticks_msec() + 3000
		hud.flash("Touche CONFIRMER pour vendre (+%d métal)" % s.sell_value().metal, Ui.GOLD)
		Sfx.play("click", -6.0)


## Bouton ⚑ sous la file de production : la prochaine touche sur la carte place le ralliement.
func toggle_rally_mode() -> void:
	rally_mode = not rally_mode
	if rally_mode:
		hud.flash("Touche la carte ou un minerai pour placer le ralliement", Ui.GREEN)


func deselect() -> void:
	_clear_selection()
	Sfx.play("click", -8.0)


## Échap (PC) ou retour Android : annule le placement / désélectionne.
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2 and test_panel != null:
		test_panel.visible = not test_panel.visible
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if build_kind != "" or selection_kind() != "none":
			set_build_kind("")
			deselect()
			get_viewport().set_input_as_handled()


# --- Contrôles --------------------------------------------------------------------

func _on_tapped(world_px: Vector2) -> void:
	if paused:
		return
	var p := world_px / TILE
	var c := Vector2i(p.floor())

	if build_kind == "orbital":
		if issue({"t": "orbital", "p": p}) == "":
			set_build_kind("")
		return
	if build_kind != "":
		_try_place(c)
		return

	# 1. Toucher un de mes ouvriers ou une de mes unités : il remplace la sélection.
	#    Toucher à nouveau ce qui est déjà sélectionné seul : on désélectionne.
	var u := world.unit_at(p, 0.4)
	if u != null and _double_tap("u:" + u.type):
		return
	if u != null:
		if sel_units.size() == 1 and sel_units[0] == u and selected.is_empty():
			deselect()
		else:
			_set_selection([], [u])
		return
	var w := world.worker_at(p)
	if w != null and _double_tap("w:"):
		return
	if w != null:
		if selected.size() == 1 and selected[0] == w and sel_units.is_empty():
			deselect()
		else:
			_set_selection([w])
		return

	var site := world.site_at(c)
	var on_base := world.is_base_cell(c)
	var kind := selection_kind()
	if site != null and site.built and not rally_mode and _double_tap("s:" + site.kind):
		return
	if site == null:
		_last_tap_key = ""

	# 2. Producteur sélectionné : toucher la carte place le point de ralliement.
	var pid := selected_producer_id()
	if rally_mode and pid != 0:
		if site == null and not on_base and world.grid.is_inside(c):
			for x in ([pid] if sel_base else sel_sites.filter(func(y: BuildSite) -> bool: return y.is_producer()).map(func(y: BuildSite) -> int: return y.id)):
				issue({"t": "rally", "p": x, "c": c})
			Sfx.play("click", -4.0)
			hud.flash("Point de ralliement placé", Ui.GREEN)
			rally_mode = false
		else:
			hud.flash("Choisis une case libre ou un minerai", Ui.RED)
		return

	# 3. Ouvriers / unités sélectionnés : donner un ordre.
	#    Des unités de combat (sans ouvrier) qui touchent un bâtiment ou la base : on sélectionne ce bâtiment.
	if kind == "mobile":
		if selected.is_empty() and (site != null or on_base):
			if on_base:
				select_base()
			else:
				focus_site(site)
			return
		_order_selection(p, c, site, on_base)
		return

	# 4. Sinon : sélectionner la base ou le bâtiment touché.
	if on_base:
		if sel_base:
			deselect()
		else:
			select_base()
	elif site != null:
		if site == focused_site and sel_sites.size() == 1:
			deselect()
		else:
			focus_site(site)
	else:
		_clear_selection()
		if world.grid.is_inside(c):
			hud.show_info(GameGrid.CELL_NAMES[world.grid.get_cell(c)])


func _order_selection(p: Vector2, c: Vector2i, site: BuildSite, on_base: bool) -> void:
	var wids := Commands.ids(selected)
	var uids := sel_units.map(func(x: Unit) -> int: return x.id)
	var enemy := world.enemy_at(p)
	if amove_mode and not uids.is_empty():
		# Attaque-déplacement armé : la prochaine touche donne la destination.
		amove_mode = false
		if enemy != null:
			issue({"t": "unit_attack", "u": uids, "e": enemy.id})
		elif world.grid.is_inside(c):
			issue({"t": "unit_amove", "u": uids, "c": c})
			units_view.move_marker(p, true)
		hud.flash("Attaque-déplacement !", Ui.RED)
		Sfx.play("click", -4.0)
		return
	if enemy != null and not uids.is_empty():
		issue({"t": "unit_attack", "u": uids, "e": enemy.id})
		if not wids.is_empty():
			issue({"t": "move", "w": wids, "c": c})
		hud.flash("Attaque !", Ui.RED)
		return
	if not uids.is_empty():
		issue({"t": "unit_move", "u": uids, "c": c})
		units_view.move_marker(p)
	if wids.is_empty():
		return
	if site != null:
		if not site.built:
			issue({"t": "build", "w": wids, "s": site.id})
		elif Balance.REPAIR_ENABLED and site.hp < site.max_hp:
			issue({"t": "repair", "w": wids, "s": site.id})
			hud.flash("Réparation en cours", Ui.GREEN)
		else:
			focus_site(site) # rien à faire dessus : on passe à la sélection du bâtiment
		return
	if on_base:
		if Balance.REPAIR_ENABLED and world.base_hp < world.max_base_hp:
			issue({"t": "repair_base", "w": wids})
			hud.flash("Réparation de la base", Ui.GREEN)
		else:
			select_base()
		return
	match world.grid.get_cell(c):
		GameGrid.Cell.METAL, GameGrid.Cell.ESSENCE:
			issue({"t": "harvest", "w": wids, "c": c})
		_:
			issue({"t": "move", "w": wids, "c": c})


func _try_place(c: Vector2i) -> void:
	var reason := world.can_place(build_kind, c)
	if reason != "":
		hud.flash(reason, Ui.RED)
		return
	issue({"t": "place", "k": build_kind, "c": c, "w": Commands.ids(selected)})
	set_build_kind("")


## Construction à la chaîne : en mode placement, glisser le doigt pose un bâtiment
## à chaque pas (taille du bâtiment) le long de la ligne tracée.
var _chain_cells := {}
var _chain_count := 0
var _chain_warned := false


func _chain_build(a: Vector2, b: Vector2) -> void:
	var size := int(Content.building(build_kind).get("size", 1))
	var start := Vector2i((a / TILE).floor())
	var end := Vector2i((b / TILE).floor())
	var d := end - start
	# On suit l'axe principal du geste (ligne droite horizontale ou verticale).
	var step := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	var n := (absi(d.x) if step.x != 0 else absi(d.y)) / size
	for i in n + 1:
		var c := start + step * size * i
		if _chain_cells.has(c):
			continue
		_chain_cells[c] = true
		if world.can_place(build_kind, c) != "":
			continue
		var cost := Content.building(build_kind)
		if world.metal < cost.metal or world.essence < cost.essence:
			if not _chain_warned:
				hud.flash("Plus assez de ressources pour continuer la chaîne", Ui.RED)
				_chain_warned = true
			return
		# Les ouvriers sélectionnés prennent le premier chantier, puis enchaînent les suivants.
		issue({"t": "place", "k": build_kind, "c": c, "w": Commands.ids(selected) if _chain_count == 0 else []})
		_chain_count += 1


## Cadre de sélection : dès qu'il est vraiment tracé, l'ancienne sélection disparaît.
func _on_selection_updated(a: Vector2, b: Vector2) -> void:
	if build_kind != "" and build_kind != "orbital":
		_chain_build(a, b)
		return
	units_view.selection_rect = Rect2(a, b - a).abs()
	var r := Rect2(a / TILE, (b - a) / TILE).abs()
	if (r.size.x >= 0.9 or r.size.y >= 0.9) and selection_kind() != "none":
		_clear_selection()


func _on_selection_ended(a: Vector2, b: Vector2) -> void:
	units_view.selection_rect = Rect2()
	if build_kind != "" and build_kind != "orbital":
		if _chain_count == 0:
			_on_tapped(b) # simple toucher : un seul bâtiment
		else:
			hud.flash("%d × %s en construction" % [_chain_count, Content.building(build_kind).name], Ui.GREEN)
			set_build_kind("")
		_chain_cells.clear()
		_chain_count = 0
		_chain_warned = false
		return
	var r := Rect2(a / TILE, (b - a) / TILE).abs()
	# Petit glissé du doigt : c'est un toucher, pas un cadre (sinon on perd la sélection).
	if r.size.x < 0.9 and r.size.y < 0.9:
		_on_tapped(b)
		return
	var us := world.units_in_rect(r)
	var ws := world.workers_in_rect(r)
	if us.is_empty() and ws.is_empty():
		_clear_selection() # cadre vide : plus rien de sélectionné
		return
	# Comme dans StarCraft : s'il y a des unités de combat dans le cadre, on ne prend qu'elles.
	if not us.is_empty():
		_set_selection([], us)
	else:
		_set_selection(ws)


func set_build_kind(kind: String) -> void:
	build_kind = kind
	units_view.show_ranges = kind in Content.TOWERS
	if kind == "orbital":
		hud.flash("Touche la zone à frapper", Ui.CYAN)
	elif kind != "":
		var size := int(Content.building(kind).get("size", 1))
		hud.flash("Touche %s pour construire : %s" % ["l'emplacement (2x2, coin haut-gauche)" if size > 1 else "une case libre", Content.building(kind).name], Ui.CYAN)


# --- Grille d'actions ----------------------------------------------------------------

static func _cost_text(metal: int, essence: int) -> String:
	var parts: Array[String] = []
	if metal > 0:
		parts.append("%dM" % metal)
	if essence > 0:
		parts.append("%dE" % essence)
	return " ".join(parts)


func _affordable(metal: int, essence: int) -> bool:
	return world.metal >= metal and world.essence >= essence


func card_actions() -> Array:
	var out: Array = []
	match selection_kind():
		"base":
			for t in Content.BASE_PRODUCES:
				out.append(_unit_action(GameWorld.BASE_ID, t))
			if world.orbital_unlocked():
				var ready := world.orbital_ready()
				out.append({"id": "orbital", "icon": "orbital", "label": "ORBITALE",
						"cost": "PRÊTE" if ready else "%d s" % ceili(world.orbital_cooldown),
						"cost_color": Ui.GREEN if ready else Ui.MUTED, "enabled": ready, "active": build_kind == "orbital",
						"call": func() -> void:
							if world.orbital_ready():
								set_build_kind("" if build_kind == "orbital" else "orbital")
							else:
								hud.flash("Frappe orbitale en recharge", Ui.RED)})
		"site":
			var s := focused_site
			if not s.built:
				out.append({"id": "cancel_site", "icon": "#✕", "label": "ANNULER", "cost": "+%dM" % s.sell_value().metal,
						"call": sell_focused})
			else:
				if s.is_producer():
					for t in Content.PRODUCTION[s.kind].produces:
						out.append(_unit_action(_best_producer(t), t))
					for rid in Content.PRODUCTION[s.kind].get("researches", []):
						out.append(_research_action(s, rid))
				if s.is_tower() and s.level < BuildSite.MAX_LEVEL:
					var uc := s.upgrade_cost()
					out.append({"id": "upgrade", "icon": "#▲", "label": "AMÉLIORER" if sel_sites.size() == 1 else "AMÉL. ×%d" % sel_sites.size(),
							"cost": _cost_text(uc.metal, uc.essence),
							"enabled": sel_sites.any(func(x: BuildSite) -> bool: return world.can_upgrade(x) == ""), "call": upgrade_focused})
				elif s.is_tower():
					out.append({"id": "upgrade", "icon": "#★", "label": "NIVEAU", "cost": "MAX", "cost_color": Ui.GOLD,
							"call": func() -> void: hud.flash("Tourelle déjà au niveau maximum", Ui.GOLD)})
				if Balance.REPAIR_ENABLED and sel_sites.any(func(x: BuildSite) -> bool: return x.hp < x.max_hp):
					out.append({"id": "repair", "icon": Sprites.SITE, "label": "RÉPARER", "call": repair_focused})
				if s.kind == "hq":
					return out.slice(0, Console.CARD_COLS * Console.CARD_ROWS)
				var armed := _sell_armed == s.id and Time.get_ticks_msec() < _sell_armed_until
				var refund := 0
				for x: BuildSite in sel_sites:
					refund += int(x.sell_value().metal)
				out.append({"id": "sell", "icon": "#?" if armed else "#$",
						"label": ("CONFIRMER" if armed else "VENDRE") + ("" if sel_sites.size() == 1 else " ×%d" % sel_sites.size()),
						"cost": "+%dM" % refund, "cost_color": Ui.GOLD, "active": armed,
						"call": func() -> void: _ask_sell(s)})
		"mobile":
			if not selected.is_empty():
				if build_menu == "":
					out.append({"id": "towers", "icon": Sprites.TOWER_LOOK.gun.turret, "label": "TOURELLES", "cost": "%d" % _tower_list().size(),
							"cost_color": Ui.CYAN, "call": func() -> void: build_menu = "towers"})
					out.append({"id": "buildings", "icon": "pop", "label": "BÂTIMENTS", "cost": "%d" % Content.BUILDING_ORDER.size(),
							"cost_color": Ui.CYAN, "call": func() -> void: build_menu = "buildings"})
					var all_auto := selected.all(func(x: Worker) -> bool: return x.auto_repair)
					if Balance.REPAIR_ENABLED:
						out.append({"id": "auto_repair", "icon": Sprites.SITE, "label": "AUTO-RÉPAR.",
								"cost": "ACTIVE" if all_auto else "INACTIVE", "cost_color": Ui.GREEN if all_auto else Ui.MUTED,
								"active": all_auto,
								"call": func() -> void:
									issue({"t": "auto_repair", "w": Commands.ids(selected), "on": not all_auto})
									hud.flash("Réparation automatique %s" % ("désactivée" if all_auto else "activée"), Ui.GREEN)})
				else:
					out.append({"id": "back", "icon": "#‹", "label": "RETOUR",
							"call": func() -> void:
								build_menu = ""
								set_build_kind("")})
					for kind in (_tower_list() if build_menu == "towers" else Content.BUILDING_ORDER):
						out.append(_build_action(kind))
					return out.slice(0, Console.CARD_COLS * Console.CARD_ROWS)
			# Pouvoirs des unités sélectionnées (un bouton par pouvoir présent).
			var seen := {}
			for u: Unit in sel_units:
				var ab := u.ability()
				var passive: String = u.stats().get("passive", "")
				if ab != "" and not seen.has(ab):
					seen[ab] = true
					out.append(_ability_action(ab))
				elif passive != "" and not seen.has(passive):
					seen[passive] = true
					out.append({"id": passive, "icon": "#✦", "label": "CRITIQUE", "cost": "PASSIF", "cost_color": Ui.GOLD,
							"call": func() -> void: hud.flash("Passif : le premier tir sur chaque cible est critique (x3)", Ui.GOLD)})
			var movers := sel_units.filter(func(x: Unit) -> bool: return not x.sieged and x.stats().get("speed", 0.0) > 0.0)
			if not movers.is_empty():
				out.append({"id": "amove", "icon": "#⚔", "label": "ATTAQUER", "active": amove_mode,
						"cost": "CHOISIS" if amove_mode else "", "cost_color": Ui.RED,
						"call": func() -> void:
							amove_mode = not amove_mode
							Sfx.play("click", -6.0)
							if amove_mode:
								hud.flash("Touche la destination : les unités attaqueront tout ce qu'elles croisent", Ui.RED)})
			if not sel_units.is_empty():
				var holding := sel_units.all(func(x: Unit) -> bool: return x.order == Unit.Order.HOLD)
				out.append({"id": "hold", "icon": "#◉", "label": "TENIR", "active": holding,
						"cost": "POSTÉ" if holding else "", "cost_color": Ui.GOLD,
						"call": func() -> void:
							issue({"t": "hold", "u": sel_units.map(func(x: Unit) -> int: return x.id)})
							hud.flash("Position tenue : les unités ne bougent plus et tirent sur ce qui passe à portée", Ui.GOLD)})
			if out.size() < Console.CARD_COLS * Console.CARD_ROWS:
				out.append({"id": "stop", "icon": "#■", "label": "STOP",
						"call": func() -> void:
							issue({"t": "stop", "u": sel_units.map(func(x: Unit) -> int: return x.id), "w": Commands.ids(selected)})})
	return out.slice(0, Console.CARD_COLS * Console.CARD_ROWS)


var amove_mode := false # bouton ATTAQUER armé : la prochaine touche au sol = attaque-déplacement
var build_menu := "" # menu de l'ouvrier : "", "towers" ou "buildings"


func _tower_list() -> Array[String]:
	var out: Array[String] = []
	for k in Content.TOWER_ORDER:
		if k != "laser" or world.laser_unlocked:
			out.append(k)
	return out


func _build_action(kind: String) -> Dictionary:
	var b := Content.building(kind)
	var icon: Variant = "pop"
	var tint := Color(1, 1, 1)
	if Content.is_tower(kind):
		icon = Sprites.TOWER_LOOK[kind].turret
		tint = Sprites.TOWER_LOOK[kind].tint
	elif kind == "house":
		icon = Sprites.W_HOUSE
	elif Sprites.PRODUCER_LOOK.has(kind):
		icon = Sprites.PRODUCER_LOOK[kind][0]
		tint = Sprites.PRODUCER_LOOK[kind][1]
	return {"id": kind, "icon": icon, "tint": tint, "tip": Console.build_tip(kind),
			"label": str(b.name).to_upper(), "cost": _cost_text(b.metal, b.essence),
			"enabled": _affordable(b.metal, b.essence), "active": build_kind == kind,
			"call": func() -> void:
				set_build_kind("" if build_kind == kind else kind)
				if build_kind != "":
					hud.flash(str(b.desc), Ui.MUTED)}


func _ability_action(ab: String) -> Dictionary:
	var d: Dictionary = Content.ABILITIES[ab]
	var us := sel_units.filter(func(x: Unit) -> bool: return x.ability() == ab)
	var ready := us.filter(func(x: Unit) -> bool: return x.ability_cd <= 0.0)
	var cd := 999.0
	for x: Unit in us:
		cd = minf(cd, x.ability_cd)
	var active := false
	if d.get("toggle", false):
		active = us.any(func(x: Unit) -> bool: return x.sieged)
	else:
		active = us.any(func(x: Unit) -> bool: return x.buff_time > 0.0)
	var icon: String = {"stim": "#⚡", "charge": "#»", "nitro": "#➤", "bastion": "#⛨", "nanoheal": "#✚", "siege": "#⊕", "salvo": "#≋"}.get(ab, "#★")
	return {"id": ab, "icon": icon, "label": d.short, "active": active,
			"tip": {"title": str(d.name).to_upper(), "cost": "recharge %d s" % int(d.cd), "desc": str(d.desc) + "."},
			"cost": "PRÊT" if not ready.is_empty() else "%d s" % ceili(cd),
			"cost_color": Ui.GREEN if not ready.is_empty() else Ui.MUTED, "enabled": not ready.is_empty(),
			"call": func() -> void:
				if ready.is_empty():
					hud.flash("%s en recharge" % d.name, Ui.RED)
					return
				issue({"t": "ability", "u": ready.map(func(x: Unit) -> int: return x.id), "a": ab})
				hud.flash("%s : %s" % [d.name, d.desc], Ui.GREEN)}


func _research_action(s: BuildSite, rid: String) -> Dictionary:
	var d: Dictionary = Content.RESEARCH[rid]
	var lvl := world.research_next_level(rid)
	var done := int(world.upgrades.get(rid, 0))
	var maxed := lvl > Content.RESEARCH_MAX
	var reason := world.can_research(s.id, rid)
	return {"id": "r_" + rid, "icon": d.icon, "label": "%s %d/%d" % [d.short, done, Content.RESEARCH_MAX],
			"tip": {"title": str(d.name).to_upper(), "stats": "Niveau %d / %d" % [done, Content.RESEARCH_MAX], "desc": str(d.desc) + ".",
					"why": reason if reason != "" and not maxed else ""},
			"cost": "MAX" if maxed else _cost_text(Content.RESEARCH_METAL[lvl - 1], Content.RESEARCH_ESSENCE[lvl - 1]),
			"cost_color": Ui.GOLD if maxed else Ui.METAL, "enabled": reason == "",
			"call": func() -> void:
				var r := issue({"t": "research", "p": s.id, "r": rid})
				if r != "":
					hud.flash(r, Ui.RED)
				else:
					hud.flash("%s niv. %d : %s" % [d.name, lvl, d.desc], Ui.GREEN)}


func _unit_action(producer_id: int, t: String) -> Dictionary:
	var d: Dictionary = Content.UNITS[t]
	var tip := Console.unit_tip(t)
	var why := world.can_queue(producer_id, t)
	if why != "":
		tip.why = why
	return {"id": t, "icon": Console.unit_icon(t), "tint": Sprites.UNIT_LOOK[t].tint if Sprites.UNIT_LOOK.has(t) else Color(1, 1, 1), "tip": tip,
			"label": str(d.name).to_upper(), "cost": _cost_text(d.metal, d.essence),
			"enabled": world.can_queue(producer_id, t) == "",
			"call": func() -> void: queue_unit(producer_id, t)}


func queue_unit(producer_id: int, t: String) -> void:
	var reason := world.can_queue(producer_id, t)
	if reason != "":
		hud.flash(reason, Ui.RED)
		return
	issue({"t": "queue", "p": producer_id, "u": t})


func cancel_queue(producer_id: int, index: int) -> void:
	var p := world.producer_by_id(producer_id)
	if p != null and index < p.queue.size():
		issue({"t": "cancel", "p": producer_id, "i": index})


## Producteur du groupe sélectionné le moins chargé (pour répartir la production).
func _best_producer(t: String) -> int:
	var best := focused_site
	for x: BuildSite in sel_sites:
		if x.built and x.producer != null and world.can_queue(x.id, t) == "" \
				and (best.producer == null or x.producer.queue.size() < best.producer.queue.size() or world.can_queue(best.id, t) != ""):
			best = x
	return best.id


func upgrade_focused() -> void:
	var done := 0
	var reason := ""
	for s: BuildSite in sel_sites:
		var r := world.can_upgrade(s)
		if r == "":
			issue({"t": "upgrade", "s": s.id})
			done += 1
		elif reason == "":
			reason = r
	if done == 0:
		hud.flash(reason, Ui.RED)
	elif sel_sites.size() == 1:
		hud.flash("%s niveau %d" % [focused_site.stats().name, focused_site.level + (1 if Net.is_client() else 0)], Ui.GREEN)
	else:
		hud.flash("%d tourelle(s) améliorée(s)" % done, Ui.GREEN)


func repair_focused() -> void:
	var reason := "Rien à réparer"
	for s: BuildSite in sel_sites:
		if s.hp < s.max_hp:
			reason = issue({"t": "repair_auto", "s": s.id})
	hud.flash("Ouvriers envoyés en réparation" if reason == "" else reason, Ui.GREEN if reason == "" else Ui.RED)


func sell_focused() -> void:
	if focused_site == null:
		return
	var refund := 0
	for s: BuildSite in sel_sites:
		refund += int(s.sell_value().metal)
		issue({"t": "sell", "s": s.id})
	hud.flash("Vendu : +%d métal" % refund, Ui.GOLD)
	_clear_selection()


func train_worker() -> void:
	queue_unit(GameWorld.BASE_ID, "worker")


func _update_rally_display() -> void:
	var pid := selected_producer_id()
	var p := world.producer_by_id(pid) if pid != 0 else null
	if p != null and p.has_rally():
		units_view.rally_from = world.base_center() if pid == GameWorld.BASE_ID else focused_site.center()
		units_view.rally_to = Vector2(p.rally) + Vector2(0.5, 0.5)
	else:
		units_view.rally_from = Vector2.INF
		units_view.rally_to = Vector2.INF


## Envoie un ordre : appliqué tout de suite en solo et chez l'hôte, envoyé à l'hôte côté client.
func issue(cmd: Dictionary) -> String:
	if Net.is_client():
		Net.send_command(cmd)
		return ""
	var reason := Commands.apply(world, cmd)
	if reason != "":
		hud.flash(reason, Ui.RED)
	return reason


func _on_remote_command(cmd: Dictionary) -> void:
	var reason := Commands.apply(world, cmd, "p2")
	if reason != "":
		Net.send_refused(reason)


func toggle_speed() -> void:
	if Net.is_client():
		hud.flash("En coop, seul l'hôte règle la vitesse", Ui.RED)
		return
	speed = 2 if speed == 1 else 1


func set_paused(on: bool) -> void:
	paused = on


func _exit_tree() -> void:
	# Retour à l'éditeur : il affiche le rapport du test.
	if Ui.testing and level != null and level.id == 0 and world != null and not coop:
		Ui.test_report = world.test_report()
	if world != null:
		world.dispose()


func _notification(what: int) -> void:
	# Mise en pause automatique quand l'appli passe en arrière-plan sur mobile.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _ended and is_node_ready():
		hud.open_pause()


# --- Fin de partie -------------------------------------------------------------------

## Étoiles : 3 si la base a gardé 70 % de ses PV, 2 au-dessus de 35 %, sinon 1.
func stars() -> int:
	if world.state != GameWorld.State.WON:
		return 0
	var ratio := float(world.base_hp) / world.max_base_hp
	return 3 if ratio >= 0.7 else (2 if ratio >= 0.35 else 1)


## Crédits gagnés, enregistre la progression. À n'appeler qu'une fois par fin.
func grant_rewards() -> int:
	var won := world.state == GameWorld.State.WON
	var waves_done := world.waves.wave if won else maxi(0, world.waves.wave - 1)
	var prev_waves := _granted_waves
	var credits_kills_delta := world.kills - _granted_kills
	var credits := (waves_done - _granted_waves) * 12 + (world.kills - _granted_kills)
	if won and _granted_waves == 0:
		credits += 80 + stars() * 25
	var obj_now := int(world.stats.get("objectives_done", 0))
	credits += (obj_now - int(_granted_stats.get("objectives_done", 0))) * 40
	credits = maxi(0, credits)
	_granted_waves = maxi(_granted_waves, waves_done)
	_granted_kills = world.kills
	Save.add("credits", credits)
	var st := {}
	for k in world.stats:
		st[k] = int(world.stats[k]) - int(_granted_stats.get(k, 0))
	_granted_stats = world.stats.duplicate()
	st.kills = credits_kills_delta
	st.waves = waves_done - prev_waves
	st.wins = 1 if won and prev_waves == 0 else 0
	Save.add_mission_progress(st)
	if coop or level.id <= 0:
		pass # coop, escarmouche ou carte perso : crédits seulement, pas d'étoiles ni de record
	elif survival:
		new_record = Save.record_survival(level.id, world.waves.wave)
	elif won:
		Save.record_level(level.id, stars(), world.waves.wave)
	return credits


func restart() -> void:
	if level.id == -1 and not coop:
		Ui.play_skirmish(Ui.skirmish)
		return
	if level.id == 0:
		Ui.play_custom(map_script)
		return
	if coop:
		Ui.goto("multi")
		return
	Ui.play_level(level.id, survival)


func next_level_id() -> int:
	if level.id <= 0:
		return -1
	for l in Content.LEVELS:
		if l.id == level.id + 1:
			return l.id
	return -1


func continue_infinite() -> void:
	_ended = false
	world.continue_infinite()
