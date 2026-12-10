class_name BotBrain
extends RefCounted
## Le « cerveau » des bots d'escarmouche : perception, estimation des forces, choix des contres,
## choix des cibles et décision d'engager ou de se replier.
##
## Niveau de réflexion (BotAI.lv.brain) :
##   0 (facile)     : pas d'analyse ; armée variée au hasard, petites attaques régulières.
##   1 (moyen)      : voit ce qui s'approche de ses unités ; contre en partie la composition du joueur,
##                    n'attaque que s'il pense gagner, se replie quand le combat tourne mal.
##   2 (difficile+) : voit tout ; contre précisément, vise les points faibles (ouvriers, bâtiments isolés),
##                    concentre le feu sur les cibles les plus rentables, se replie plus tôt.

## Ce que le bot sait de l'armée du joueur : parts d'attributs, puissance, menace aérienne…
class Intel:
	var tags := {} # attribut -> part (0..1) dans l'armée vue
	var bonus := {} # attribut -> dégâts bonus moyens des unités du joueur contre cet attribut
	var army_hp := 0.0
	var army_dps := 0.0
	var towers := 0
	var tower_hp := 0.0
	var tower_dps := 0.0
	var seen := 0


## Puissance d'un groupe (loi de Lanchester) : racine de PV totaux × dégâts par seconde totaux.
## Deux groupes de même puissance s'annulent ; un rapport de 2 = victoire nette.
static func strength(hp: float, dps: float) -> float:
	return sqrt(maxf(0.0, hp * dps))


static func unit_dps(st: Dictionary) -> float:
	return float(st.get("damage", 0)) / maxf(0.1, float(st.get("delay", st.get("cooldown", 1.0))))


static func enemy_dps(e: Enemy) -> float:
	return float(e.damage) / maxf(0.1, e.cooldown)


## Observe l'armée et les défenses du joueur. Sans vision complète, seul ce qui est à moins de
## `sight` cases d'une unité ou d'un bâtiment du bot est compté (mémoire = dernière observation).
static func observe(w: GameWorld, bot: BotAI, full: bool, sight := 12.0) -> Intel:
	var it := Intel.new()
	var eyes: Array[Vector2] = [bot.hq.pos]
	if not full:
		for u in bot.army:
			eyes.append(u.pos)
		for s in bot.structures:
			eyes.append(s.pos)
	var counts := {}
	for u in w.units:
		if not u.alive or (not full and not _seen(eyes, u.pos, sight)):
			continue
		var st := u.eff()
		it.seen += 1
		it.army_hp += u.hp
		it.army_dps += unit_dps(st)
		for t in st.get("tags", ["light", "bio"]):
			counts[t] = counts.get(t, 0) + 1
		var b: Dictionary = st.get("bonus", {})
		for t in b:
			it.bonus[t] = it.bonus.get(t, 0.0) + float(b[t])
	for s in w.sites:
		if not s.alive or not s.built or not s.is_tower():
			continue
		if not full and not _seen(eyes, s.center(), sight):
			continue
		var st := s.stats()
		it.towers += 1
		it.tower_hp += s.hp
		it.tower_dps += unit_dps(st)
	if it.seen > 0:
		for t in counts:
			it.tags[t] = float(counts[t]) / it.seen
		for t in it.bonus:
			it.bonus[t] = it.bonus[t] / it.seen
	return it


static func _seen(eyes: Array[Vector2], p: Vector2, sight: float) -> bool:
	for e in eyes:
		if e.distance_squared_to(p) <= sight * sight:
			return true
	return false


## Note d'une unité du bot contre ce qu'il sait du joueur (plus c'est haut, mieux elle contre).
static func counter_score(type_name: String, it: Intel) -> float:
	var d: Dictionary = Balance.ENEMIES.get(type_name, {})
	var dmg := float(d.get("damage", 1))
	var bonus: Dictionary = d.get("bonus", {})
	var tags: Array = Balance.tags_of(type_name)
	var score := 1.0
	# Ses dégâts bonus contre ce que le joueur aligne.
	for t in it.tags:
		score += float(it.tags[t]) * float(bonus.get(t, 0)) / maxf(1.0, dmg) * 1.5
	# Pénalité si le joueur a justement des bonus contre ses attributs.
	for t in tags:
		score -= float(it.bonus.get(t, 0.0)) / 12.0
	# Beaucoup de tourelles : on préfère ce qui tire de loin ou encaisse.
	if it.towers >= 3:
		score += clampf(float(d.get("range", 1.0)) / 5.0, 0.0, 1.4) * minf(1.0, it.towers / 6.0)
		if tags.has("massive"):
			score += 0.6
	# Armée du joueur faite de petites unités : la zone et la rapidité paient.
	if it.tags.get("light", 0.0) > 0.6 and float(d.get("speed", 1.0)) > 2.5:
		score += 0.3
	# Le joueur n'a quasiment rien contre l'air : les volants sont très rentables.
	if d.get("flying", false) and it.seen >= 4 and _anti_air_share(it) < 0.15:
		score += 1.2
	return maxf(0.1, score)


