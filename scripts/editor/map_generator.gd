class_name MapGenerator
extends RefCounted
## Générateur de carte aléatoire pour l'éditeur : rochers, eau (rivière ou lacs), base(s),
## points d'apparition, gisements, et des couloirs garantis entre chaque apparition et la base
## (ponts là où ils croisent l'eau). Même graine = même carte.

const DEFAULTS := {"seed": 1, "rocks": 0.35, "water": "river", "resources": 4, "spawns": 2, "sym": "none"}


static func generate(w: int, h: int, o: Dictionary) -> PackedStringArray:
	var opts := DEFAULTS.duplicate()
	opts.merge(o, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.seed)
	var cells: Array = []
	for y in h:
		var row: Array[String] = []
		row.resize(w)
		row.fill(".")
		cells.append(row)
	var sym := str(opts.sym)
	# 1. Rochers : bruit de Perlin seuillé.
	var noise := FastNoiseLite.new()
	noise.seed = int(opts.seed)
	noise.frequency = 0.09
	var dens := clampf(float(opts.rocks), 0.0, 1.0)
	var thr := lerpf(0.55, -0.15, dens)
	for y in h:
		for x in w:
			if noise.get_noise_2d(x, y) > thr:
				cells[y][x] = "#"
	# 2. Eau.
	match str(opts.water):
		"river":
			var pts: Array[Vector2i] = []
			var vertical := w >= h
			var n := 5
			for i in n:
				var t := float(i) / (n - 1)
				if vertical:
					pts.append(Vector2i(int(w * 0.5) + rng.randi_range(-w / 6, w / 6), roundi(t * (h - 1))))
				else:
					pts.append(Vector2i(roundi(t * (w - 1)), int(h * 0.5) + rng.randi_range(-h / 6, h / 6)))
			for c in EditorOps.trace_points(pts, true):
				for d in [Vector2i.ZERO, Vector2i.RIGHT if vertical else Vector2i.DOWN]:
					_put(cells, w, h, c + d, "~")
		"lakes":
			var n2 := FastNoiseLite.new()
			n2.seed = int(opts.seed) + 7
			n2.frequency = 0.06
			for y in h:
				for x in w:
					if n2.get_noise_2d(x, y) > 0.42:
						cells[y][x] = "~"
	# 3. Base(s) et apparitions.
	var base := Vector2i(clampi(int(w * 0.12), 2, w - 3), h / 2)
	if sym == "v":
		base = Vector2i(w / 2, clampi(int(h * 0.12), 2, h - 3))
	var spawns: Array[Vector2i] = []
	var ns := clampi(int(opts.spawns), 1, 4)
	for i in ns:
		var t := (i + 1.0) / (ns + 1.0)
		match sym:
			"rot", "h":
				# Dans la première moitié : le reflet donne les apparitions de l'autre joueur.
				spawns.append(Vector2i(w / 2 - 1 - rng.randi_range(1, 3) - (i / 2) * 4, 1 if i % 2 == 0 else h - 2))
			"v":
				spawns.append(Vector2i(1 if i % 2 == 0 else w - 2, h / 2 - 1 - rng.randi_range(1, 3) - (i / 2) * 4))
			_:
				spawns.append(Vector2i(w - 2, clampi(roundi(t * h), 1, h - 2)))
	# 4. Couloirs garantis (avant les gisements) et dégagements.
	var links: Array = []
	for sp in spawns:
		links.append([sp, base])
	if sym in ["rot", "h", "v"]:
		# Les deux camps se rejoignent par le centre de la carte.
		links.append([base, Vector2i(w / 2, h / 2)])
	for ln: Array in links:
		var sp: Vector2i = ln[0]
		var dst: Vector2i = ln[1]
		var mid := (Vector2(sp) + Vector2(dst)) * 0.5 + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * minf(w, h) * 0.2
		if sym in ["rot", "h"]:
			mid.x = minf(mid.x, w / 2.0 - 2)
		elif sym == "v":
			mid.y = minf(mid.y, h / 2.0 - 2)
		mid = mid.clamp(Vector2(1, 1), Vector2(w - 2, h - 2))
		var path := EditorOps.trace_points([sp, Vector2i(mid), dst], true)
		for i in path.size() - 1:
			var a := path[i]
			var b := path[i + 1]
			var n3 := maxi(absi(b.x - a.x), absi(b.y - a.y))
			for k in n3 + 1:
				var t := float(k) / maxf(n3, 1)
				var c := Vector2i(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)))
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var cc := c + Vector2i(dx, dy)
						if _in(w, h, cc):
							cells[cc.y][cc.x] = "H" if cells[cc.y][cc.x] in ["~", "H"] else "."
	_clear(cells, w, h, base, 4)
	for sp in spawns:
		_clear(cells, w, h, sp, 2)
	# 5. Gisements : 2 métal + 1 essence près de la base, puis des groupes au hasard.
	var near := [["M", 5], ["M", 6], ["E", 6]]
	for pair in near:
		var ang := rng.randf() * TAU
		var c := base + Vector2i(roundi(cos(ang) * pair[1]), roundi(sin(ang) * pair[1]))
		_deposit(cells, w, h, c, pair[0], rng)
	for i in maxi(0, int(opts.resources)):
		var c := Vector2i(rng.randi_range(2, w - 3), rng.randi_range(2, h - 3))
		if Vector2(c).distance_to(Vector2(base)) < 6 or spawns.any(func(s: Vector2i) -> bool: return Vector2(c).distance_to(Vector2(s)) < 4):
			continue
		_deposit(cells, w, h, c, "M" if rng.randf() < 0.65 else "E", rng)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			_put(cells, w, h, base + Vector2i(dx, dy), "B", true)
	for sp in spawns:
		_put(cells, w, h, sp, "S", true)
	# 6. Symétrie : la première moitié est recopiée en miroir (la base J1 devient J2).
	if sym != "none" and sym != "":
		for y in h:
			for x in w:
				var c := Vector2i(x, y)
				var m: Vector2i = EditorOps.sym_points(w, h, c, "h" if sym == "h" else ("v" if sym == "v" else "rot")).back()
				var first := (x < w / 2.0) if sym in ["h", "rot"] else (y < h / 2.0)
				if sym == "rot" and x == (w - 1) / 2.0 and w % 2 == 1:
					first = y < h / 2.0
				if first and m != c:
					cells[m.y][m.x] = EditorOps.sym_char(cells[y][x])
	var rows := PackedStringArray()
	for y in h:
		rows.append("".join(cells[y]))
	return rows


static func _in(w: int, h: int, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


static func _put(cells: Array, w: int, h: int, c: Vector2i, ch: String, force := false) -> void:
	if _in(w, h, c) and (force or cells[c.y][c.x] == "."):
		cells[c.y][c.x] = ch


static func _clear(cells: Array, w: int, h: int, c: Vector2i, r: int) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var cc := c + Vector2i(dx, dy)
			if _in(w, h, cc) and Vector2(dx, dy).length() <= r + 0.5:
				cells[cc.y][cc.x] = "H" if cells[cc.y][cc.x] == "H" else "."


static func _deposit(cells: Array, w: int, h: int, c: Vector2i, ch: String, rng: RandomNumberGenerator) -> void:
	var n := rng.randi_range(2, 4)
	var shape: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]
	for i in n:
		var cc := c + shape[i]
		if _in(w, h, cc) and cells[cc.y][cc.x] in [".", "#"]:
			cells[cc.y][cc.x] = ch
