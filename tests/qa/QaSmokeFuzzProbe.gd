# QA: every scene instantiates; then random interaction fuzz in the office level.
extends Probe

const LEVEL := preload("res://scenes/levels/office_level.tscn")
var DAY3 := MON_2026_10_05 + 2

func _ready() -> void:
	remove_test_saves()
	use_fake_clock(DAY3, 7, 40)
	CampaignState.clear()
	SliceBootstrap.seed()
	var scenes := []
	_collect("res://scenes", scenes)
	for p in scenes:
		var ps := load(p) as PackedScene
		check(ps != null, "loads %s" % p)
		if ps == null: continue
		var n := ps.instantiate()
		check(n != null, "instantiates %s" % p)
		if n:
			add_child(n)
			await _f(3)
			n.queue_free()
			await _f(1)
	await _fuzz(7, 40, 3000, 1)
	await _fuzz(11, 0, 3000, 2)
	await _fuzz(15, 40, 1500, 3)
	finish()

func _collect(dir: String, out: Array) -> void:
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"):
			_collect(dir.path_join(f.trim_suffix("/")), out)
		elif f.ends_with(".tscn"):
			out.append(dir.path_join(f))

func _fuzz(h: int, m: int, steps: int, seed_: int) -> void:
	use_fake_clock(DAY3, h, m)
	CampaignState.clear()
	SliceBootstrap.seed()
	var lvl := LEVEL.instantiate()
	add_child(lvl)
	await _f(2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var im := InteractionManager
	var counts := {}
	var refusals := {}
	im.interaction_refused.connect(func(_i, r): refusals[r] = refusals.get(r, 0) + 1)
	for i in steps:
		var all := lvl.find_children("*", "Interactable", true, false).filter(func(x): return is_instance_valid(x) and x.is_inside_tree() and not x.is_queued_for_deletion())
		if all.is_empty(): break
		var it: Interactable = all[rng.randi() % all.size()]
		var verb: int = [1, 2, 4, 8, 16][rng.randi() % 5]
		if im.examined_item and rng.randf() < 0.7:
			im.examine()
			continue
		var payload: Variant = null
		if verb == Interactable.Verb.INSERT:
			payload = im.carried_item
			if payload == null: continue
		elif verb == Interactable.Verb.PLACE:
			if im.carried_item == null: continue
			it = im.carried_item
			payload = Vector3(9.5 + rng.randf_range(-0.3, 0.3), 0.75, 3.5 + rng.randf_range(-0.5, 0.5))
		elif verb == Interactable.Verb.EXAMINE:
			im.target = it
			im.examine()
			continue
		var ok := im.perform(it, verb, payload)
		var k := "%s:%s:%s" % [it.get_script().get_global_name() if it.get_script() else "?", verb, ok]
		counts[k] = counts.get(k, 0) + 1
		if i % 25 == 0:
			advance(rng.randi_range(0, 120))
		await get_tree().process_frame
	print("QA fuzz %02d:%02d seed %d: %d distinct (class:verb:ok); refusals %s" % [h, m, seed_, counts.size(), refusals])
	var okc := counts.keys().filter(func(k): return k.ends_with(":true"))
	print("QA fuzz successful verbs: ", okc)
	if im.examined_item: im.examine()
	im.carried_item = null
	lvl.queue_free()
	await _f(2)
	check(true, "fuzz %d finished without hanging" % seed_)

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
