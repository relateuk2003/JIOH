# QA: screenshots of the real game (main scene) for the UI/UX review.
extends Probe

const STACK := preload("res://scenes/rendering/render_stack.tscn")
var DAY3 := MON_2026_10_05 + 2
var stack: Control
var level: Node3D
var out := "/tmp/claude-0/sp/screens/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	remove_test_saves()
	get_tree().root.size = Vector2i(1280, 960)
	use_fake_clock(DAY3, 7, 45)
	CampaignState.clear()
	SliceBootstrap.seed()
	stack = STACK.instantiate()
	add_child(stack)
	level = stack.viewport.get_child(0)
	await _frames(10)
	var p: PlayerController = level.player
	await _shot("01_start_at_desk")
	p.head.rotation.x = -0.5
	await _shot("02_desk_looking_down")
	p.head.rotation.x = 0
	# Hatch
	p.global_position = Vector3(6.8, 0, 3.625); p.rotation.y = PI / 2
	await _shot("03_hatch")
	# Pigeon holes: wall at x=12.2 z=0.13 facing +Z
	p.global_position = Vector3(12.2, 0, 1.6); p.rotation.y = 0
	await _shot("04_pigeon_holes")
	# Pick up a pack: held document view
	var hole: PigeonHole = level.get_node("PigeonHoleWall").holes[&"decorator"]
	InteractionManager.perform(hole, Interactable.Verb.PICK_UP)
	await _frames(30)
	await _shot("05_holding_pack")
	# Subtitle at the hatch
	p.global_position = Vector3(6.8, 0, 3.625); p.rotation.y = PI / 2
	Subtitles.say(&"decorator", "Morning. Is that mine? I've got the third floor corridor today.", 6.0)
	await _shot("06_subtitle_with_pack_up")
	InteractionManager.carried_item = null
	# Wristwatch
	var watch := level.find_children("*", "Wristwatch", true, false)
	if not watch.is_empty():
		watch[0].press()
		await _frames(40)
		await _shot("07_wristwatch")
		watch[0].release()
	# Phases: lighting at different times
	for t in [[11, 0, "08_working_desk"], [16, 45, "09_wind_down_desk"], [19, 0, "10_closed_desk"]]:
		set_local(DAY3, t[0], t[1])
		p.global_position = level.office.get_node("PlayerDesk/Anchor").global_position
		p.rotation.y = level.office.get_node("PlayerDesk/Anchor").global_rotation.y
		await _frames(200)
		await _shot(t[2])
	# Printer and terminal
	set_local(DAY3, 11, 0)
	p.global_position = Vector3(29, 0, 1.9); p.rotation.y = 0
	await _frames(100)
	await _shot("11_printer")
	p.global_position = Vector3(9.9, 0, 3.05); p.rotation.y = PI / 2; p.head.rotation.x = -0.3
	await _shot("12_terminal")
	p.head.rotation.x = 0
	# Pause screen
	var ev := InputEventAction.new(); ev.action = &"release_mouse"; ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(5)
	await _shot("13_pause")
	finish()

func _shot(n: String) -> void:
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	img.save_png(out + n + ".png")
	print("QA shot ", n)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
