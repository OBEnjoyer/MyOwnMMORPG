extends Node3D
## Bellwater client entry point: builds the scene, connects to the server and
## renders authoritative state. Input becomes intents (move, gather, stop).

const Welcome := preload("res://scripts/ui/welcome.gd")
const Introduction := preload("res://scripts/ui/introduction.gd")
const MonsterView := preload("res://scripts/world/monster_view.gd")
const Encounter := preload("res://scripts/ui/encounter.gd")
const HitSplats := preload("res://scripts/combat/hit_splats.gd")
const Workshop := preload("res://scripts/ui/workshop.gd")
const ReedSprite := preload("res://scripts/world/reed_sprite.gd")

var welcome: Welcome
var account: AccountPanel
var sfx: Sfx
## Item gains that make a sound of their own (impacts cover wood and ore).
const GAIN_SOUNDS := {"fish": "splash", "perch": "splash", "dace": "splash", "eel": "splash", "herbs": "rustle", "sage": "rustle", "heather": "rustle", "myrtle": "rustle", "marks": "coin",
	"badge": "craft", "inlay": "craft", "tidebrand": "craft", "reed_coat": "craft", "toll_amulet": "craft",
	"fen_boots": "craft", "kiln_gloves": "craft", "wake_cape": "craft", "chime_mantle": "craft",
	"moon_pendant": "craft", "briar_boots": "craft", "pearl_gloves": "craft", "star_cape": "craft"}
var introduction := Introduction.new()
var _guide_requested := false
var combat := Encounter.new()
var splats := HitSplats.new()
var monster_views := {}
var workshop := Workshop.new()
var sprite := ReedSprite.new()
var config: ClientConfig
var state := WorldState.new()
var net: NetClient
var world: WorldBuilder
var rig: CameraRig
var hud: Hud
var overlay: TileOverlay
var characters := {}   # name -> CharacterView
var node_views := {}   # id -> ResourceNodeView
var activity_views := {}  # id -> ActivityView

var _reward: Label3D
var _gather_target := ""
var _hovered_node: ResourceNodeView
var _press_pos := Vector2.ZERO
var _step_tick := -1
var _elapsed := 0.0
var _captured := false
var _ever_connected := false
var _auto_index := 0
var _auto_wait := 0.0
var _report := {"states": 0, "first_states": 0, "errors": [], "events": []}


var _event_answered := ""
var _event_pending := ""   # answered offer awaiting the server's verdict
var _chat_was_open := false   # chat folded away while the workshop is open
var _quitting := false
var merchant_view: MerchantView
## DEV-037: views of the other traders by id: a ShopView for one serving from a
## window inside a building, otherwise a MerchantView with a cart.
var other_merchant_views := {}
## World speech: the next line per trader and kind, when each trader last
## greeted, and the tick of the last trade receipt a trader thanked for.
var _npc_turn := {}
var _npc_greeted := {}
var _thanked_tick := -1
var strongbox_view: StrongboxView
var _bank_on_arrival := false   # open the strongbox once the walk there ends
var clothier_view: ClothierView
var _clothier_on_arrival := false   # open the dye book once the walk to the window ends
## Picks may reach this far past where the pointer ray met the ground: a
## trunk or a pool rim stands a little behind its own base.
const PICK_GROUND_MARGIN := 0.6
const REGION_NEWS := {"bellwater": "You are back among the cottages of Bellwater.", "bracken": "Bracken and heather climb toward the ridge: Bracken Rise.", "starwell": "Beyond the ridge, the Starwell glimmers.", "lowmere": "Below the escarpment, mist lies on the reeds: Lowmere.", "hollow": "Cold air and a far chiming: Bellglass Hollow.", "larkcross": "Cobbles and a bell tower where the roads cross: Larkcross."}
const GATE_NEWS := {"starwell": "The Starwell gate swings open for you.", "lowmere": "The escarpment gate swings open: the way down to Lowmere is yours.", "hollow": "The cold light shows you the way under the hill, into Bellglass Hollow."}
const WEATHER_NEWS := {"clear": "The sky clears over Bellwater.", "cloudy": "Clouds gather over the village.", "rain": "Rain begins to fall.", "mist": "Mist rolls in from the river."}


func _ready() -> void:
	get_tree().auto_accept_quit = false   # see _notification
	if config == null:
		config = ClientConfig.from_args(OS.get_cmdline_user_args())
	for w in config.warnings:
		push_warning(w)
	world = WorldBuilder.new()
	world.name = "World"
	add_child(world)
	world.build()
	world.add_child(sprite)
	overlay = TileOverlay.new()
	overlay.name = "Overlay"
	add_child(overlay)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.terrain_ray = world.ray_ground   # pointer hits stop at banks and hills
	rig.obstruction = world.camera_reach   # and the camera stays in front of rock
	add_child(rig)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.set_player_name(config.player_name)
	hud.minimap.state = state
	hud.minimap.path_tiles = world.path_tiles
	hud.minimap_clicked.connect(_request_move)
	hud.run_toggled.connect(_request_run)
	hud.chat_sent.connect(_send_chat)
	hud.quality_requested.connect(_set_quality)
	hud.equip_requested.connect(func(id: String) -> void: _wear("equip", id))
	hud.unequip_requested.connect(func(id: String) -> void: _wear("unequip", id))
	hud.trade_requested.connect(_trade)
	hud.bank_transfer_requested.connect(_bank_transfer)
	hud.bank_deposit_all_requested.connect(_bank_deposit_all)
	hud.dye_buy_requested.connect(func(id: String) -> void: _dye_sent(net.send_intent("buy_dye", id)))
	hud.dye_wear_requested.connect(func(id: String) -> void: _dye_sent(net.send_intent("wear_dye", id)))
	hud.exchange_join_requested.connect(func(token: String) -> void: _exchange_sent(net.send_exchange("exchange_join", token)))
	hud.exchange_cancel_requested.connect(func(token: String) -> void: _exchange_sent(net.send_exchange("exchange_cancel", token)))
	hud.exchange_offer_requested.connect(func(token: String, revision: int, id: String, count: int) -> void: _exchange_sent(net.send_exchange_offer(token, revision, id, count)))
	hud.exchange_confirm_requested.connect(func(token: String, revision: int) -> void: _exchange_sent(net.send_exchange_confirm(token, revision)))
	hud.gear_craft_requested.connect(func(id: String) -> void: _order("craft", id))
	hud.event_accepted.connect(func(id: String) -> void: _answer_event("event_accept", id))
	hud.event_dismissed.connect(func(id: String) -> void: _answer_event("event_dismiss", id))
	_set_quality(Quality.chosen(), false)
	hud.friend_add_requested.connect(func(n: String) -> void: _send_friend(true, n))
	hud.friend_remove_requested.connect(func(n: String) -> void: _send_friend(false, n))
	hud.accept_requested.connect(func(id: String) -> void: _send_quest("accept", id))
	hud.complete_requested.connect(func(id: String) -> void: _send_quest("complete", id))
	hud.set_counts({}, {})
	hud.journal.get_parent().add_child(workshop)
	hud.journal.get_parent().add_child(introduction)
	combat.visibility_changed.connect(func() -> void:
		if combat.visible:
			introduction.hide()
	)
	workshop.order.connect(_order)
	hud.journal.get_parent().add_child(splats)
	hud.journal.get_parent().move_child(splats, 0)   # splashes sit under every panel
	splats.camera = rig.camera
	splats.anchor = _impact_anchor
	hud.journal.get_parent().add_child(combat)
	combat.order.connect(_order)
	combat.impact.connect(splats.add_impact)
	combat.impact.connect(_react_to_impact)   # after the splash, so its wait is known
	hud.journal.visibility_changed.connect(func() -> void:
		if hud.journal.visible:
			workshop.close()
	)
	workshop.panel.visibility_changed.connect(func() -> void:
		if workshop.panel.visible and hud.journal.visible:
			hud.toggle_journal()
		_share_left_column()
	)
	hud.chat.collapsed_changed.connect(func(on: bool) -> void:
		if not on and workshop.panel.visible:
			workshop.close()
	)
	net = NetClient.new()
	net.name = "Net"
	add_child(net)
	var effects := preload("res://scripts/audio/combat_sfx.gd").new()
	sfx = effects
	combat.impact_cue.connect(effects.impact_cue)
	add_child(sfx)
	sfx.set_enabled(Sfx.load_enabled(), false)
	hud.set_sound(sfx.enabled)
	hud.sound_toggled.connect(func(on: bool) -> void: sfx.set_enabled(on))
	net.status_changed.connect(_on_status)
	net.state_received.connect(_on_state)
	net.server_error.connect(_on_server_error)
	net.chat_received.connect(_on_chat)
	if config.account_url != "":
		_open_account()
	elif config.show_title:
		get_window().title = "Bellwater"
		hud.hide()
		rig.set_process_unhandled_input(false)
		rig.set_process(false)
		welcome = Welcome.new()
		welcome.player.text = config.player_name
		welcome.enter.connect(_enter_village)
		add_child(welcome)
	else:
		_enter_village(config.player_name, false)


