extends Resource
## @GenDomain: [100_Content][Combat][Definition][Rev: 1] SkillDef defines one skill's input and operation
## @GenChain: [Authored skill] -> (read cost, targets and operation parameters) -> [Aim and shot inputs]
## @GenUnit: Return: Shared targeting and resolution data
## @Invariant: Authority: Static skill data | LegalPath: Read through the content catalog | Never: Execute a battle mutation from the resource

enum Operation { DAMAGE, HEAL, BIND, RECOVER, SWEEP }
enum Target { OPPONENT, ALLY, OTHER_ALLY, SELF, ALL_OPPONENTS }

@export var id := ""
@export var display_name := ""
@export var operation := Operation.DAMAGE
@export var target := Target.OPPONENT
@export var energy_cost := 0
@export var energy_gain := 0
@export var charge_cost := 0
@export var immediate := false
@export var hit_count := 1
@export var power_percent := 100
@export var flat_damage := 0
@export var pose_damage := 0
@export var heal := 0
@export var binding_rule := ""


func tooltip() -> String:
	if energy_cost > 0:
		return "%s · %d 精力" % [display_name, energy_cost]
	if energy_gain > 0 and operation in [Operation.BIND, Operation.RECOVER]:
		return "%s · 恢复 %d 精力" % [display_name, energy_gain]
	return "%s · 零费" % display_name
