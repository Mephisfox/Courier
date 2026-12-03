@tool
class_name OpDealDamage
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure deal_damage operands
## @GenChain: [Skill or mounted Power] -> (bind deal_damage at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for deal_damage
## @Invariant: Authority: Static deal_damage parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_group("Operation")
@export var power_percent := 100
@export var pose_damage := 0
@export var confirms_hit := true
@export var splash_power_percent := 0
@export var splash_pose_damage := 0


func _init() -> void:
	super("deal_damage")


func operands() -> Dictionary:
	var result := {"power_percent": power_percent, "pose_damage": pose_damage, "confirms_hit": confirms_hit}
	if distribution == Distribution.SPLASH:
		result.merge({"splash_power_percent": splash_power_percent, "splash_pose_damage": splash_pose_damage})
	return result
