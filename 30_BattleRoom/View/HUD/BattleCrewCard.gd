class_name BattleCrewCard
extends Button
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 5] Show an allied seat's resources, counter and manual ultimate control
## @GenChain: [Playback unit with authored charge threshold, energy scale and input affordances] -> (update card nodes and forward native button input) -> [Seat and ultimate requests]
## @GenUnit: Return: Card appearance and button affordances
## @Invariant: Authority: Appearance of one party card | LegalPath: Read the supplied frame and preview | Never: Spend charge or decide legal actions

signal ultimate_pressed

@export var selected_banner: Color
@export var defeated_body: Color
@export var full_charge: Color

var _resting_y: float
var _body_color: Color
var _banner_color: Color
var _charge_color: Color


func _ready() -> void:
	_resting_y = position.y
	_body_color = %Body.color
	_banner_color = %Banner.color
	_charge_color = %Charge.tint_progress


func present(unit: Dictionary, active: bool, can_replace: bool, turn_finished: bool) -> void:
	var defeated: bool = unit["hp"] == 0
	var charge: int = unit["charge"]
	var ultimate_ready := not defeated and unit.has("ultimate_cost") and charge >= int(unit["ultimate_cost"])
	position.y = _resting_y if active else _resting_y + 8.0
	%Body.color = defeated_body if defeated else _body_color
	%Banner.color = selected_banner if active else _banner_color
	%UnitName.text = unit["name"]
	%Health.max_value = unit["max_hp"]
	%Health.set_value_no_signal(unit["hp"])
	%Energy.present(unit["energy"], unit["max_energy"], unit["energy_unit"])
	%UltimateCounter.visible = unit.has("ultimate_counter")
	if %UltimateCounter.visible:
		%UltimateCounter.text = "大招 %d" % unit.ultimate_counter.remaining
	%Charge.set_value_no_signal(0 if defeated else charge)
	%Charge.tint_progress = full_charge if ultimate_ready else _charge_color
	var status := "%d / %d" % [unit["hp"], unit["max_hp"]]
	if defeated and can_replace:
		status = "点头像补位"
	elif ultimate_ready:
		status += " · 就绪"
	%HealthStatus.text = status
	%TurnFinished.visible = not defeated and turn_finished


func set_interaction(can_click: bool, prompt: String, can_use_ultimate: bool, ultimate_prompt: String) -> void:
	disabled = not can_click
	tooltip_text = prompt
	%Ultimate.visible = can_use_ultimate
	%Ultimate.tooltip_text = ultimate_prompt


func _request_ultimate() -> void:
	ultimate_pressed.emit()
