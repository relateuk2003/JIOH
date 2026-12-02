# QA: edge cases at the hatch, in the real level.
extends Probe

const LEVEL := preload("res://scenes/levels/office_level.tscn")
var level: Node3D
var hatch: HandoutInteraction
var DAY3 := MON_2026_10_05 + 2

func _ready() -> void:
	remove_test_saves()
	await _test_cleaner_realistic()
	await _test_collected_pack_survives_reload()
	await _test_gave_up_mid_greeting()
	await _test_wrong_pack_to_wrong_trade()
	await _test_missing_field_query()
	await _test_empty_holes_handout()
	finish()

func _walk_all_but(keep: Array) -> void:
	for id in TradeRoster.shipped().ids():
		if not id in keep:
			CampaignState.get_relationship(id).has_walked = true
	CampaignState.commit(&"qa", true)

# The real slice morning: nobody is told to stay away. Can the cleaner be served?
func _test_cleaner_realistic() -> void:
	use_fake_clock(DAY3, 6, 45)
	CampaignState.clear()
	SliceBootstrap.seed()
	await _load()
	var sched: ArrivalScheduler = level.get_node("ArrivalScheduler")
	var cl: ArrivalSlot = sched.slots.filter(func(s): return s.trade_id == &"cleaner")[0]
	print("QA cleaner arrives %s leaves %s; holes open at 07:30" % [_hm(cl.arrival_unix), _hm(cl.patience_expiry_unix)])
	check(cl.patience_expiry_unix > WorldClock.utc_of_local_midnight(DAY3) + 450 * 60,
		"the cleaner is still waiting when the pigeon holes open at 07:30")
	# Advance to the arrival and stand at the hatch: is she greeted in pre-open?
	_stand()
	fake_utc = cl.arrival_unix + 5
	WorldClock.poll()
	for i in 600:
		await get_tree().process_frame
		if hatch.state == HandoutInteraction.State.AWAITING_PACK:
			break
	print("QA phase=%s hatch state=%s current=%s" % [DayPhase.phase_name(DayPhase.phase), HandoutInteraction.State.keys()[hatch.state], hatch.current.data.trade_id if hatch.current else "-"])
	var hole: PigeonHole = level.get_node("PigeonHoleWall").holes[&"cleaner"]
	print("QA cleaner hole can PICK_UP: '%s'" % hole.can_interact(Interactable.Verb.PICK_UP))
	# Hand-make a perfect docket and pass it straight across.
	var job := hatch._job_for(&"cleaner", 3)
	var docs := SliceBootstrap.prepared_pack(job, 3)
	var only: Array[DocumentInstance] = []
	for d in docs:
		CampaignState.add_document(d)
		only.append(d)
	var st := PaperStack.make(only)
	level.get_node("Props").add_child(st)
	var ok := InteractionManager.perform(st.interactable, Interactable.Verb.PICK_UP)
	ok = ok and InteractionManager.perform(hatch.zone, Interactable.Verb.INSERT, InteractionManager.carried_item)
	check(ok, "a hand-carried docket can be handed to the cleaner in pre-open")
	var n := 0
	while hatch.is_mid_exchange() and n < 300:
		advance(1); await _f(2); n += 1
	print("QA cleaner reaction: %s" % [HatchOutcomes.reaction(&"cleaner", 3)])
	await _close()

# Collect a pack at handout, then the game is closed while it is in hand.
func _test_collected_pack_survives_reload() -> void:
	use_fake_clock(DAY3, 7, 35)
	CampaignState.clear()
	var seeded := SliceBootstrap.seed()
	await _load()
	var hole: PigeonHole = level.get_node("PigeonHoleWall").holes[seeded[0]]
	InteractionManager.perform(hole, Interactable.Verb.PICK_UP)
	var held := InteractionManager.carried_item
	check(held != null, "collected %s's pack" % seeded[0])
	var ids: Array = (held.body() as PaperStack).documents.map(func(d): return d.instance_id)
	CampaignState.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	await _close()
	CampaignState.clear()
	check(CampaignState.resume(), "save loads")
	await _load()
	var where := ids.map(func(id): return CampaignState.Location.keys()[CampaignState.document_instances[id].location])
	var visible := 0
	for s in level.find_children("*", "PaperStack", true, false):
		for d in (s as PaperStack).documents:
			if d.instance_id in ids:
				visible += 1
	print("QA after reload the collected sheets are %s, %d of %d in the world" % [where, visible, ids.size()])
	check(visible == ids.size(), "a pack collected and held at quit is somewhere in the office after relaunch")
	await _close()

