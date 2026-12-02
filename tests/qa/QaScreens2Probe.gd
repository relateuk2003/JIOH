extends Probe
const STACK := preload("res://scenes/rendering/render_stack.tscn")
var DAY3 := MON_2026_10_05 + 2
var out := "/tmp/claude-0/sp/screens/"
func _ready() -> void:
	remove_test_saves()
	get_tree().root.size = Vector2i(1280, 960)
	use_fake_clock(DAY3, 7, 31)
	CampaignState.clear()
	SliceBootstrap.seed()
	var stack: Control = STACK.instantiate()
	add_child(stack)
	var level: Node3D = stack.viewport.get_child(0)
	await _frames(10)
	var p: PlayerController = level.player
	var desk: DeskFillController = level.get_node("DeskFill")
	var hole: PigeonHole = level.get_node("PigeonHoleWall").holes[&"decorator"]
	InteractionManager.perform(hole, Interactable.Verb.PICK_UP)
	await _frames(5)
	InteractionManager.perform(desk.slot, Interactable.Verb.INSERT, InteractionManager.carried_item)
	await _frames(10)
	var a: Node3D = level.office.get_node("PlayerDesk/Anchor")
	p.global_position = a.global_position; p.rotation.y = a.global_rotation.y
	for pitch in [-0.9, -1.2]:
		p.head.rotation.x = pitch
		await _shot("20_desk_sheet_pitch_%s" % pitch)
	# trade at the hatch
	p.head.rotation.x = 0
	p.global_position = Vector3(7.4, 0, 3.625); p.rotation.y = PI / 2
	var sched: ArrivalScheduler = level.get_node("ArrivalScheduler")
	fake_utc = sched.slots[1].arrival_unix + 2
	WorldClock.poll()
	await _frames(500)
	await _shot("21_trade_at_hatch")
	p.global_position = Vector3(9.0, 0, 3.625)
	await _shot("22_trade_from_desk_side")
	finish()
func _shot(n: String) -> void:
	for i in 8:
		await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + n + ".png")
	print("QA shot ", n)
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
