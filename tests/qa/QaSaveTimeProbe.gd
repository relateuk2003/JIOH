# QA: save robustness and clock edge cases.
extends Probe

const LEVEL := preload("res://scenes/levels/office_level.tscn")
var DAY3 := MON_2026_10_05 + 2
var errors_seen := 0

func _ready() -> void:
	remove_test_saves()
	await _test_corrupt_save()
	await _test_truncated_save()
	await _test_clock_backwards()
	await _test_after_fortnight()
	await _test_tz_change()
	await _test_long_absence()
	finish()

func _make_campaign_with_progress() -> String:
	use_fake_clock(DAY3, 11, 0)
	CampaignState.clear()
	SliceBootstrap.seed()
	CampaignState.story_flags["qa_marker"] = true
	CampaignState.commit(&"qa", true)
	return CampaignState.save_path()

func _test_corrupt_save() -> void:
	var path := _make_campaign_with_progress()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("this is not a save")
	f.close()
	CampaignState.clear()
	var lvl := LEVEL.instantiate()
	add_child(lvl)
	await _f(3)
	var bytes := FileAccess.get_file_as_bytes(path)
	var overwritten := bytes.get_string_from_utf8() != "this is not a save"
	var backups := DirAccess.get_files_at(CampaignState.save_dir())
	print("QA corrupt save: level started a fresh campaign=%s, original overwritten=%s, files now=%s" % [CampaignState.has_campaign(), overwritten, backups])
	check(not overwritten or backups.size() > 1, "a corrupt save is kept (or backed up) rather than silently replaced")
	lvl.queue_free(); await _f(2)

func _test_truncated_save() -> void:
	var path := _make_campaign_with_progress()
	var good := FileAccess.get_file_as_bytes(path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(good.slice(0, good.size() / 2))
	f.close()
	CampaignState.clear()
	var ok := CampaignState.resume()
	print("QA truncated save: resume()=%s flag kept=%s" % [ok, CampaignState.story_flags.get("qa_marker", false)])
	check(true, "truncated save does not crash resume()")

func _test_clock_backwards() -> void:
	_make_campaign_with_progress()
	var lvl := LEVEL.instantiate()
	add_child(lvl)
	await _f(2)
	# Player sets their PC clock back one day.
	set_local(DAY3 - 1, 11, 0)
	await _f(3)
	print("QA clock back a day: campaign day=%d phase=%s" % [WorldClock.get_campaign_day(), DayPhase.phase_name(DayPhase.phase)])
	set_local(DAY3, 11, 5)
	await _f(3)
	print("QA clock forward again: campaign day=%d phase=%s settled(3)=%s" % [WorldClock.get_campaign_day(), DayPhase.phase_name(DayPhase.phase), HatchOutcomes.is_settled(3)])
	check(WorldClock.get_campaign_day() == 3, "back on day 3 after the clock is put right")
	lvl.queue_free(); await _f(2)

func _test_after_fortnight() -> void:
	_make_campaign_with_progress()
	CampaignState.commit(&"qa", true)
	CampaignState.clear()
	set_local(DAY3 + 20, 9, 0)
	check(CampaignState.resume(), "loads three weeks later")
	var t0 := Time.get_ticks_msec()
	var lvl := LEVEL.instantiate()
	add_child(lvl)
	await _f(3)
	print("QA after fortnight: day=%d concluded=%s phase=%s load ms=%d" % [WorldClock.get_campaign_day(), CampaignState.is_concluded(), DayPhase.phase_name(DayPhase.phase), Time.get_ticks_msec() - t0])
	var strikes := TradeRoster.shipped().ids().map(func(t): return "%s:%d%s" % [t, CampaignState.get_relationship(t).strikes, "W" if CampaignState.get_relationship(t).has_walked else ""])
	print("QA strikes after an absent fortnight: %s" % [strikes])
	check(CampaignState.is_concluded(), "campaign reports concluded")
	lvl.queue_free(); await _f(2)

func _test_tz_change() -> void:
	# A campaign started in GMT; the clocks go forward (BST, +60).
	use_fake_clock(DAY3, 9, 59, 0)
	CampaignState.clear()
	SliceBootstrap.seed()
	var before := DayPhase.phase_at(WorldClock.now_unix())
	WorldClock.set_time_zone_bias_override(60)
	WorldClock.poll()
	var after := DayPhase.phase_at(WorldClock.now_unix())
	print("QA same instant, bias 0 -> 60: phase %s -> %s, saved start bias=%d" % [DayPhase.phase_name(before), DayPhase.phase_name(after), CampaignState.campaign_start_tz_bias])
	# Late evening in GMT becomes the next day after bias change?
	use_fake_clock(DAY3, 23, 30, 0)
	CampaignState.clear()
	SliceBootstrap.seed()
	var d0 := WorldClock.get_campaign_day()
	WorldClock.set_time_zone_bias_override(60)
	var d1 := WorldClock.get_campaign_day()
	print("QA 23:30 GMT on day %d is campaign day %d after the clocks go forward" % [d0, d1])
	check(true, "tz info")

func _test_long_absence() -> void:
	use_fake_clock(MON_2026_10_05, 8, 0)
	CampaignState.clear()
	CampaignState.new_campaign()
	CampaignState.commit(&"qa", true)
	CampaignState.clear()
	set_local(MON_2026_10_05 + 13, 12, 0)
	check(CampaignState.resume(), "resume after 13 days")
	var t0 := Time.get_ticks_msec()
	var lvl := LEVEL.instantiate()
	add_child(lvl)
	await _f(3)
	print("QA 13-day absence replay load ms=%d, notes on counter=%d" % [Time.get_ticks_msec() - t0, HatchOutcomes.notes_on_counter().size()])
	var hatch: HandoutInteraction = lvl.get_node("Hatch")
	var notes := lvl.find_children("*", "HatchNote", true, false)
	print("QA hatch notes spawned=%d (positions z %s)" % [notes.size(), notes.map(func(n): return snappedf(n.global_position.z, 0.01))])
	lvl.queue_free(); await _f(2)

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
