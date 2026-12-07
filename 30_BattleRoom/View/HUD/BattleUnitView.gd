class_name BattleUnitView
extends Button
## One clickable occupant. State and resource values come from the displayed frame.

signal insertion_held

const HOLD_MSEC := 350

var _hold_turn := ""
var _press_started := -1
var _suppress_click := false
@onready var _card: ShaderMaterial = $Body.material


func _ready() -> void:
	set_process(false)
	gui_input.connect(_track_mouse)
	mouse_exited.connect(cancel_hold)
	get_window().focus_exited.connect(cancel_hold)


func _track_mouse(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not Rect2(Vector2.ZERO, size).has_point(event.position):
			cancel_hold()
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_suppress_click = false
		if not disabled and not _hold_turn.is_empty():
			_press_started = Time.get_ticks_msec()
			set_process(true)
	elif _press_started >= 0:
		_check_hold()
		_stop_hold()


func _process(_delta: float) -> void:
	_check_hold()


func _check_hold() -> void:
	if _press_started >= 0 and Time.get_ticks_msec() - _press_started >= HOLD_MSEC:
		_stop_hold()
		_suppress_click = true
		insertion_held.emit()


func _stop_hold() -> void:
	_press_started = -1
	set_process(false)


func cancel_hold() -> bool:
	if _press_started < 0:
		return false
	_stop_hold()
	_suppress_click = true
	return true


func consume_hold_release() -> bool:
	var handled := _suppress_click
	_suppress_click = false
	return handled


func present(unit: Dictionary, flashing: bool, targeted: bool, acting: bool, can_click: bool, hold_turn := "") -> void:
	if _hold_turn != hold_turn:
		cancel_hold()
		_hold_turn = hold_turn
	var defeated: bool = unit.hp == 0 and not flashing
	disabled = not can_click
	_card.set_shader_parameter("acting", acting and not defeated)
	_card.set_shader_parameter("targeted", targeted and not defeated)
	_card.set_shader_parameter("flashing", flashing)
	_card.set_shader_parameter("defeated", defeated)
	$DefeatMark.visible = defeated
	$Meters.present(unit)
	tooltip_text = "%s　生命 %d/%d　精力 %d/%d" % [unit.name, unit.hp, unit.max_hp, unit.energy, unit.max_energy]
	if unit.insertion_mode == "charge":
		tooltip_text += "　充能 %d/%d" % [unit.charge, unit.max_charge]
		if not defeated and BattleUnitState.charge_ready(unit):
			tooltip_text += "　插入就绪"
	elif unit.has("ultimate_counter"):
		tooltip_text += "　插入计数 %d" % unit.ultimate_counter.remaining
	if unit.powers.values().any(func(power): return power.presentation == "guard"):
		tooltip_text += "　受到援护"