func _enter_village(chosen: String, show_guide: bool) -> void:
	if welcome != null:
		welcome.queue_free()
		welcome = null
	config.player_name = chosen
	_guide_requested = show_guide
	hud.show()
	rig.set_process(true)
	rig.set_process_unhandled_input(true)
	hud.set_player_name(chosen)
	net.start(config.url, chosen)
	get_window().title = "Bellwater \u2014 %s" % config.player_name


## Account pilot (editor QA harness only; config fields are set in code, never
## from the command line). The sign-in screen replaces the local selector.
## Nothing is typed for the player and nothing is remembered between launches.
## The generic capture, report and scripted-intent paths are switched off for
## the whole run so no name or password length can reach a file.
func _open_account() -> void:
	config.screenshot_path = ""
	config.report_path = ""
	config.auto_steps = PackedStringArray()
	get_window().title = "Bellwater 1"
	hud.hide()
	rig.set_process_unhandled_input(false)
	rig.set_process(false)
	account = AccountPanel.new()
	account.entered.connect(_enter_account)
	add_child(account)
	# Reject a bad target before touching the certificate file or the network.
	var problem := AccountGate.target_problem(config.account_url, config.account_host)
	if problem != "":
		account.gate.refuse(problem)
		return
	var ca := X509Certificate.new()
	if config.account_ca == "" or not FileAccess.file_exists(config.account_ca) or FileAccess.get_file_as_bytes(config.account_ca).is_empty() or ca.load(config.account_ca) != OK:
		# Fail closed: never fall back to another trust store.
		account.gate.refuse("The trusted certificate for this server could not be loaded.")
		return
	account.start(config.account_url, config.account_host, ca)


func _enter_account(you: String, ws: WebSocketPeer, first_state: Dictionary) -> void:
	if account != null:
		account.queue_free()
		account = null
	config.player_name = you
	hud.show()
	rig.set_process(true)
	rig.set_process_unhandled_input(true)
	hud.set_player_name(you)
	net.adopt(ws, config.account_url, you, first_state)
	get_window().title = "Bellwater 1 \u2014 %s" % you


func _exit_tree() -> void:
	get_tree().auto_accept_quit = true
	if net != null:
		net.shutdown()


func _process(delta: float) -> void:
	_elapsed += delta
	if config.screenshot_path != "" and not _captured and _elapsed >= config.screenshot_delay:
		_captured = true
		_capture.call_deferred()
	if config.quit_after > 0.0 and _elapsed >= config.quit_after:
		_quit(0)
	if welcome != null or account != null:
		return
	_sky_view_tag()
	_run_auto(delta)
	_keyboard_move()
	_update_hover()
	_npc_attend(delta)
	_update_peer_targets()


## Looking up at the sky from behind your villager would leave your own name
## floating among the stars; hide it until the view tilts back down.
func _sky_view_tag() -> void:
	var me: CharacterView = characters.get(state.you)
	if me == null:
		return
	var tag := _name_label(me)
	if tag != null:
		tag.visible = rig.look_up() < 2.0


## QA script (--auto=...): sends real intents through the same paths as clicks.
func _run_auto(delta: float) -> void:
	if not state.has_state or _auto_index >= config.auto_steps.size():
		return
	if _auto_wait > 0.0:
		_auto_wait -= delta
		return
	var parts := config.auto_steps[_auto_index].split(":")
	_auto_index += 1
	match parts[0]:
		"wait":
			_auto_wait = parts[1].to_float()
		"stop":
			net.send_stop()
		"journal":
			hud.toggle_journal()
		"gather":
			_request_gather(node_views.get(parts[1]))
		"move":
			_request_move(Vector2i(parts[1].to_int(), parts[2].to_int()))
		"accept", "complete":
			_send_quest(parts[0], parts[1])
		"fish", "forage":
			_request_activity(activity_views.get(parts[1]))


## Closing the window goes through _quit so audio is released first.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit(0)