# A trade's patience runs out while they are mid-greeting.
func _test_gave_up_mid_greeting() -> void:
	use_fake_clock(DAY3, 7, 0)
	CampaignState.clear()
	SliceBootstrap.seed()
	_walk_all_but([&"scaffolder"])  # not booked; so force a scaffolder slot instead
	# use the plasterer: shortest patience among booked (120 s)
	for id in TradeRoster.shipped().ids():
		CampaignState.get_relationship(id).has_walked = id != &"plasterer"
	CampaignState.day_records[2].erase("opening_standing")
	CampaignState.commit(&"qa", true)
	await _load()
	var sched: ArrivalScheduler = level.get_node("ArrivalScheduler")
	var slot: ArrivalSlot = sched.slots[0]
	_stand()
	fake_utc = slot.arrival_unix + 1
	WorldClock.poll()
	var n := 0
	while hatch.state != HandoutInteraction.State.GREETING and n < 2000:
		await get_tree().process_frame; n += 1
	check(hatch.state == HandoutInteraction.State.GREETING, "the plasterer reaches the counter and starts greeting")
	# Patience runs out mid-sentence.
	fake_utc = slot.patience_expiry_unix + 1
	WorldClock.poll()
	await _f(400)
	print("QA after give-up mid greeting: state=%s current=%s" % [HandoutInteraction.State.keys()[hatch.state], hatch.current])
	check(hatch.current == null and hatch.state != HandoutInteraction.State.GREETING and hatch.state != HandoutInteraction.State.AWAITING_PACK,
		"the hatch is not left in GREETING/AWAITING_PACK with nobody there")
	await _close()

# Hand the decorator's pack to the plasterer.
func _test_wrong_pack_to_wrong_trade() -> void:
	use_fake_clock(DAY3, 7, 31)
	CampaignState.clear()
	SliceBootstrap.seed()
	for id in TradeRoster.shipped().ids():
		CampaignState.get_relationship(id).has_walked = id != &"plasterer"
	CampaignState.day_records[2].erase("opening_standing")
	await _load()
	var hole: PigeonHole = level.get_node("PigeonHoleWall").holes[&"decorator"]
	InteractionManager.perform(hole, Interactable.Verb.PICK_UP)
	var sched: ArrivalScheduler = level.get_node("ArrivalScheduler")
	_stand()
	fake_utc = sched.slots[0].arrival_unix + 1
	WorldClock.poll()
	var n := 0
	while hatch.state != HandoutInteraction.State.AWAITING_PACK and n < 2000:
		await get_tree().process_frame; n += 1
	InteractionManager.perform(hatch.zone, Interactable.Verb.INSERT, InteractionManager.carried_item)
	var s := hatch.session()
	var v := PackVerdict.from_dict(s.verdict)
	print("QA decorator pack to plasterer: %s" % [v.failures.map(func(f): return f.code_name())])
	n = 0
	while hatch.is_mid_exchange() and n < 300:
		advance(1); await _f(2); n += 1
	print("QA reaction: %s" % [HatchOutcomes.reaction(&"plasterer", 3)])
	check(HatchOutcomes.reaction(&"plasterer", 3).get("reaction") != "accepted", "the wrong trade's pack is not accepted")
	# Is the decorator's pack back on the counter to give to the decorator?
	var back := level.find_children("*", "PaperStack", true, false).filter(func(x): return not x.is_queued_for_deletion() and x.get_parent().name == "Props")
	check(not back.is_empty(), "the refused pack comes back across the counter")
	await _close()

