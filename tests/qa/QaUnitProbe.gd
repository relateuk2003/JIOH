# QA: unit-level edge cases (dates, writer, validator).
extends Probe

func _ready() -> void:
	remove_test_saves()
	use_fake_clock(MON_2026_10_05 + 2, 11, 0)
	CampaignState.clear()
	SliceBootstrap.seed()
	# Dates
	for t in ["07/10/26", "7/10/26", "07/1/26", "31/02/26", "29/02/28", "29/02/27", "00/10/26", "07/13/26", "aa/bb/cc", "07/10/2026", " 07/10/26", "07//1/0/", "", "07/10/"]:
		print("QA form date '%s' -> %d" % [t, WorldClock.epoch_day_from_form_date(t)])
	check(WorldClock.epoch_day_from_form_date("29/02/28") > 0, "leap day 2028 parses")
	check(WorldClock.epoch_day_from_form_date("29/02/27") == -1, "29/02/27 rejected")
	# Writer: typing a date the way people write it, with slashes
	var doc := DocumentRegistry.print_document(&"job_sheet")
	var w := FieldWriter.new()
	w.doc = doc
	var date_f: DocumentField = doc.template.get_field(&"date")
	w.activate(date_f)
	for ch in "07/10/26":
		w.type_char(ch)
	w.leave()
	print("QA typed '07/10/26' into the date boxes -> stored '%s' (parses %d)" % [doc.get_value(&"date"), WorldClock.epoch_day_from_form_date(str(doc.get_value(&"date")))])
	check(WorldClock.epoch_day_from_form_date(str(doc.get_value(&"date"))) != -1, "typing a date with slashes still gives a valid date")
	w.activate(date_f)
	for ch in "071026":
		w.type_char(ch)
	w.leave()
	print("QA typed '071026' -> '%s'" % doc.get_value(&"date"))
	# Max length: job number
	var jn: DocumentField = doc.template.get_field(&"job_number")
	w.activate(jn)
	for ch in "J2196 and some more text":
		w.type_char(ch)
	w.leave()
	print("QA job number max_length=%d stored '%s'" % [jn.max_length, doc.get_value(&"job_number")])
	# Lower case and whitespace vs job record
	var job := InformationBoard.live_jobs_on(3)[0]
	var pack := SliceBootstrap.prepared_pack(job, 3)
	var base := PackValidator.score(pack, job, 3)
	print("QA reference pack for %s: accepted=%s failures=%s" % [job.trade, base.accepted, base.failures.map(func(f): return f.code_name())])
	for variant in [job.job_number.to_lower(), " " + job.job_number, job.job_number + " ", job.job_number.replace("J", "j")]:
		var p2 := SliceBootstrap.prepared_pack(job, 3)
		for d in p2:
			if d.template.get_field(&"job_number"):
				d.set_value(&"job_number", variant)
		var v := PackValidator.score(p2, job, 3)
		print("QA job number written '%s' -> accepted=%s %s" % [variant, v.accepted, v.failures.map(func(f): return f.code_name())])
	# Empty pack, duplicate sheets, ordering
	var empty: Array[DocumentInstance] = []
	var ve := PackValidator.score(empty, job, 3)
	print("QA empty pack -> %s" % [ve.failures.map(func(f): return f.code_name())])
	var dup := SliceBootstrap.prepared_pack(job, 3)
	dup.append_array(SliceBootstrap.prepared_pack(job, 3))
	var vd := PackValidator.score(dup, job, 3)
	print("QA pack with every sheet twice -> accepted=%s %s" % [vd.accepted, vd.failures.map(func(f): return f.code_name())])
	check(not vd.accepted or vd.failures.size() > 0, "(info) a doubled pack is noticed")
	# Tickbox required & false
	for tid in DocumentRegistry.templates.keys() if "templates" in DocumentRegistry else []:
		pass
	# Subtitle timing
	for wpm in [60.0, 120.0, 180.0]:
		print("QA subtitle 12 words at %d wpm -> %.1fs" % [wpm, Subtitles.seconds_for("one two three four five six seven eight nine ten eleven twelve", wpm)])
	finish()
