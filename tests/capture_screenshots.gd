extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _save_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://docs/screenshots/" + name)
	print("Saved screenshot: docs/screenshots/" + name)

func _run() -> void:
	var scene: PackedScene = load("res://examples/starship_bridge/starship_bridge.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	await _wait_frames(6)

	# 1. Mid-stream capture (proves live streaming rendering!)
	inst.render_partial_ratio("tactical", 0.56)
	await _wait_frames(8)
	await _save_shot("01-streaming-tactical.png")

	# 2. Complete Tactical Override + Red Alert mutated live in Godot scene
	inst.start_scenario("tactical", false)
	inst._renderer.get_store().set_var("$alertMode", true)
	inst._renderer.get_store().set_var("$shieldBoost", 96.0)
	inst._renderer.runtime.tree_updated.emit(inst._renderer.runtime.evaluate_current_tree())
	inst._viewport.alert_mode = true
	inst._viewport.trigger_shield_flare(96.0)
	inst._update_ship_hud()
	await _wait_frames(10)
	await _save_shot("02-tactical-red-alert.png")

	# 3. Galactic Trade Manifest (Table + @Filter/@Sort/@Sum KPIs)
	inst._viewport.alert_mode = false
	inst.start_scenario("trade", false)
	await _wait_frames(10)
	await _save_shot("03-cargo-manifest.png")

	# 4. Warp Plotter + Live Hyperspace Star Streaks!
	inst.start_scenario("warp", false)
	inst._viewport.trigger_warp(8.0)
	inst._viewport.sector = "TRAPPIST-1e"
	inst._update_ship_hud()
	await _wait_frames(18)
	await _save_shot("04-warp-hyperspace.png")

	quit(0)