func _quit(code: int) -> void:
	if _quitting:
		return
	_quitting = true
	if config.report_path != "":
		var me := state.local_player()
		_report["you"] = state.you
		_report["tick"] = state.tick
		_report["position"] = [me.get("x", -1), me.get("y", -1)]
		_report["action"] = me.get("action", "")
		_report["inventory"] = state.inventory
		_report["xp"] = state.xp
		_report["players"] = state.players.keys()
		_report["nodes_ready"] = state.nodes.keys().filter(func(k: String) -> bool: return state.nodes[k].ready)
		_report["connected"] = net.is_open()
		var f := FileAccess.open(config.report_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  "))
			f.close()
	var sounding := sfx != null and sfx.stop_all()
	if sounding or (welcome != null and welcome.music.playing):
		# The audio server frees a stopped playback on its next mix; quitting at
		# once leaks the title theme's WAV and playback (and effect voices).
		if welcome != null:
			welcome.music.stop()
		await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit(code)


# --- Networking --------------------------------------------------------------

func _on_status(status: String, detail: String) -> void:
	match status:
		"connecting":
			hud.set_connection("connecting", "Connecting\u2026")
		"open":
			hud.set_connection("connecting", "Joining as %s\u2026" % config.player_name)
		"waiting":
			var lost := state.has_state
			hud.set_connection("offline", "Reconnecting in %.0fs" % ceilf(net.retry_in))
			hud.show_banner("Connection lost \u2014 %s. Reconnecting\u2026" % detail if lost or _ever_connected else "Can't reach the village at %s \u2014 retrying (%s)" % [config.url, detail])
			if lost:
				hud.log_event("Connection lost. Your progress is kept by the server.", "warn")
			state.reset()
			_step_tick = -1
			workshop.refresh(state)
			sprite.refresh({})
			splats.clear()
			_sync_monsters()
			_show_progress({})
			for actor: CharacterView in characters.values():
				actor.set_server_state(actor.tile, "idle")
			overlay.clear_route()
			_gather_target = ""
		"offline":
			hud.set_connection("offline", "Offline")
			hud.show_banner("Disconnected: %s" % detail)
			if config.account_url != "" and get_tree().current_scene == self:
				# Account sessions never reconnect on their own: sign in again by hand.
				get_tree().create_timer(2.5).timeout.connect(get_tree().reload_current_scene)


func _on_state(s: Dictionary) -> void:
	var built := bool(state.project.get("complete", false))
	var joined := state.has_state
	var events := state.apply(s)
	if joined and not built and state.project.get("complete", false):
		hud.log_event("The ferry bell rings! " + state.project.perk, "gain")
	_report.states += 1
	for e: Dictionary in events:
		_report.events.append(e)
		if e.type == "first_state":
			_report.first_states += 1
	if _report.events.size() > 200:
		_report.events = _report.events.slice(-200)
	if events.is_empty() and not state.has_state:
		return
	# Rebuild stack labels before a newly reacquired item can pulse an old label.
	hud.set_counts(state.inventory, state.xp, state.skills)
	var rewards := PackedStringArray()
	var levels := PackedStringArray()
	var sounds: Array[String] = []   # each effect at most once per snapshot
	var earned := 0
	var completed := false
	for e: Dictionary in events:
		match e.type:
			"first_state":
				_ever_connected = true
				combat.reset_impacts()   # DEV-039: a new connection starts its own contacts
				hud.journal.reset_selection()   # a fresh reconnect opens on the active quest
				if _guide_requested:
					introduction.replay()
					_guide_requested = false
				hud.set_connection("connected", "Connected")
				hud.show_banner("")
				hud.set_player_name(state.you)
				hud.log_event("Welcome to Bellwater, %s." % state.you)
			"player_joined":
				hud.log_event("%s arrived in the village." % e.name)
			"player_left":
				hud.log_event("%s headed home." % e.name)
			"node_depleted":
				pass
			"node_regrown":
				pass
			"inventory_banked", "inventory_traded":
				hud.pulse_count(e.item)   # moved, not earned: no gain line or chime
			"exchange_opened":
				if e.phase == "incoming":
					hud.log_event("%s would like to exchange with you." % e.partner)
				else:
					hud.log_event("You invited %s to exchange." % e.partner)
			"dye_unlocked":
				hud.log_event("%s is yours: wear it from %s's window." % [e.name, state.clothier.get("name", "Iven")] if not state.clothier.is_empty() else "%s is yours." % e.name, "gain")
			"dye_changed":
				hud.log_event("You now wear %s." % _dye_name(e.id))
			"exchange_joined":
				hud.log_event("Exchange with %s open: choose what each of you gives." % e.partner)
			"exchange_closed":
				if e.settled:
					hud.log_event("Exchange complete: gave %s, received %s." % [ExchangePanel.describe(e.gave), ExchangePanel.describe(e.got)], "gain")
				else:
					hud.log_event("Exchange with %s closed. Nothing changed hands." % e.partner)
			"inventory_changed":
				if e.delta > 0:
					var label: String = Hud.ITEM_NAMES.get(e.item, e.item)
					rewards.append("+%d %s" % [e.delta, label])
					hud.pulse_count(e.item)
					if GAIN_SOUNDS.has(e.item) and not sounds.has(GAIN_SOUNDS[e.item]):
						sounds.append(GAIN_SOUNDS[e.item])
			"xp_changed":
				if e.delta > 0:
					var skill: String = _skill_name(e.skill)
					hud.log_event("+%d %s xp (%d total)" % [e.delta, skill, e.total], "gain")
					earned += int(e.delta)
			"weather_changed":
				hud.log_event(WEATHER_NEWS.get(e.to, "The weather turns."))
			"region_changed":
				hud.log_event(REGION_NEWS.get(e.to, "You walk on."))
			"gate_opened":
				hud.log_event(GATE_NEWS.get(e.id, GATE_NEWS.starwell), "gain")
			"friend_added":
				hud.log_event("%s is now your friend." % e.name, "gain")
			"friend_removed":
				hud.log_event("%s was removed from your friends." % e.name)
			"level_up":
				hud.log_event("%s reached level %d!" % [e.name, e.level], "gain")
				levels.append("%s %d" % [e.name, e.level])
				if not sounds.has("level"):
					sounds.append("level")
			"quest_status":
				match e.to:
					"active":
						hud.log_event("Quest started: %s" % e.title, "gain")
					"complete":
						hud.log_event("Quest complete: %s" % e.title, "gain")
						completed = true
					"available":
						hud.log_event("New quest available: %s" % e.title)
	if completed:
		rewards.insert(0, "Quest complete")
		if not sounds.has("level"):
			sounds.append("level")
	for id: String in sounds:
		sfx.play(id)
	if earned > 0:
		rewards.append("+%d XP" % earned)
	if not rewards.is_empty() or not levels.is_empty():
		var message := "   ".join(rewards)
		if not levels.is_empty():
			message += "\n" + "   ".join(levels)
		_popup(message, Color("c2f8c5") if completed else Color("ffe6a2"))
	_sync_nodes()
	_sync_activities()
	_sync_characters()
	_sync_monsters()
	hud.set_running(state.local_player().get("running", false))
	hud.set_equipment(_worn())
	hud.set_quests(state.quests, state.skills)
	hud.set_peers(state.players.size())
	hud.skills_panel.set_unlocks(state.nodes.values() + state.activities.values())
	_sync_world()
	_sync_event()
	_sync_merchant()
	_sync_bank()
	hud.exchange.refresh(state.exchange, state.inventory, state.tick)
	_sync_clothier()
	_sync_millrace()
	_thank_for_receipt()
	_sync_gear()
	workshop.refresh(state)
	sprite.refresh(state.encounter)
	_update_action_text()


func _set_quality(level: String, remember: bool = true) -> void:
	var used := Quality.apply(level, world, get_viewport())
	hud.set_quality(used.level)
	if remember:
		Quality.save_level(used.level)
		hud.log_event("Graphics set to %s." % Quality.TITLES[used.level])


## Shared sky, clock, weather and friends from the latest snapshot.
func _sync_world() -> void:
	world.set_world(state.world)
	hud.set_world(state.world)
	hud.set_region(state.region())
	world.set_gate_open(state.gate_open())
	world.set_south_gate_open(state.south_gate_open())
	world.set_hollow_gate_open(state.hollow_gate_open())
	if state.has_friends:
		var online: Array = []
		for n: String in state.friends:
			if state.players.has(n):
				online.append(n)
		hud.set_friends(Array(state.friends), online)
	for pname: String in characters:
		var label := _name_label(characters[pname])
		if label != null and pname != state.you:
			label.modulate = Minimap.FRIEND if state.friends.has(pname) else Color("edf5ff")


func _name_label(view: Node) -> Label3D:
	for c in view.get_children():
		if c is Label3D and not c is SpeechBubble:
			return c
	return null


## Shows a new server event offer once; an answered or withdrawn offer hides.
func _sync_event() -> void:
	var eid := str(state.event.get("id", ""))
	if eid != _event_pending:
		_event_pending = ""
	if eid == "":
		_event_answered = ""
		hud.show_event({})
	elif eid != _event_answered and not (hud.event_card.visible and hud.event_card.event_id == eid):
		hud.show_event(state.event)


func _answer_event(kind: String, id: String) -> void:
	_event_answered = id
	if id == str(state.event.get("id", "")) and net.send_intent(kind, id):
		_event_pending = id
	else:
		_event_answered = ""


## A rejected answer (full stack, storage failure) leaves the offer standing:
## forget the answer so the next snapshot that still carries it re-offers it.
func _event_rejected() -> void:
	if _event_pending != "":
		_event_answered = ""
		_event_pending = ""


## The workshop panel and the chat share the left column: opening the
## workshop folds the chat away, closing it restores what the player had.
func _share_left_column() -> void:
	if workshop.panel.visible:
		if not hud.chat.is_collapsed():
			_chat_was_open = true
			hud.chat.set_collapsed(true)
	elif _chat_was_open:
		_chat_was_open = false
		hud.chat.set_collapsed(false)


## Worn items by HUD slot from players[].gear (hand, trinket), falling back
## to the legacy equipped badge.
func _worn() -> Dictionary:
	var me := state.local_player()
	var gear: Dictionary = me.get("gear", {})
	var worn := {"trinket": gear.get("trinket", me.get("equipped", ""))}
	for slot: String in gear:
		if slot != "trinket":
			worn[Hud.SERVER_SLOTS.get(slot, slot)] = gear[slot]
	return worn


## DEV-015 gear: effect tooltips every snapshot, the crafting bench while open.
func _sync_gear() -> void:
	hud.set_gear_catalog(state.gear_recipes)
	if not hud.gear_panel.visible:
		return
	var levels := {}
	for row: Dictionary in state.skills:
		levels[row.id] = int(row.level)
	var owned := _kept_gear()
	hud.gear_panel.refresh(state.gear_recipes, state.inventory, levels, owned)


## Gear the character owns outside the satchel: worn pieces, the worn badge and
## anything put away in the strongbox. Each piece is limited to one copy, so
## the bench and the trader treat these as already owned.
func _kept_gear() -> Array:
	var me := state.local_player()
	var kept: Array = (me.get("gear", {}) as Dictionary).values()
	if str(me.get("equipped", "")) != "":
		kept.append(str(me.equipped))
	for id: String in state.bank.get("items", {}):
		if int(state.bank.items[id]) > 0 and not kept.has(id):
			kept.append(id)
	return kept


func _wear(kind: String, id: String) -> void:
	if not net.send_intent(kind, id):
		hud.log_event("Not connected.", "warn")


func _trade(kind: String, id: String) -> void:
	if state.merchant_by_id(hud.trader.merchant_id).is_empty() or not net.send_intent(kind, id):
		hud.log_event("The trader can't hear you right now.", "warn")
		return


func _sync_merchant() -> void:
	if state.merchant.is_empty():
		if merchant_view != null:
			merchant_view.queue_free()
			merchant_view = null
		_sync_other_merchants()
		_refresh_trader()
		return
	if merchant_view == null or merchant_view.merchant_id != str(state.merchant.id):
		if merchant_view != null:
			merchant_view.queue_free()
		merchant_view = MerchantView.new()
		world.add_child(merchant_view)
		merchant_view.setup(state.merchant)
	merchant_view.refresh(state.merchant)
	_sync_other_merchants()
	_refresh_trader()


## DEV-037: keeps one view per other trader and drops the ones that left.
func _sync_other_merchants() -> void:
	var seen := {}
	for m: Dictionary in state.other_merchants:
		var id := str(m.id)
		seen[id] = true
		var t := Vector2i(m.x, m.y)
		var view: Node3D = other_merchant_views.get(id)
		if view != null and view is ShopView and (view as ShopView).tile != t:
			view.queue_free()   # a window does not walk; rebuild it where it now is
			view = null
		if view == null:
			view = ShopView.new() if _serves_from_window(t) else MerchantView.new()
			world.add_child(view)
			view.call("setup", m)
			other_merchant_views[id] = view
		elif view is MerchantView:
			(view as MerchantView).refresh(m)
	for id: String in other_merchant_views.keys():
		if not seen.has(id):
			other_merchant_views[id].queue_free()
			other_merchant_views.erase(id)


## A trader whose tile is part of a building serves from a window.
static func _serves_from_window(t: Vector2i) -> bool:
	return Grid.is_town_block(t) or Grid.is_house(t)


## Keeps the open counter on the trader it was opened for; it closes if that
## trader leaves the snapshot, and never switches to another trader's stock.
func _refresh_trader() -> void:
	if hud.trader.visible:
		hud.trader.refresh(state.merchant_by_id(hud.trader.merchant_id), state.inventory, _kept_gear())


func _pick_merchant(screen_pos: Vector2) -> bool:
	return _merchant_at(screen_pos) != ""


## The id of the trader under the cursor, the nearest one when two line up.
func _merchant_at(screen_pos: Vector2) -> String:
	var best := ""
	var best_d := INF
	var views: Dictionary = other_merchant_views.duplicate()
	if merchant_view != null:
		views[merchant_view.merchant_id] = merchant_view
	for id: String in views:
		var view: Node3D = views[id]
		if not is_instance_valid(view) or view.is_queued_for_deletion() or state.merchant_by_id(id).is_empty():
			continue
		var point: Vector3 = view.call("aim_point")
		if _aimed_at(screen_pos, point, 0.6):
			var d := rig.camera.global_position.distance_to(point)
			if d < best_d:
				best = id
				best_d = d
	return best


# --- DEV-008 strongbox ---------------------------------------------------------

func _sync_bank() -> void:
	if state.bank.is_empty():
		if strongbox_view != null:
			strongbox_view.queue_free()
			strongbox_view = null
		hud.bank.refresh({}, state.inventory, false)
		_bank_on_arrival = false
		return
	if strongbox_view == null or strongbox_view.tile != state.bank_tile():
		if strongbox_view != null:
			strongbox_view.queue_free()
		strongbox_view = StrongboxView.new()
		world.add_child(strongbox_view)
		strongbox_view.setup(state.bank_tile())
	if _bank_on_arrival and state.at_bank():
		_bank_on_arrival = false
		hud.bank.open(state.bank, state.inventory, true)
	elif hud.bank.visible:
		hud.bank.refresh(state.bank, state.inventory, state.at_bank())


## A click on the chest: open it here, or walk to its tile first.
func open_strongbox() -> void:
	if state.bank.is_empty():
		return
	if state.at_bank():
		hud.bank.open(state.bank, state.inventory, true)
		return
	var t := state.bank_tile()
	if net.send_move(t):
		_bank_on_arrival = true
		_gather_target = ""
		var me := state.local_player()
		overlay.set_route(Grid.find_path(Vector2i(me.x, me.y), t, state.blocked_tiles()))
		overlay.pulse(t, TileOverlay.ROUTE)


func _pick_strongbox(screen_pos: Vector2) -> bool:
	if strongbox_view == null:
		return false
	return _aimed_at(screen_pos, strongbox_view.aim_point(), 0.4)


func _bank_transfer(kind: String, id: String, count: int, revision: int) -> void:
	if not net.send_bank(kind, id, count, revision):
		hud.log_event("Your strongbox can't be reached right now.", "warn")


func _bank_deposit_all(revision: int) -> void:
	if not net.send_deposit_all(revision):
		hud.log_event("Your strongbox can't be reached right now.", "warn")


# --- DEV-026 clothier ----------------------------------------------------------

func _sync_clothier() -> void:
	if state.clothier.is_empty():
		if clothier_view != null:
			clothier_view.queue_free()
			clothier_view = null
		hud.clothier.refresh({}, 0, "home", false, {})
		_clothier_on_arrival = false
		return
	if clothier_view == null or clothier_view.tile != state.clothier_tile():
		if clothier_view != null:
			clothier_view.queue_free()
		clothier_view = ClothierView.new()
		world.add_child(clothier_view)
		clothier_view.setup(state.clothier)
	if _clothier_on_arrival and state.at_clothier():
		_clothier_on_arrival = false
		_open_dye_book()
	elif hud.clothier.visible:
		hud.clothier.refresh(state.clothier, int(state.inventory.get("marks", 0)), _my_dye(), state.at_clothier(), _quest_titles())


func _open_dye_book() -> void:
	hud.clothier.open(state.clothier, int(state.inventory.get("marks", 0)), _my_dye(), state.at_clothier(), _quest_titles())
	_npc_say("iven", "greet")


func _my_dye() -> String:
	return str(state.local_player().get("dye", "home"))


func _quest_titles() -> Dictionary:
	var titles := {}
	for q: Dictionary in state.quests:
		titles[q.id] = str(q.get("title", q.id))
	return titles


func _dye_name(id: String) -> String:
	for o: Dictionary in state.clothier.get("options", []):
		if o.id == id:
			return str(o.name)
	return id.capitalize()


## A click on Iven's window: open the dye book here, or walk to the window
## first. Browsing is allowed from anywhere; buying and wearing need the tile.
func open_clothier() -> void:
	if state.clothier.is_empty():
		return
	if state.at_clothier():
		_open_dye_book()
		return
	var t := state.clothier_tile()
	if net.send_move(t):
		_clothier_on_arrival = true
		_gather_target = ""
		var me := state.local_player()
		overlay.set_route(Grid.find_path(Vector2i(me.x, me.y), t, state.blocked_tiles()))
		overlay.pulse(t, TileOverlay.ROUTE)


func _pick_clothier(screen_pos: Vector2) -> bool:
	if clothier_view == null:
		return false
	return _aimed_at(screen_pos, clothier_view.aim_point(), 0.55)


func _dye_sent(ok: bool) -> void:
	if not ok:
		hud.clothier.release("Not connected.")


# --- DEV-008 exchange ----------------------------------------------------------

## Only when the server says it settles exchanges (state.exchanges_enabled).
func _exchanges_enabled() -> bool:
	return state.exchanges_enabled


## Another villager standing on this tile, or "".
func _peer_at(t: Vector2i) -> String:
	for pname: String in state.players:
		if pname != state.you and Vector2i(state.players[pname].x, state.players[pname].y) == t:
			return pname
	return ""


## Why an exchange with this villager can't start now, or "" when it can.
## The server checks again; this only explains before anything is sent.
func exchange_blocker(peer: String) -> String:
	var me := state.local_player()
	var them: Dictionary = state.players.get(peer, {})
	if me.is_empty() or them.is_empty():
		return "%s is not here." % peer
	if not state.exchange.is_empty():
		return "Finish your current exchange first."
	if not Grid.is_adjacent(Vector2i(me.x, me.y), Vector2i(them.x, them.y)):
		return "Stand beside %s to offer an exchange." % peer
	if me.action != "idle":
		return "Finish what you are doing first."
	if them.action != "idle":
		return "%s is busy." % peer
	return ""


## A click on another villager: invite them when standing beside them,
## otherwise walk to the nearest free tile beside them (no invite on arrival).
func offer_exchange(peer: String) -> void:
	var why := exchange_blocker(peer)
	if why == "":
		if not net.send_exchange_invite(peer):
			hud.log_event("Not connected.", "warn")
		return
	var me := state.local_player()
	var them: Dictionary = state.players.get(peer, {})
	if not me.is_empty() and not them.is_empty() and state.exchange.is_empty() and not Grid.is_adjacent(Vector2i(me.x, me.y), Vector2i(them.x, them.y)):
		var route := Grid.approach_path(Vector2i(me.x, me.y), Vector2i(them.x, them.y), state.blocked_tiles())
		if not route.is_empty() and net.send_move(route[-1]):
			_gather_target = ""
			overlay.set_route(route)
			overlay.pulse(route[-1], TileOverlay.ROUTE)
	hud.log_event(why, "warn")


func _exchange_sent(ok: bool) -> void:
	if not ok:
		hud.exchange.release("Not connected.")


func _send_chat(channel: String, text: String) -> void:
	if not state.has_friends:
		hud.add_chat(channel, "Bellwater", "Chat is not available on this server yet.")
		return
	if not net.send_chat(channel, text):
		hud.log_event("Message not sent: offline.", "warn")


func _send_friend(add: bool, friend_name: String) -> void:
	if not state.has_friends or not net.send_friend(add, friend_name):
		hud.log_event("Friends are not available on this server yet.", "warn")


func _on_chat(channel: String, from: String, text: String) -> void:
	hud.add_chat(channel, from, text, from == state.you)
	if channel == "local" and characters.has(from):
		SpeechBubble.say(characters[from], text)


func _on_server_error(code: String, message: String) -> void:
	_report.errors.append({"code": code, "message": message})
	hud.journal.clear_pending()
	hud.log_event(message if message != "" else code, "warn")
	if code == "hello":
		hud.show_banner(message)
	hud.bank.release(message if message != "" else "Your strongbox changed. Try again.")
	hud.exchange.release(message if message != "" else "The exchange changed. Check the offers again.")
	hud.clothier.release(message if message != "" else "Iven could not do that.")
	if code in ["busy", "invalid", "storage"]:
		_gather_target = ""
		overlay.clear_route()
		_event_rejected()


# --- State -> scene ----------------------------------------------------------

func _sync_nodes() -> void:
	for nid: String in state.nodes:
		var n: Dictionary = state.nodes[nid]
		var view: ResourceNodeView = node_views.get(nid)
		if view == null:
			view = ResourceNodeView.new()
			world.add_child(view)
			view.setup(nid, n.kind, Vector2i(n.x, n.y), n.ready, n.get("item", ""))
			node_views[nid] = view
		else:
			view.set_ready_state(n.ready)
	for nid: String in node_views.keys():
		if not state.nodes.has(nid):
			node_views[nid].queue_free()
			node_views.erase(nid)


func _sync_characters() -> void:
	for pname: String in state.players:
		var p: Dictionary = state.players[pname]
		var view: CharacterView = characters.get(pname)
		if view == null:
			view = CharacterView.new()
			world.add_child(view)
			view.setup(pname, pname == state.you, Vector2i(p.x, p.y))
			GearView.new().attach(view)
			characters[pname] = view
			if pname == state.you:
				rig.target = view
				world.occlusion.villager = view   # the camera line ends at the villager, not past them
		view.set_server_state(Vector2i(p.x, p.y), p.action)
		view.running = p.get("running", false)
		view.set_dye(str(p.get("dye", "home")))
		view.set_work(p.gather, p.craft_id)
		# MOTION-14: a finished harvest settles only when the server names this
		# player's own harvest_id for that node on this tick, never from depletion.
		var done_at := view.harvest_node()
		if done_at != "":
			view.confirm_harvest(str(p.get("harvest_id", "")) == done_at)
		var gear := p.get("gear", {}) as Dictionary
		if gear.is_empty() and str(p.get("equipped", "")) != "":
			gear = {"trinket": p.equipped}
		(view.get_node("Gear") as GearView).apply(gear)
		var monster: Dictionary = state.monsters.get(p.monster_id, {})
		view.set_technique(p.technique, monster.get("recovery", 0))
		if not monster.is_empty():
			view.gather_target = Grid.tile_to_world(Vector2i(monster.x, monster.y))
			view.guarding = monster.guarding
		elif p.action == "duel" and not state.encounter.is_empty():
			view.gather_target = sprite.global_position
			view.guarding = state.encounter.guarding
	for pname: String in characters.keys():
		if not state.players.has(pname):
			characters[pname].queue_free()
			characters.erase(pname)
	var me := state.local_player()
	if not me.is_empty():
		var tile := Vector2i(me.x, me.y)
		overlay.trim_route(tile)
		if me.action == "idle":
			overlay.clear_route()
			if _gather_target != "" and characters.has(state.you) and not characters[state.you].is_moving():
				_gather_target = ""


## Match each character to the server's target. Older snapshots only report
## the action, so they still fall back to a nearby ready resource.
func _update_peer_targets() -> void:
	for pname: String in characters:
		var view: CharacterView = characters[pname]
		if view.action != "gather":
			continue
		var work: Dictionary = state.players.get(pname, {}).get("gather", {})
		var target_id: String = work.get("id", _gather_target if pname == state.you else "")
		if activity_views.has(target_id):
			var activity: ActivityView = activity_views[target_id]
			view.gather_target = activity.global_position
			view.gather_kind = "fish" if activity.skill == "fishing" else "herb"
			continue
		var best: ResourceNodeView = node_views.get(target_id)
		if best == null or not Grid.is_adjacent(best.tile, view.tile):
			best = null
			for nid: String in node_views:
				var nv: ResourceNodeView = node_views[nid]
				if Grid.is_adjacent(nv.tile, view.tile) and nv.ready_state:
					best = nv
					break
		if best != null:
			view.gather_target = best.global_position
			view.gather_kind = best.kind
			if view.consume_impact():
				best.nudge()
				sfx.play("chop" if best.kind == "tree" else "mine", best.global_position)
			continue
		# Activities (fishing pool, herb patch) use the same "gather" action.
		var spot: ActivityView = activity_views.get(target_id)
		if spot == null:
			for aid: String in activity_views:
				var av: ActivityView = activity_views[aid]
				if av.tile == view.tile or Grid.is_adjacent(av.tile, view.tile):
					spot = av
					break
		if spot != null:
			view.gather_target = spot.global_position
			view.gather_kind = "fish" if spot.skill == "fishing" else "herb"


func _show_progress(work: Dictionary) -> void:
	hud.set_gather_progress(work)


func _node_title(nv: ResourceNodeView) -> String:
	return state.nodes.get(nv.node_id, {}).get("name", ResourceNodeView.display_name(nv.kind))


func _resource_hint(data: Dictionary) -> String:
	if not data.has("steps") or not data.has("skill"):
		return ""
	return "\n%s level %d   +%d XP   %.2f s" % [str(data.skill).capitalize(),
		int(data.get("level", 1)), int(data.get("xp", 0)), int(data.steps) * 0.25]


func _can_gather(data: Dictionary, at: Vector2i) -> bool:
	var required := int(data.get("level", 1))
	if required <= 1:
		return true
	var skill: String = data.get("skill", "")
	for row: Dictionary in state.skills:
		if row.id == skill and int(row.level) >= required:
			return true
	hud.log_event("Requires level %d %s." % [required, skill.capitalize()], "warn")
	overlay.pulse(at, TileOverlay.BLOCKED)
	return false


func _update_action_text() -> void:
	var me := state.local_player()
	_show_progress(me.get("gather", {}))
	if me.is_empty():
		hud.set_action("bell", "Waiting for the village\u2026")
		return
	match me.action:
		"walk":
			if _gather_target != "" and node_views.has(_gather_target):
				var nv: ResourceNodeView = node_views[_gather_target]
				hud.set_action("axe" if nv.kind == "tree" else "pick", "Heading to the %s" % _node_title(nv).to_lower())
			else:
				hud.set_action("bell", "Walking")
		"craft":
			for r: Dictionary in state.gear_recipes:
				if r.id == me.get("craft_id", ""):
					hud.set_action(str(Hud.ITEM_GLYPHS.get(r.id, "smithing")), "Crafting %s at the workbench" % r.name)
					return
			hud.set_action("bell", "Working at the village workshop")
		"duel":
			if state.monsters.has(me.monster_id):
				hud.set_action("bell", "Facing %s   [Esc] Retreat" % state.monsters[me.monster_id].name)
				return
			var e := state.encounter
			var prompt := "Listen to the reed sprite"
			if not e.is_empty() and e.opponent == state.you:
				if e.guarding:
					prompt = "Guard raised"
				elif e.pulse_in <= e.guard_steps:
					prompt = "Guard now   [Space]"
			hud.set_action("bell", prompt)
		"gather":
			var work: Dictionary = me.get("gather", {})
			if not work.is_empty():
				var target: Dictionary = state.nodes.get(work.id, state.activities.get(work.id, {}))
				var verbs := {"mining": "Mining", "woodcutting": "Chopping", "fishing": "Fishing at", "foraging": "Picking"}
				var icons := {"mining": "pick", "woodcutting": "axe", "fishing": "fish", "foraging": "herb"}
				var task := "%s %s" % [verbs.get(work.skill, "Gathering"), target.get("name", work.id)]
				hud.set_action(icons.get(work.skill, "bell"), task)
				return
			if activity_views.has(_gather_target):
				var av: ActivityView = activity_views[_gather_target]
				hud.set_action("fish" if av.skill == "fishing" else "herb", ("Fishing at the %s\u2026" if av.skill == "fishing" else "Foraging %s\u2026") % av.display.to_lower())
				return
			var kind := "tree"
			if node_views.has(_gather_target):
				kind = node_views[_gather_target].kind
			elif characters.has(state.you):
				kind = characters[state.you].gather_kind
			hud.set_action("axe" if kind == "tree" else "pick", "Chopping alder\u2026" if kind == "tree" else "Mining russet ore\u2026")
		_:
			hud.set_action("bell", "Idle \u2014 click the world to act")


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if welcome != null or account != null or _editing_text():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_W, KEY_UP:
				_keyboard_step(Vector2.UP)
			KEY_S, KEY_DOWN:
				_keyboard_step(Vector2.DOWN)
			KEY_A, KEY_LEFT:
				_keyboard_step(Vector2.LEFT)
			KEY_D, KEY_RIGHT:
				_keyboard_step(Vector2.RIGHT)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# The open journal holds the field: a click beside it neither walks nor strikes.
		if hud.modal_name() != "":
			_press_pos = Vector2(-1e6, -1e6)
		elif event.pressed:
			_press_pos = event.position
		elif _press_pos.distance_to(event.position) < 8.0:
			_click(event.position, event.shift_pressed, event.ctrl_pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if net.send_stop():
					overlay.clear_route()
					_gather_target = ""
					hud.log_event("Stopped.")
			KEY_H:
				if introduction.visible:
					introduction.hide()
				elif not combat.visible:
					introduction.replay()
			KEY_M:
				combat.toggle(state)
			KEY_1, KEY_2, KEY_3, KEY_4:
				combat.choose(Encounter.MOVES[event.keycode - KEY_1])
			KEY_B:
				workshop.toggle()
			KEY_SPACE:
				if not combat.ward():   # Ward in a creature duel, otherwise the reed sprite guard
					workshop.guard()
			KEY_J:
				hud.toggle_journal()
			KEY_G:
				hud.gear_panel.toggle()
				_sync_gear()
			KEY_EQUAL:
				if event.ctrl_pressed:
					_scale_ui(0.1)
			KEY_MINUS:
				if event.ctrl_pressed:
					_scale_ui(-0.1)


func _order(kind: String, id: String) -> void:
	if not state.has_state:
		return
	if kind == "guard":
		net.send_guard()
		return
	if not net.send_intent(kind, id):
		return
	_gather_target = ""
	overlay.clear_route()
	if not kind in ["craft", "challenge", "contribute", "engage"]:
		return
	var station := state.workshop
	if kind == "engage":
		station = state.monsters.get(id, {})
	elif kind == "challenge":
		station = state.encounter
	elif kind == "contribute":
		station = state.project
	else:
		for row: Dictionary in state.recipes + state.gear_recipes:
			if row.id == id:
				station = row
				break
	var me := state.local_player()
	if station.is_empty() or me.is_empty():
		return
	var start := Vector2i(me.x, me.y)
	var goal := Vector2i(station.x, station.y)
	if kind in ["challenge", "engage"]:
		overlay.set_route(Grid.approach_path(start, goal, state.blocked_tiles()))
	else:
		overlay.set_route(Grid.find_path(start, goal, state.blocked_tiles()))
	overlay.pulse(goal, Hud.GOLD)


func _click(screen_pos: Vector2, shift := false, ctrl := false) -> void:
	if workshop.contains(screen_pos):
		return
	if not state.has_state:
		hud.log_event("Not connected yet \u2014 hold on a moment.", "warn")
		return
	_bank_on_arrival = false   # any new click replaces a walk to the strongbox
	_clothier_on_arrival = false
	var trader_id := _merchant_at(screen_pos)
	if trader_id != "":
		hud.trader.open(state.merchant_by_id(trader_id), state.inventory, _kept_gear())
		_npc_say(trader_id, "greet")
		return
	if _pick_strongbox(screen_pos):
		open_strongbox()
		return
	if _pick_clothier(screen_pos):
		open_clothier()
		return
	var mid := _pick_monster(screen_pos)
	if mid != "" and mid == combat.engaged():
		combat.strike(shift, ctrl)   # Quick, Shift: Power, Ctrl: Spark
		return
	if mid != "":
		var sealed := Encounter.locked_hint(state.monsters[mid], state)
		if sealed != "":
			hud.log_event(sealed, "warn")
		elif state.monsters[mid].phase == "ready":
			_order("engage", mid)
		return
	var nv := _pick_node(screen_pos)
	if nv != null:
		_request_gather(nv)
		return
	var av := _pick_activity(screen_pos)
	if av != null:
		_request_activity(av)
		return
	var gp: Variant = _visible_ground(screen_pos)
	if gp == null:
		return
	var t := Grid.world_to_tile(gp)
	var peer := _peer_at(t)
	if peer != "" and _exchanges_enabled():
		offer_exchange(peer)
		return
	_request_move(t)


func _request_move(t: Vector2i) -> void:
	if not state.has_state:
		return
	var tiles := state.node_tiles()
	if tiles.has(t):
		_request_gather(node_views.get(tiles[t]))
		return
	var acts := state.activity_tiles()
	if acts.has(t):
		_request_activity(activity_views.get(acts[t]))
		return
	if not Grid.is_walkable(t, state.blocked_tiles()):
		overlay.pulse(t, TileOverlay.BLOCKED)
		hud.log_event("You can't walk there." if Grid.in_bounds(t) else "That's beyond the village fence.", "warn")
		return
	if net.send_move(t):
		_gather_target = ""
		var me := state.local_player()
		overlay.set_route(Grid.find_path(Vector2i(me.x, me.y), t, state.blocked_tiles()))
		overlay.pulse(t, TileOverlay.ROUTE)


func _request_gather(nv: ResourceNodeView) -> void:
	if nv == null:
		return
	if not nv.ready_state:
		hud.log_event("That %s is regrowing." % _node_title(nv).to_lower(), "warn")
		overlay.pulse(nv.tile, TileOverlay.BLOCKED)
		return
	if not _can_gather(state.nodes[nv.node_id], nv.tile):
		return
	if net.send_gather(nv.node_id):
		_gather_target = nv.node_id
		var me := state.local_player()
		overlay.set_route(Grid.approach_path(Vector2i(me.x, me.y), nv.tile, state.blocked_tiles()))
		overlay.pulse(nv.tile, Color(1.0, 0.8, 0.35, 0.9))


func _pick_node(screen_pos: Vector2) -> ResourceNodeView:
	var origin := rig.camera.project_ray_origin(screen_pos)
	var dir := rig.camera.project_ray_normal(screen_pos)
	var best: ResourceNodeView = null
	var best_d := 0.45
	var ground := INF
	var measured := false   # march the terrain only once something is near the ray
	for nid: String in node_views:
		var nv: ResourceNodeView = node_views[nid]
		if nv.ray_distance(origin, dir, world.occlusion.cleared) >= best_d:
			continue
		if not measured:
			ground = _sight(origin, dir) + PICK_GROUND_MARGIN
			measured = true
		var d := nv.ray_distance(origin, dir, world.occlusion.cleared, ground)   # never through the see-through channel or the ground
		if d < best_d:
			best_d = d
			best = nv
	if best == null:
		var gp: Variant = _visible_ground(screen_pos)
		if gp != null:
			var tiles := state.node_tiles()
			var t := Grid.world_to_tile(gp)
			if tiles.has(t):
				best = node_views.get(tiles[t])
	return best


## `at` stands in for the pointer (headless tests have none).
func _update_hover(at: Variant = null) -> void:
	var mouse: Vector2 = get_viewport().get_mouse_position() if at == null else at
	if introduction.visible and introduction.get_global_rect().has_point(mouse):
		hud.hide_tooltip()
		overlay.hide_hover()
		return
	if (combat.visible and combat.get_global_rect().has_point(mouse)) or workshop.contains(mouse) or hud.is_over_ui(mouse) or rig.camera == null:
		_set_hovered(null)
		overlay.hide_hover()
		hud.hide_tooltip()
		return
	var over_box := state.has_state and _pick_strongbox(mouse)
	if strongbox_view != null:
		strongbox_view.set_hovered(over_box)
	if over_box:
		_set_hovered(null)
		overlay.hide_hover()
		hud.show_tooltip("Open your strongbox" if state.at_bank() else "Walk to your strongbox", mouse)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	var over_window := state.has_state and not over_box and _pick_clothier(mouse)
	if clothier_view != null:
		clothier_view.set_hovered(over_window)
	if over_window:
		_set_hovered(null)
		overlay.hide_hover()
		hud.show_tooltip("Browse %s's colours" % state.clothier.name if state.at_clothier() else "Walk to %s's window" % state.clothier.name, mouse)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	var over_trader := _merchant_at(mouse) if state.has_state and not over_window else ""
	for id: String in other_merchant_views:
		var shop: Node3D = other_merchant_views[id]
		if shop is ShopView:
			(shop as ShopView).set_hovered(id == over_trader)
	if over_trader != "":
		_set_hovered(null)
		overlay.hide_hover()
		hud.show_tooltip("Trade with %s" % state.merchant_by_id(over_trader).name, mouse)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	var mid := _pick_monster(mouse)
	if mid != "":
		_set_hovered(null)
		overlay.hide_hover()
		var m: Dictionary = state.monsters[mid]
		var hint: String = "Challenge " + m.name if m.phase == "ready" else m.name + " vs " + m.opponent
		if mid == combat.engaged():
			hint = "Click: Quick   Shift+click: Power   Ctrl+click: Spark   Space: Ward"
		var sealed := Encounter.locked_hint(m, state)
		if sealed != "":
			hint = sealed
		hud.show_tooltip(hint + "   [M] Field guide", mouse)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	var nv := _pick_node(mouse) if state.has_state else null
	_set_hovered(nv)
	if nv != null:
		overlay.hide_hover()
		var status := "" if nv.ready_state else "  (regrowing)"
		hud.show_tooltip("%s %s%s" % [ResourceNodeView.verb(nv.kind), _node_title(nv), status] + _resource_hint(state.nodes[nv.node_id]), mouse)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	var av := _pick_activity(mouse) if state.has_state else null
	for aid: String in activity_views:
		activity_views[aid].set_hovered(activity_views[aid] == av)
	if av != null:
		overlay.hide_hover()
		hud.show_tooltip("%s %s%s" % [av.verb(), av.display, "" if av.ready_state else "  (recovering)"] + _resource_hint(state.activities[av.activity_id]), mouse)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	var gp: Variant = _visible_ground(mouse)
	if gp == null:
		overlay.hide_hover()
		hud.hide_tooltip()
		return
	var t := Grid.world_to_tile(gp)
	if not Grid.in_bounds(t):
		overlay.hide_hover()
		hud.hide_tooltip()
		return
	var walkable := Grid.is_walkable(t, state.blocked_tiles())
	overlay.show_hover(t, walkable)
	var peer := _peer_at(t)
	if peer != "":
		var hint := ""
		if _exchanges_enabled():
			var why := exchange_blocker(peer)
			hint = "   Offer an exchange" if why == "" else "   " + why
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		hud.show_tooltip(peer + hint, mouse)
	elif not walkable:
		hud.show_tooltip("Blocked" if not Grid.is_house(t) else "Cottage", mouse)
	else:
		hud.hide_tooltip()


func _set_hovered(nv: ResourceNodeView) -> void:
	if _hovered_node == nv:
		return
	if _hovered_node != null and is_instance_valid(_hovered_node):
		_hovered_node.set_hovered(false)
	_hovered_node = nv
	if nv != null:
		nv.set_hovered(true)


func _scale_ui(step: float) -> void:
	var w := get_window()
	w.content_scale_factor = clampf(w.content_scale_factor + step, 0.75, 1.75)
	hud.log_event("Interface scale %d%%" % roundi(w.content_scale_factor * 100.0))


# --- Feedback ------------------------------------------------------------------

func _popup(text: String, color: Color) -> void:
	var me: CharacterView = characters.get(state.you)
	if me == null:
		return
	if is_instance_valid(_reward):
		_reward.queue_free()
	var l := Label3D.new()
	_reward = l
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.00087
	l.font_size = 21
	l.outline_size = 7
	l.modulate = color
	l.outline_modulate = Color(0.15, 0.1, 0.05, 0.9)
	l.render_priority = 3
	world.add_child(l)
	l.global_position = me.global_position + Vector3(0, 2.75, 0)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "global_position:y", l.global_position.y + 0.8, 1.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 1.3).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(config.screenshot_path)
	print("Screenshot %s -> %s" % ["saved" if err == OK else "failed (%d)" % err, config.screenshot_path])
	_quit(0 if err == OK else 1)


# --- Quests, skills and activities ---------------------------------------------

func _skill_name(id: String) -> String:
	for s: Dictionary in state.skills:
		if s.id == id:
			return s.name
	return Hud.SKILL_NAMES.get(id, id.capitalize())


func _send_quest(kind: String, id: String) -> void:
	var q := state.quest(id)
	var allowed: bool = (kind == "accept" and q.get("status") == "available") or (kind == "complete" and q.get("status") == "active")
	if not allowed or not net.send_intent(kind, id):
		hud.journal.clear_pending()
		hud.log_event("That quest can't be %s right now." % ("accepted" if kind == "accept" else "completed"), "warn")


func _sync_activities() -> void:
	for aid: String in state.activities:
		var a: Dictionary = state.activities[aid]
		var view: ActivityView = activity_views.get(aid)
		if view == null:
			view = ActivityView.new()
			world.add_child(view)
			view.setup(a)
			activity_views[aid] = view
		else:
			view.set_ready_state(a.ready)
	for aid: String in activity_views.keys():
		if not state.activities.has(aid):
			activity_views[aid].queue_free()
			activity_views.erase(aid)


func _request_activity(av: ActivityView) -> void:
	if av == null:
		return
	if not av.ready_state:
		hud.log_event("%s needs a moment to recover." % av.display, "warn")
		overlay.pulse(av.tile, TileOverlay.BLOCKED)
		return
	if not _can_gather(state.activities[av.activity_id], av.tile):
		return
	if net.send_intent(av.intent(), av.activity_id):
		_gather_target = av.activity_id
		var me := state.local_player()
		var start := Vector2i(me.x, me.y)
		# The server blocks activity tiles and always ends adjacent to them.
		overlay.set_route(Grid.approach_path(start, av.tile, state.blocked_tiles()))
		overlay.pulse(av.tile, Color(0.6, 0.9, 1.0, 0.9))


func _pick_activity(screen_pos: Vector2) -> ActivityView:
	var origin := rig.camera.project_ray_origin(screen_pos)
	var dir := rig.camera.project_ray_normal(screen_pos)
	var best: ActivityView = null
	var best_d := 0.45
	var ground := INF
	var measured := false
	for aid: String in activity_views:
		var av: ActivityView = activity_views[aid]
		if av.ray_distance(origin, dir) >= best_d:
			continue
		if not measured:
			ground = _sight(origin, dir) + PICK_GROUND_MARGIN
			measured = true
		var d := av.ray_distance(origin, dir, ground)
		if d < best_d:
			best_d = d
			best = av
	return best


func _sync_monsters() -> void:
	combat.refresh(state)
	for id: String in monster_views.keys():
		if not state.monsters.has(id):
			monster_views[id].queue_free()
			monster_views.erase(id)
	for id: String in state.monsters:
		var m: Dictionary = state.monsters[id]
		var model: MonsterView = monster_views.get(id)
		if model == null:
			model = MonsterView.new()
			world.add_child(model)
			model.setup(id)
			monster_views[id] = model
		var opponent: CharacterView = characters.get(m.opponent)
		var source := opponent.global_position if opponent != null else Vector3.ZERO
		model.refresh(m, source, state.players.get(m.opponent, {}).get("technique", ""))


var _sight_ray := [-1, Vector3.INF, Vector3.INF, INF]   # frame, origin, dir, distance

## The ground under the pointer, or null when a wall, roof or cottage hides
## it: a click or hover never reaches a tile, node or activity out of sight.
func _visible_ground(screen_pos: Vector2) -> Variant:
	var gp: Variant = rig.ground_point(screen_pos)
	if gp == null:
		return null
	var origin := rig.camera.project_ray_origin(screen_pos)
	var dir := rig.camera.project_ray_normal(screen_pos)
	if _sight(origin, dir) + 0.05 < origin.distance_to(gp):
		return null
	return gp


## World.ray_sight for a pointer ray, measured once however many targets
## (trader, strongbox, window, monsters, nodes, activities) test against it.
func _sight(origin: Vector3, dir: Vector3) -> float:
	var frame := Engine.get_process_frames()   # buildings fade from frame to frame
	if _sight_ray[0] != frame or _sight_ray[1] != origin or _sight_ray[2] != dir:
		_sight_ray = [frame, origin, dir, world.ray_sight(origin, dir)]
	return _sight_ray[3]


## True when the pointer ray passes within radius of point before anything
## hides it (ground, ridge wall or an unfaded building: World.ray_sight).
func _aimed_at(screen_pos: Vector2, point: Vector3, radius: float) -> bool:
	var origin := rig.camera.project_ray_origin(screen_pos)
	var dir := rig.camera.project_ray_normal(screen_pos)
	var offset := point - origin
	var along := offset.dot(dir)
	if along <= 0 or offset.cross(dir).length() >= radius:
		return false
	return along <= _sight(origin, dir) + PICK_GROUND_MARGIN


func _pick_monster(screen_pos: Vector2) -> String:
	if monster_views.is_empty():
		return ""
	for id: String in monster_views:
		var model: MonsterView = monster_views[id]
		if model.visible and _aimed_at(screen_pos, model.aim_point(), 0.55):
			return id
	return ""


func _editing_text() -> bool:
	var field := get_viewport().gui_get_focus_owner()
	return field is LineEdit or field is TextEdit


func _keyboard_move() -> void:
	if not state.has_state or _step_tick == state.tick or _editing_text() or hud.blocks_gameplay_input() or not get_window().has_focus():
		return
	var direction := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		direction.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		direction.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		direction.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		direction.x += 1
	if direction != Vector2.ZERO:
		_keyboard_step(direction)


func _keyboard_step(direction: Vector2) -> void:
	if not state.has_state or _step_tick == state.tick or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_ALT):
		return
	var me := state.local_player()
	if me.is_empty():
		return
	_step_tick = state.tick
	var world_dir := direction.rotated(-deg_to_rad(rig.yaw))
	var step := Vector2i(signi(roundi(world_dir.x)), 0) if absf(world_dir.x) > absf(world_dir.y) else Vector2i(0, signi(roundi(world_dir.y)))
	var goal := Vector2i(me.x, me.y) + step
	if not Grid.is_walkable(goal, state.blocked_tiles()):
		overlay.pulse(goal, TileOverlay.BLOCKED)
		return
	if me.has("running"):
		if net.send_step(step):
			_gather_target = ""
			overlay.clear_route()
	else:
		# An older server still owns the destination and all collision checks.
		_request_move(goal)


