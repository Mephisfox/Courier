@tool
class_name OpRestoreHealth
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure restore_health operands
## @GenChain: [Skill or mounted Power] -> (bind restore_health at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for restore_health
## @Invariant: Authority: Static restore_health parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_group("Operation")
@export var power_percent := 0
@export var splash_power_percent := 0


func _init() -> void:
	super("restore_health")


func operands() -> Dictionary:
	var result := {"power_percent": power_percent}
	if distribution == Distribution.SPLASH:
		result["splash_power_percent"] = splash_power_percent
	return result
