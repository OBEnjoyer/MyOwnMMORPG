class_name AccountPanel
extends Control
## Account sign-in for Bellwater 1 (editor QA harness only). Every launch
## the player must explicitly choose Sign in or Create account; nothing is
## preselected or remembered. The name and password fields stay hidden until
## AccountGate has verified the certificate and the server's account mode.
## The password is cleared from its field the moment it is sent and is never
## stored, logged or shown. The local name-only launcher is a different screen.

signal entered(you: String, ws: WebSocketPeer, first_state: Dictionary)

const GOLD := Color("f5d495")
const INK := Color("f1eee1")
const MUTED := Color("bbcfc7")
const WARN := Color("ffac86")

var gate := AccountGate.new()
var choice := ""   # "login" or "register" once the player picks
var card := PanelContainer.new()
var status := Label.new()
var sign_in := Button.new()
var create := Button.new()
var form := VBoxContainer.new()
var username := LineEdit.new()
var password := LineEdit.new()
var confirm := LineEdit.new()
var hint := Label.new()
var submit := Button.new()
var retry := Button.new()
var _url := ""
var _host := ""
var _ca: X509Certificate


func _init() -> void:
	name = "AccountSignIn"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(gate)
	gate.ready_for_credentials.connect(_on_ready)
	gate.refused.connect(_on_refused)
	gate.rejected.connect(_on_rejected)
	gate.entered.connect(func(you: String, ws: WebSocketPeer, first: Dictionary) -> void: entered.emit(you, ws, first))
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.07, 0.07, 0.72)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	add_child(card)
	card.add_theme_stylebox_override("panel", _box("102626f5", "af935f", 26))
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = 360
	rows.add_theme_constant_override("separation", 10)
	card.add_child(rows)
	var title := _label("Bellwater", 40, INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(title)
	var world := _label("World: Bellwater 1", 16, GOLD)
	world.name = "World"
	world.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(world)
	status.name = "Status"
	status.add_theme_font_size_override("font_size", 14)
	status.add_theme_color_override("font_color", MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 360
	rows.add_child(status)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 8)
	rows.add_child(choices)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for pair: Array in [[sign_in, "ChooseSignIn", "Sign in", "login"], [create, "ChooseCreate", "Create account", "register"]]:
		var b: Button = pair[0]
		b.name = pair[1]
		b.text = pair[2]
		b.toggle_mode = true
		b.button_group = group
		b.disabled = true
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		var kind: String = pair[3]
		b.pressed.connect(func() -> void: _choose(kind))
		choices.add_child(b)
	form.name = "Form"
	form.visible = false
	form.add_theme_constant_override("separation", 8)
	rows.add_child(form)
	form.add_child(_label("Account name", 14, GOLD))
	username.name = "Username"
	username.max_length = 16
	username.placeholder_text = "Letters, digits or _"
	username.context_menu_enabled = false
	username.text_submitted.connect(func(_t: String) -> void: password.grab_focus())
	form.add_child(username)
	form.add_child(_label("Password", 14, GOLD))
	for field: LineEdit in [password, confirm]:
		field.secret = true
		field.max_length = Protocol.PASSWORD_MAX
		field.context_menu_enabled = false   # no copy or paste-out of the secret
		field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
		field.text_submitted.connect(func(_t: String) -> void: _send())
	password.name = "Password"
	password.placeholder_text = "15 to 128 characters"
	form.add_child(password)
	confirm.name = "Confirm"
	confirm.placeholder_text = "Type the password again"
	form.add_child(confirm)
	hint.name = "Hint"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 360
	form.add_child(hint)
	submit.name = "Submit"
	submit.pressed.connect(_send)
	form.add_child(submit)
	retry.name = "Retry"
	retry.text = "Try again"
	retry.visible = false
	retry.pressed.connect(func() -> void: start(_url, _host, _ca))
	rows.add_child(retry)
	var note := _label("Typed fresh every launch. Bellwater never saves your password.", 12, MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 360
	rows.add_child(note)
	resized.connect(_layout)


func _ready() -> void:
	_layout.call_deferred()


## Begins a verified connection. Fields stay hidden until it is ready.
func start(url: String, host: String = AccountGate.QA_HOST, ca: X509Certificate = null) -> void:
	_url = url
	_host = host
	_ca = ca
	retry.visible = false
	_reset_choice()
	_lock(true)
	gate.open(url, host, ca)
	status.text = gate.message
	status.add_theme_color_override("font_color", MUTED if gate.status != AccountGate.Status.REFUSED else WARN)


func _process(_delta: float) -> void:
	if gate.status in [AccountGate.Status.CONNECTING, AccountGate.Status.PROBING]:
		if form.visible or choice != "":
			_reset_choice()   # no longer verified: a fresh choice on the new socket
		if status.text != gate.message:
			_lock(true)
			status.text = gate.message


func _on_ready() -> void:
	status.text = "Secure connection verified. Choose Sign in or Create account." if choice == "" else "Secure connection verified."
	status.add_theme_color_override("font_color", MUTED)
	_lock(false)


func _on_refused(reason: String) -> void:
	_reset_choice()
	status.text = reason
	status.add_theme_color_override("font_color", WARN)
	_lock(true)
	retry.visible = true


func _on_rejected(reason: String) -> void:
	_reset_choice()
	status.text = reason
	status.add_theme_color_override("font_color", WARN)
	_lock(true)
	# A rejection closes the socket; verify a fresh one before the next try.
	gate.open(_url, _host, _ca)


func _choose(kind: String) -> void:
	if not gate.is_ready():
		return
	choice = kind
	form.visible = true
	confirm.visible = kind == "register"
	submit.text = "Sign in" if kind == "login" else "Create account"
	hint.text = "Names start with a letter: up to 16 letters, digits or _. Passwords keep spaces and capitals." if kind == "register" else ""
	hint.add_theme_color_override("font_color", MUTED)
	username.grab_focus()
	_layout.call_deferred()


func _send() -> void:
	if choice == "" or not gate.is_ready():
		return
	var who := username.text.strip_edges()
	var problem := ""
	if not Protocol.is_valid_name(who):
		problem = "Account names start with a letter and use up to 16 letters, digits or _."
	elif not Protocol.is_valid_password(password.text):
		problem = "Passwords are 15 to 128 characters."
	elif choice == "register" and confirm.text != password.text:
		problem = "The two passwords do not match."
	if problem != "":
		hint.text = problem
		hint.add_theme_color_override("font_color", WARN)
		return
	var ok := gate.submit(choice, who, password.text)
	_clear_secrets()
	if ok:
		_lock(true)
		status.text = gate.message
		status.add_theme_color_override("font_color", MUTED)


func _clear_secrets() -> void:
	password.clear()
	confirm.clear()


## Hides and empties every field and un-picks Sign in / Create account, so
## each verified connection starts from an explicit choice.
func _reset_choice() -> void:
	_clear_secrets()
	username.clear()
	hint.text = ""
	choice = ""
	sign_in.set_pressed_no_signal(false)
	create.set_pressed_no_signal(false)
	form.visible = false
	_layout.call_deferred()


func _lock(on: bool) -> void:
	sign_in.disabled = on
	create.disabled = on
	submit.disabled = on
	username.editable = not on
	password.editable = not on
	confirm.editable = not on


func _layout() -> void:
	card.reset_size()
	card.position = ((size - card.size) * 0.5).max(Vector2(12, 12))


func _label(text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


func _box(fill: String, edge: String, margin: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(fill)
	b.border_color = Color(edge)
	b.set_border_width_all(1)
	b.set_corner_radius_all(8)
	b.set_content_margin_all(margin)
	return b