func _request_run(on: bool) -> void:
	var me := state.local_player()
	if not me.has("running") or not net.send_run(on):
		hud.set_running(me.get("running", false))
		hud.log_event("Run is unavailable on this server.", "warn")


## MOTION-03: the villager a confirmed contact names reacts to it. A strike
## goes at once (the motion keeps its own contact timing); a hurt or Ward
## waits for its splash so the body and the number land together. Skipped
## on a character view without react_to_impact.
func _react_to_impact(info: Dictionary) -> void:
	var view: Variant = characters.get(info.get("player", ""))
	if not is_instance_valid(view) or not view.has_method("react_to_impact"):
		return
	var wait: float = 0.0 if ["quick", "power", "spark"].has(info.get("kind")) else splats.delay_of(info)
	if wait <= 0.0:
		view.react_to_impact(info)
		return
	# Bind plain values to a method: the view (or this scene) may be freed
	# before the timer fires, and Godot drops a freed object's connections.
	get_tree().create_timer(wait).timeout.connect(_late_reaction.bind(str(info.get("player", "")), view.get_instance_id(), info))


## A held reaction lands only on the same villager view that was hit; a
## view replaced or freed in the meantime (rejoin, leave) gets nothing.
func _late_reaction(who: String, id: int, info: Dictionary) -> void:
	var now: Variant = characters.get(who)
	if is_instance_valid(now) and now.get_instance_id() == id:
		now.react_to_impact(info)


