class_name PL_StartingPower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Request][Rev: 1] Bind one prepared loadout Power to its initial holder
## @GenChain: [Prepared unit and catalog] -> (resolve definition and holder) -> [Initial mount]
## @GenUnit: Return: Definition and holder
## @Invariant: Authority: Initial Power operands | LegalPath: Resolve catalog identity at the opening | Never: Mutate the starting loadout

var holder: String
var definition: BattlePowerDefinition


func _init(holder_id: String, power: BattlePowerDefinition) -> void:
	holder = holder_id
	definition = power
