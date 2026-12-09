extends SceneTree
## Escarmouche : fait jouer les bots (Ruche et Humains, 4 niveaux) contre un joueur automatique
## simple qui ne fait que se défendre, et vérifie que le bot récolte, construit, produit et attaque.
## godot --headless --path . --script res://tests/skirmish_check.gd [-- quick]

var fails := 0


func _init() -> void:
	var quick := OS.get_cmdline_user_args().has("quick")
	var maps := ["res://maps/campaign/skirmish_01.json"] if quick else [
			"res://maps/campaign/skirmish_01.json", "res://maps/campaign/skirmish_02.json",
			"res://maps/campaign/skirmish_03.json", "res://maps/campaign/skirmish_04.json"]
	var combos := [["ruche", "medium", "normal"], ["human", "hard", "offensive"], ["ruche", "medium", "defensive"]] if quick else [
			["ruche", "easy", "normal"], ["ruche", "medium", "offensive"], ["human", "medium", "defensive"], ["human", "hard", "normal"],
			["ruche", "titan", "offensive"], ["human", "titan", "defensive"]]
	for path in maps:
		var m := MapData.load_from(path)
		for cb in combos:
			_run(m, cb[0], cb[1], cb[2], 480.0)
	_win_test()
	print("RESULTAT ESCARMOUCHE : %s" % ("OK" if fails == 0 else "%d ÉCHEC(S)" % fails))
	quit()


func _config(m: MapData, faction: String, level: String, style := "normal", bots := 1) -> Dictionary:
	var cfg: Dictionary = load("res://tests/campaign_check.gd").config_of(m)
	cfg.skirmish = {"faction": faction, "faction2": faction, "level": level, "style": style, "bots": bots}
	return cfg


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("   ÉCHEC : " + what)


func _run(m: MapData, faction: String, level: String, style: String, secs: float) -> void:
	var w := GameWorld.new(MapLoader.from_layout(m.LAYOUT), _config(m, faction, level, style))
	_check(w.bots.size() == 1, "%s : un bot créé (%d)" % [m.NAME, w.bots.size()])
	if w.bots.is_empty():
		w.dispose()
		return
	var b := w.bots[0]
	var t := 0.0
	var first_hit := -1.0
	var hp0 := w.base_hp
	while t < secs and w.state == GameWorld.State.PLAYING:
		for k in 60:
			w.tick(1.0 / 60.0)
		t += 1.0
		_defend(w, int(t))
		if first_hit < 0.0 and w.base_hp < hp0:
			first_hit = t
	var st: String = {GameWorld.State.WON: "GAGNÉ", GameWorld.State.LOST: "PERDU"}.get(w.state, "en cours")
	print("%-22s %-6s %-6s %-9s %s %3d s · bot : %d ouvriers, %d bâtiments, %d unités (%d formées), %d attaques, %d métal récolté · base joueur %d/%d (1er dégât %s)" % [
			m.NAME, faction, level, style, st, int(w.time), b.workers.size(), b.structures.size(), b.army.size(), b.stats.units,
			b.stats.attacks, b.stats.metal, w.base_hp, w.max_base_hp, "—" if first_hit < 0 else "%d s" % first_hit])
	_check(b.stats.metal > 300, "%s %s %s : le bot récolte" % [m.NAME, faction, level])
	_check(b.stats.built >= 2 or w.time < 300.0, "%s %s %s : le bot construit" % [m.NAME, faction, level])
	_check(b.stats.units >= 4, "%s %s %s : le bot forme des unités" % [m.NAME, faction, level])
	if level != "easy":
		_check(b.stats.attacks >= 1, "%s %s %s : le bot attaque" % [m.NAME, faction, level])
	w.dispose()