## DEV-039: where a confirmed contact's splash belongs. A creature's aim
## point, or the villager at their contact tile (a defeat moves them home).
func _impact_anchor(info: Dictionary) -> Variant:
	if info.get("target") == "creature":
		var model: MonsterView = monster_views.get(info.monster_id)
		return model.aim_point() if model != null else null   # still placed while it rests unseen
	var contact := Grid.tile_to_world(Vector2i(info.x, info.y))
	var actor: CharacterView = characters.get(info.player)
	if actor != null and Vector2(actor.global_position.x - contact.x, actor.global_position.z - contact.z).length() < 1.2:
		return actor.global_position + Vector3.UP * 2.0
	return contact + Vector3.UP * 2.0


# --- World speech: what traders say overhead ---------------------------------

func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## The figure a trader speaks from: Nella's cart, a shop window or Iven.
func _npc_figure(id: String) -> Node3D:
	if merchant_view != null and merchant_view.merchant_id == id:
		return merchant_view.figure
	var view: Node3D = other_merchant_views.get(id)
	if view != null and is_instance_valid(view):
		return view.get("figure")
	if id == "iven" and clothier_view != null:
		return clothier_view.figure
	return null


## Shows a trader's next line of a kind over their head; a greeting comes at
## most once per NpcLines.GREET_EVERY for each trader.
func _npc_say(id: String, kind: String) -> void:
	if kind == "greet" and _now() - float(_npc_greeted.get(id, -INF)) < NpcLines.GREET_EVERY:
		return
	var figure := _npc_figure(id)
	var key := kind + ":" + id
	var text := NpcLines.line(kind, id, int(_npc_turn.get(key, 0)))
	# DEV-040: Iven greets with the local character's millrace stage instead.
	var stage := NpcLines.millrace_key(state.quest("millrace"), MillraceTrail.is_night(float(state.world.get("minute", 720.0)))) if id == "iven" and kind == "greet" else ""
	if stage != "":
		key = "millrace:" + stage
		text = NpcLines.millrace_line(stage, int(_npc_turn.get(key, 0)))
	if figure == null or text == "":
		return
	_npc_turn[key] = int(_npc_turn.get(key, 0)) + 1
	if kind == "greet":
		_npc_greeted[id] = _now()
	SpeechBubble.say_all(figure, NpcLines.parts(text))


