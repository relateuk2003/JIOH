# QA: what the slice looks like depending on the real weekday and hour it is launched.
extends Probe

const LEVEL := preload("res://scenes/levels/office_level.tscn")
const NAMES := ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]

func _ready() -> void:
	remove_test_saves()
	# MON_2026_10_05 is a Monday; walk launch day across the week.
	for i in 7:
		var e := MON_2026_10_05 + i
		use_fake_clock(e, 8, 0)
		CampaignState.clear()
		var seeded := SliceBootstrap.seed()
		var d3 := CampaignState.get_day(3)
		var sched := ArrivalScheduler.new()
		add_child(sched)
		var slots := sched.build_day_schedule(3)
		var who := slots.map(func(s): return "%s@%s(%s)" % [s.trade_id, _hm(s.arrival_unix), "pack" if not LodgementLedger.contents_of(s.trade_id).is_empty() else "NO PACK"])
		print("QA launch %s: day3 working=%s ordinal=%d phase=%s seeded=%s arrivals=%s no_shows=%s" % [
			NAMES[WorldClock.weekday_of(e)], d3.is_working_day, d3.working_day_ordinal,
			DayPhase.phase_name(DayPhase.phase), seeded, who, sched.no_shows_for(3)])
		check(d3.is_working_day, "launched on %s: day 3 is a working day" % NAMES[WorldClock.weekday_of(e)])
		check(seeded.size() == 2, "launched on %s: two packs seeded" % NAMES[WorldClock.weekday_of(e)])
		sched.queue_free()
		await get_tree().process_frame
	# What does day 4 onwards hold?
	use_fake_clock(MON_2026_10_05 + 2, 8, 0)
	CampaignState.clear()
	SliceBootstrap.seed()
	for day in range(1, 15):
		print("QA content day %d: jobs_prepared=%d live_jobs=%d facts=%d phone=%d mail=%d" % [day,
			InformationBoard.jobs_prepared_on(day).size(), InformationBoard.live_jobs_on(day).size(),
			InformationBoard.facts_on(day).size(), InformationBoard.phone_messages_on(day).size(), InformationBoard.mail_on(day).size()])
	# Launch hours: phase at a sweep of hours
	for h in [0, 5, 6, 7, 9, 12, 16, 17, 19, 23]:
		use_fake_clock(MON_2026_10_05 + 2, h, 15)
		CampaignState.clear()
		SliceBootstrap.seed()
		DayPhase.resync()
		print("QA launch at %02d:15 -> phase %s" % [h, DayPhase.phase_name(DayPhase.phase)])
	finish()

func _hm(u: int) -> String:
	var m := WorldClock.local_minute_of_day(u)
	return "%02d:%02d" % [m / 60, m % 60]