# A pack with one blank required box: queried; then answered.
func _test_missing_field_query() -> void:
	use_fake_clock(DAY3, 7, 31)
	CampaignState.clear()
	SliceBootstrap.seed()
	for id in TradeRoster.shipped().ids():
		CampaignState.get_relationship(id).has_walked = id != &"decorator"
	CampaignState.day_records[2].erase("opening_standing")
	await _load()
	var hole: PigeonHole = level.get_node("PigeonHoleWall").holes[&"decorator"]
	InteractionManager.perform(hole, Interactable.Verb.PICK_UP)
	var stack := InteractionManager.carried_item.body() as PaperStack
	var js: DocumentInstance = stack.documents.filter(func(d): return d.doc_id() == &"job_sheet")[0]
	var req := js.template.fields.filter(func(f): return f.required and f.type == DocumentField.FieldType.TEXT and f.key != &"job_number")
	js.set_value(req[0].key, "")
	var sched: ArrivalScheduler = level.get_node("ArrivalScheduler")
	_stand()
	fake_utc = sched.slots[0].arrival_unix + 1
	WorldClock.poll()
	var n := 0
	while hatch.state != HandoutInteraction.State.AWAITING_PACK and n < 2000:
		await get_tree().process_frame; n += 1
	InteractionManager.perform(hatch.zone, Interactable.Verb.INSERT, InteractionManager.carried_item)
	n = 0
	while hatch.state == HandoutInteraction.State.READING and n < 300:
		advance(1); await _f(2); n += 1
	await _f(5)
	var s := hatch.session()
	print("QA blank '%s' -> session state=%s query=%s" % [req[0].key, s.get("state"), s.get("query")])
	check(s.get("state") == "awaiting_answer", "a blank box is queried, not refused")
	# Answer: a fresh job sheet with just that box filled.
	var fresh := DocumentRegistry.print_document(&"job_sheet")
	fresh.set_value(req[0].key, "ok")
	CampaignState.add_document(fresh)
	var a := PaperStack.make([fresh])
	level.get_node("Props").add_child(a)
	InteractionManager.perform(a.interactable, Interactable.Verb.PICK_UP)
	var took := InteractionManager.perform(hatch.zone, Interactable.Verb.INSERT, InteractionManager.carried_item)
	await _f(5)
	print("QA answered with an otherwise blank job sheet: took=%s reaction=%s" % [took, HatchOutcomes.reaction(&"decorator", 3)])
	check(HatchOutcomes.reaction(&"decorator", 3).get("reaction") == "accepted", "(info) a blank sheet with only the queried box filled is accepted")
	await _close()

# Handout with nothing in the holes: is the empty-hand path sane?
func _test_empty_holes_handout() -> void:
	use_fake_clock(DAY3, 7, 31)
	CampaignState.clear()
	SliceBootstrap.seed()
	await _load()
	var wall := level.get_node("PigeonHoleWall")
	var refusals := []
	InteractionManager.interaction_refused.connect(func(_i, r): refusals.append(r))
	InteractionManager.perform(wall.holes[&"electrician"], Interactable.Verb.PICK_UP)
	check(refusals.has("pigeon_hole_empty"), "an empty hole refuses with a reason (%s)" % [refusals])
	await _close()

func _load() -> void:
	level = LEVEL.instantiate()
	add_child(level)
	hatch = level.get_node("Hatch")
	await _f(2)

func _close() -> void:
	if InteractionManager.carried_item:
		InteractionManager.carried_item = null
	level.queue_free()
	await _f(2)

func _stand() -> void:
	level.player.global_position = Vector3(6.8, 0, 3.625)
	level.player.rotation.y = PI / 2

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _hm(u: int) -> String:
	var m := WorldClock.local_minute_of_day(u)
	return "%02d:%02d" % [m / 60, m % 60]