## DEV-040: the millrace trail and Iven's window show the local character's
## own stage of A Knock in the Millrace, from their journal entry.
func _sync_millrace() -> void:
	var stage := MillraceTrail.stage_of(state.quest("millrace"))
	if world.millrace != null and world.millrace.stage != stage:
		world.millrace.apply(stage)
	if clothier_view != null and clothier_view.millrace_stage != stage:
		clothier_view.set_millrace(stage)


## Traders turn toward a villager who comes close (NpcAttention).
func _npc_attend(delta: float) -> void:
	var villagers: Array[Vector3] = []
	for view: Variant in characters.values():
		if is_instance_valid(view) and view is Node3D:
			villagers.append((view as Node3D).global_position)
	var figures: Array = [merchant_view.figure if merchant_view != null else null, clothier_view.figure if clothier_view != null else null]
	for view: Node3D in other_merchant_views.values():
		if is_instance_valid(view):
			figures.append(view.get("figure"))
	for figure: Variant in figures:
		if figure is CharacterView:
			NpcAttention.attend(figure, villagers, delta)


## A trader thanks the customer only for a trade the server settled: its
## private state.merchant_receipt, once per receipt. Nothing is inferred from
## the satchel, so an unrelated harvest or a cancelled walk never earns thanks,
## and an older server without receipts gets none.
func _thank_for_receipt() -> void:
	var receipt := state.merchant_receipt
	if receipt.is_empty() or int(receipt.tick) == _thanked_tick:
		return
	_thanked_tick = int(receipt.tick)
	_npc_say(str(receipt.merchant), "thanks")
