@tool
class_name OpDealDamage
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure deal_damage operands
## @GenChain: [Skill or mounted Power] -> (bind deal_damage at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for deal_damage
## @Invariant: Authority: Static deal_damage parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var power_percent := 100
@export_storage var pose_damage := 0
@export_storage var confirms_hit := true
@export_storage var splash_power_percent := 0
@export_storage var splash_pose_damage := 0
var _previous_splash_power := 0
var _previous_splash_pose := 0


func _init() -> void:
	super("deal_damage")


func effect_fields(view: InspectorForm, options: Dictionary) -> void:
	view.operand_number("power_percent")
	view.operand_number("pose_damage")
	view.field("confirms_hit", TYPE_BOOL, PROPERTY_HINT_NONE, "", true)
	if distribution == Distribution.SPLASH and Distribution.SPLASH in options.distribution:
		view.operand_number("splash_power_percent")
		view.operand_number("splash_pose_damage")
	else:
		if splash_power_percent != 0:
			view.correct_number("splash_power_percent", 0, splash_power_percent)
		if splash_pose_damage != 0:
			view.correct_number("splash_pose_damage", 0, splash_pose_damage)


func edit_distribution(next: int) -> void:
	if distribution == Distribution.SPLASH and next != Distribution.SPLASH:
		_previous_splash_power = splash_power_percent
		_previous_splash_pose = splash_pose_damage
		splash_power_percent = 0
		splash_pose_damage = 0
	elif next == Distribution.SPLASH and distribution != next and splash_power_percent == 0 and splash_pose_damage == 0:
		splash_power_percent = _previous_splash_power
		splash_pose_damage = _previous_splash_pose
	super.edit_distribution(next)


func operands() -> Dictionary:
	var result := {"power_percent": power_percent, "pose_damage": pose_damage, "confirms_hit": confirms_hit}
	if distribution == Distribution.SPLASH:
		result.merge({"splash_power_percent": splash_power_percent, "splash_pose_damage": splash_pose_damage})
	return result
