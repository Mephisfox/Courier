class_name CS_AdmittedCast
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][SkillUse][Rev: 1] Hand off the skill selection with its accepted action identity
## @GenChain: [Progress or deferred admission] -> (retain action and accepted payment) -> [Cast settlement]
## @GenUnit: Return: Named input for an admitted cast
## @Invariant: Authority: Selection at admission | LegalPath: Validate the live write at payment | Never: Select or reprice a skill here

var action: Ctx_ActionInstance


func _init(admitted: Ctx_ActionInstance) -> void:
	action = admitted
