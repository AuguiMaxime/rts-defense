extends SceneTree
## Banc d'essai de l'IA : un joueur automatique « correct » (économie, casernes, usine, tourelles,
## armée mixte, attaque à 18 unités) affronte le bot à chaque niveau. Attendu : il bat le bot facile,
## fait jeu égal en moyen et perd contre difficile / titanesque.
## godot --headless --path . --script res://tests/skirmish_duel.gd [-- ruche|human]

const LIMIT := 900.0

var w: GameWorld
var _attack_at := 18


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var factions := ["ruche", "human"]
	if args.has("ruche"):
		factions = ["ruche"]
	elif args.has("human"):
		factions = ["human"]
	var m := MapData.load_from("res://maps/campaign/skirmish_01.json")
	for fac in factions:
		for lvl in (["medium"] if args.has("medium") else BotAI.LEVEL_ORDER):
			_duel(m, fac, lvl)
	quit()


func _duel(m: MapData, fac: String, lvl: String) -> void:
	var cfg: Dictionary = load("res://tests/campaign_check.gd").config_of(m)
	cfg.skirmish = {"faction": fac, "level": lvl, "style": "normal", "bots": 1}
	cfg.start_metal = 200
	w = GameWorld.new(MapLoader.from_layout(m.LAYOUT), cfg)
	var b := w.bots[0]
	var t := 0
	while w.state == GameWorld.State.PLAYING and w.time < LIMIT:
		for k in 60:
			w.tick(1.0 / 60.0)
		t += 1
		if t % 2 == 0:
			_play(b)
	var res: String = {GameWorld.State.WON: "JOUEUR GAGNE", GameWorld.State.LOST: "BOT GAGNE"}.get(w.state, "nul")
	var comp := {}
	for u in b.army:
		comp[u.type] = comp.get(u.type, 0) + 1
	var mine := {}
	for u in w.units:
		mine[u.type] = mine.get(u.type, 0) + 1
	print("%-6s %-7s %-13s à %3d s · bot : %d attaques, %d replis, %d unités formées, armée %s · joueur : armée %s, base %d" % [
			fac, lvl, res, int(w.time), b.stats.attacks, int(b.stats.get("retreats", 0)), b.stats.units, comp, mine, w.base_hp])
	w.dispose()


func _play(b: BotAI) -> void:
	# Économie : 14 ouvriers, un tiers sur l'essence.
	if w.workers.size() < 14 and w.can_train_worker() == "":
		w.train_worker()
	var i := 0
	for wk in w.workers:
		i += 1
		if wk.job == Worker.Job.NONE:
			var want_ess := i % 3 == 0 and not w.grid.essence_deposits.is_empty()
			var deps: Array = w.grid.essence_deposits if want_ess else w.grid.metal_deposits
			var best: Vector2i = deps[0]
			for c in deps:
				if w.is_deposit(c) and wk.pos.distance_to(Vector2(c)) < wk.pos.distance_to(Vector2(best)):
					best = c
			w.command_harvest([wk], best)
	var kinds := {}
	for s in w.sites:
		if s.alive:
			kinds[s.kind] = kinds.get(s.kind, 0) + 1
	# Bâtiments.
	if w.time > 15 and kinds.get("barracks", 0) < 1:
		_build("barracks", 5)
	elif kinds.get("gun", 0) + kinds.get("cannon", 0) < 2 and kinds.get("barracks", 0) >= 1:
		_build("gun" if kinds.get("gun", 0) == 0 else "cannon", 4)
	elif w.time > 110 and kinds.get("factory", 0) < 1:
		_build("factory", 6)
	elif w.pop_used() >= w.pop_cap - 2 and kinds.get("house", 0) < 6:
		_build("house", 3)
	elif w.time > 200 and kinds.get("barracks", 0) < 2:
		_build("barracks", 6)
	# Production : armée mixte.
	for s in w.sites:
		if not s.alive or not s.built or s.producer == null or not s.producer.queue.is_empty():
			continue
		var opts: Array = ["soldier", "soldier", "grenadier", "sniper"] if s.kind == "barracks" else ["tank", "buggy"]
		var tp: String = opts[(w.units.size() + s.id) % opts.size()]
		if w.can_queue(s.id, tp) == "":
			w.queue_unit(s.id, tp)
	# Défense : des ennemis près de la base → toute l'armée y va.
	var threat := Vector2.INF
	for e in w.enemies:
		if e.hp > 0 and not e.is_structure() and e.pos.distance_to(w.base_center()) < 12.0:
			threat = e.pos
			break
	var army := w.units.filter(func(u: Unit) -> bool: return u.alive)
	if threat != Vector2.INF:
		w.command_units_amove(army, Vector2i(threat.floor()))
	elif army.size() >= _attack_at and b.hq != null and b.hq.hp > 0:
		w.command_units_amove(army, Vector2i(b.hq.pos.floor()) + Vector2i(-3, 0))
	elif army.size() < _attack_at:
		w.command_units_amove(army.filter(func(u: Unit) -> bool: return u.order != Unit.Order.AMOVE), Vector2i(w.base_center().floor()) + Vector2i(5, 0))


func _build(kind: String, radius: int) -> void:
	var bc := Vector2i(w.base_center().floor())
	for r in range(radius, radius + 6):
		for a in 16:
			var c := bc + Vector2i(roundi(cos(a * TAU / 16.0) * r), roundi(sin(a * TAU / 16.0) * r))
			if w.can_place(kind, c) == "":
				var s := w.place(kind, c)
				var free := w.workers.filter(func(x: Worker) -> bool: return x.job != Worker.Job.BUILD)
				w.command_build(free.slice(0, 2), s)
				return
