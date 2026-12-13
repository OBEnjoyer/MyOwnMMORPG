extends SceneTree
## A second running scene observes a remote player's gear. Do not
## accept the HUD or network dictionary alone as evidence of a visible change.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var rare := args.has("--raregear")
	args.erase("--raregear")
	var ridge := args.has("--ridge")
	var mantle := args.has("--mantle")
	args.erase("--mantle")
	var rain := args.has("--rainstaff")
	args.erase("--rainstaff")
	var wardrobe := args.has("--wardrobe")
	var phase := 0
	args.erase("--wardrobe")
	args.erase("--gear")
	args.erase("--ridge")
	var config := ClientConfig.from_args(args)
	if not config.url.begins_with("ws://127.0.0.1:") or config.url == ClientConfig.DEFAULT_URL:
		quit(1)
		return
	config.show_title = false
	var scene = load("res://scenes/main.tscn").instantiate()
	scene.config = config
	root.add_child(scene)
	current_scene = scene
	var until := Time.get_ticks_msec() + 90000
	var moved := false
	var changed := false
	var original: Variant = null
	while Time.get_ticks_msec() < until:
		await process_frame
		if not scene.state.has_state:
			continue
		if not moved:
			scene._request_move(Vector2i(9 if rain else 11, 8))
			moved = true
		if not scene.characters.has("Fern"):
			if wardrobe and phase == 4:
				phase = 5
			continue
		var gear: GearView = scene.characters.Fern.get_node("Gear")
		if wardrobe:
			var fabric: Variant = gear.part_color("Coat")
			if original == null and fabric != null:
				original = fabric
			var blue := Color("2b78a6")
			if phase == 0 and fabric == blue and fabric != original:
				phase = 1
			elif phase == 1 and fabric == Color("9e3b2f"):
				phase = 2
			elif phase == 2 and fabric == original:
				phase = 3
			elif phase == 3 and fabric == blue and gear.worn.get("trinket") == "badge":
				phase = 4
			elif phase == 5 and fabric == blue and gear.worn.get("trinket") == "badge":
				if scene.characters.Milo.dye != "home" or scene.state.inventory.marks != 0:
					printerr("Remote dye altered the observer")
					quit(1)
					return
				scene.queue_free()
				await create_timer(0.2).timeout
				print("PASS remote blue, red, original and blue with badge after reconnect")
				quit(0)
				return
			continue
		if rare:
			var worn: Array = gear.pieces()
			if ["moon_pendant", "briar_boots", "pearl_gloves", "star_cape"].all(func(id): return worn.has(id)):
				var m: Dictionary = scene.state.monsters.mire
				if m.phase == "duel" and m.opponent == "Fern" and m.player_hp == 12:
					changed = true
				if changed and m.phase == "ready":
					if scene.state.inventory.star_cape != 0 or scene.state.xp.weaving != 0:
						printerr("Observer gained an item or XP")
						quit(1)
						return
					scene.queue_free()
					await create_timer(0.15).timeout
					print("PASS remote rare outfit and retreat")
					quit(0)
					return
			continue
		if rain:
			var m: Dictionary = scene.state.monsters.mire
			if gear.pieces().has("rain_staff") and gear.worn.get("hand") == "rain_staff":
				if m.get("rain_notes", 0) == 2 and m.opponent == "Fern":
					changed = true
			elif changed and m.phase == "rest" and m.get("rain_notes", 0) == 0:
				if scene.state.inventory.peat != 0 or scene.state.xp.magic != 0 or gear.worn.get("hand", "") != "":
					printerr("Rainchord affected the observer")
					quit(1)
					return
				scene.queue_free()
				await create_timer(0.15).timeout
				print("PASS remote Rainchord notes and victory")
				quit(0)
				return
			continue
		if mantle:
			if gear.pieces().has("chime_mantle") and gear.worn.get("cape") == "chime_mantle":
				changed = true
			if changed and not gear.pieces().has("chime_mantle") and gear.worn.get("cape", "") == "":
				scene.queue_free()
				await create_timer(0.15).timeout
				print("PASS remote mantle equipped and removed")
				quit(0)
				return
			continue
		if ridge:
			if gear.pieces().has("dusk_circlet") and gear.pieces().has("bracken_guard"):
				changed = true
			if changed and not gear.pieces().has("dusk_circlet") and not gear.pieces().has("bracken_guard"):
				scene.queue_free()
				await create_timer(0.15).timeout
				print("PASS remote circlet and guard")
				quit(0)
				return
			continue
		var color: Variant = gear.part_color("Coat")
		if original == null and color != null:
			original = color
		if color == Color("7c8a4a") and original != color and gear.worn.get("body", "") == "reed_coat":
			changed = true
		if changed and color == original and not gear.worn.has("body"):
			scene.queue_free()
			await create_timer(0.15).timeout
			print("PASS remote coat changed and restored")
			quit(0)
			return
	printerr("Remote gear did not change and return to its original state")
	quit(1)