## Joueur automatique minimal : récolte, ouvriers, quelques tourelles autour de la base.
func _defend(w: GameWorld, t: int) -> void:
	if t % 2 != 0:
		return
	if w.workers.size() < 8 and w.can_train_worker() == "":
		w.train_worker()
	for wk in w.workers:
		if wk.job == Worker.Job.NONE and not w.grid.metal_deposits.is_empty():
			var best: Vector2i = w.grid.metal_deposits[0]
			for c in w.grid.metal_deposits:
				if wk.pos.distance_to(Vector2(c)) < wk.pos.distance_to(Vector2(best)):
					best = c
			w.command_harvest([wk], best)
	var towers := w.sites.filter(func(s: BuildSite) -> bool: return s.is_tower()).size()
	if towers < 6 and w.metal >= 120:
		var bc := w.base_center()
		for a in 12:
			var c := Vector2i((bc + Vector2.from_angle(a * TAU / 12.0 + towers) * 4.0).floor())
			if w.can_place("gun", c) == "":
				var s := w.place("gun", c)
				var free := w.workers.filter(func(x: Worker) -> bool: return x.job != Worker.Job.BUILD)
				w.command_build(free.slice(0, 2), s)
				break


## Le joueur gagne quand le QG du bot tombe ; le bot s'effondre.
func _win_test() -> void:
	var m := MapData.load_from("res://maps/campaign/skirmish_01.json")
	var w := GameWorld.new(MapLoader.from_layout(m.LAYOUT), _config(m, "human", "medium"))
	for k in 60 * 30:
		w.tick(1.0 / 60.0)
	var b := w.bots[0]
	b.hq.hp = 1
	w._damage_enemy(b.hq, 9999)
	for k in 60 * 3:
		w.tick(1.0 / 60.0)
	_check(b.defeated, "le bot est battu quand son QG tombe")
	_check(b.structures.is_empty() and b.workers.is_empty(), "ses bâtiments et ouvriers s'effondrent")
	_check(w.state == GameWorld.State.WON, "victoire du joueur (état %d)" % w.state)
	w.dispose()
	# 2v2 joué en 1v1 : un seul bot ; avec two_bots : deux.
	var m4 := MapData.load_from("res://maps/campaign/skirmish_04.json")
	var cfg := _config(m4, "ruche", "medium")
	var w1 := GameWorld.new(MapLoader.from_layout(m4.LAYOUT), cfg)
	_check(w1.bots.size() == 1, "carte 2v2 en solo : un seul bot")
	w1.dispose()
	cfg.skirmish.bots = 2
	cfg.skirmish.faction2 = "human"
	var w2 := GameWorld.new(MapLoader.from_layout(m4.LAYOUT), cfg)
	_check(w2.bots.size() == 2 and w2.bots[1].faction == "human", "carte 2v2 : deux bots")
	w2.dispose()
	# 1 contre 3 : trois bots, styles aléatoires résolus.
	for path in ["res://maps/campaign/skirmish_05.json", "res://maps/campaign/skirmish_06.json"]:
		var m5 := MapData.load_from(path)
		var w3 := GameWorld.new(MapLoader.from_layout(m5.LAYOUT), _config(m5, "random", "medium", "random", 3))
		_check(w3.bots.size() == 3, "%s : trois bots (%d)" % [m5.NAME, w3.bots.size()])
		_check(w3.bots.all(func(b: BotAI) -> bool: return BotAI.STYLES.has(b.style) and BotAI.FACTIONS.has(b.faction)), "styles et armées tirés au sort")
		for k in 60 * 240:
			w3.tick(1.0 / 60.0)
		var ok := w3.bots.all(func(b: BotAI) -> bool: return b.stats.metal > 200 and b.stats.units >= 3)
		_check(ok, "%s : les trois bots se développent" % m5.NAME)
		print("%-22s 1 contre 3 · %s · base joueur %d/%d" % [m5.NAME, w3.bots.map(func(b: BotAI) -> String:
			return "%s/%s %d unités" % [b.faction, b.style, b.army.size()]), w3.base_hp, w3.max_base_hp])
		w3.dispose()