## Part des unités vues capables de tirer en l'air (approximation : soldats, snipers, mécha AA).
static func _anti_air_share(it: Intel) -> float:
	return clampf(it.tags.get("light", 0.0) * 0.6 + it.tags.get("mech", 0.0) * 0.3, 0.0, 1.0)


## Force estimée du joueur autour d'un point (unités + tourelles à portée).
static func local_enemy_strength(w: GameWorld, p: Vector2, radius: float) -> float:
	var hp := 0.0
	var dps := 0.0
	for u in w.units:
		if u.alive and u.pos.distance_to(p) <= radius:
			hp += u.hp
			dps += unit_dps(u.eff())
	for s in w.sites:
		if s.alive and s.built and s.is_tower() and s.center().distance_to(p) <= radius + float(s.stats().range):
			hp += s.hp
			dps += unit_dps(s.stats())
	return strength(hp, dps)


static func group_strength(group: Array) -> float:
	var hp := 0.0
	var dps := 0.0
	for e: Enemy in group:
		if e.hp > 0:
			hp += e.hp
			dps += enemy_dps(e)
	return strength(hp, dps)


static func centroid(group: Array) -> Vector2:
	var c := Vector2.ZERO
	var n := 0
	for e: Enemy in group:
		if e.hp > 0:
			c += e.pos
			n += 1
	return c / n if n > 0 else Vector2.INF


## Meilleure cible d'attaque pour un groupe de cette force : la valeur de la cible divisée par
## sa défense. Cibles : base(s), groupes d'ouvriers, bâtiments de production, tourelles isolées.
static func pick_target(w: GameWorld, bot: BotAI, own: float, smart: bool) -> Vector2:
	var cands: Array = [] # [position, valeur]
	cands.append([w.base_center(), 3.0])
	if w.hq_site != null and w.hq_site.alive:
		cands.append([w.hq_site.center(), 3.0])
	if smart:
		for wk in w.workers:
			if wk.alive:
				cands.append([wk.pos, 2.4])
		for s in w.sites:
			if s.alive:
				cands.append([s.center(), 1.0 if s.is_tower() else 1.8])
	var best: Vector2 = cands[0][0]
	var best_score := -INF
	for c in cands:
		var p: Vector2 = c[0]
		var def := local_enemy_strength(w, p, 7.0)
		var dist := p.distance_to(bot.hq.pos)
		var score := float(c[1]) * (1.0 if def <= 0.0 else clampf(own / def, 0.0, 4.0)) - dist * 0.01
		if score > best_score:
			best_score = score
			best = p
	return best


## Ciblage intelligent (difficile+) : parmi ce qui est à portée, la cible la plus rentable :
## unités du joueur d'abord (surtout blessées et contre lesquelles on a un bonus), puis ouvriers,
## tourelles, et enfin bâtiments et base.
static func smart_target(w: GameWorld, e: Enemy) -> void:
	var reach := e.attack_range + e.radius + 0.4
	var best_score := -INF
	var kind := e.target_kind
	var ref: Variant = e.target_ref
	for u in w.units:
		if not u.alive or not w.factions.hostile(e.faction, u.faction):
			continue
		if e.pos.distance_to(u.pos) - 0.35 > reach:
			continue
		var st := u.eff()
		var sc := 4.0 + (1.0 - float(u.hp) / maxf(1.0, float(st.hp))) * 3.0 + Balance.bonus_vs(e.bonus, st.get("tags", [])) * 0.2
		sc += unit_dps(st) * 0.05
		if sc > best_score:
			best_score = sc
			kind = Enemy.Target.UNIT
			ref = u
	for wk in w.workers:
		if wk.alive and e.pos.distance_to(wk.pos) - 0.3 <= reach:
			var sc := 3.0 + (1.0 - float(wk.hp) / Balance.WORKER_HP) * 2.0
			if sc > best_score:
				best_score = sc
				kind = Enemy.Target.WORKER
				ref = wk
	if best_score < 0.0:
		for s in w.sites:
			if s.alive and w._dist_to_rect(e.pos, s.rect()) <= reach:
				var sc := (2.0 if s.is_tower() else 1.0) + (1.0 - float(s.hp) / maxf(1.0, float(s.max_hp))) * 2.0
				if sc > best_score:
					best_score = sc
					kind = Enemy.Target.SITE
					ref = s
	if best_score > -INF:
		e.target_kind = kind
		e.target_ref = ref
