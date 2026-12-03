extends Resource
## @GenDomain: [100_Content][Roster][Definition][Rev: 1] UnitDef defines base stats and granted skills for one unit
## @GenChain: [Authored unit] -> (read skill slots and rule grants) -> [Battle unit definition]
## @GenUnit: Return: Unit identifiers, names, stats and grants
## @Invariant: Authority: Static unit data | LegalPath: Read through the content catalog | Never: Store current HP in this resource

@export var id := ""
@export var display_name := ""
@export var enemy := false
@export var hp := 1
@export var power := 0
@export var skill_1 := ""
@export var skill_2 := ""
@export var defend := ""
@export var ultimate := ""
@export var grants: Array[String] = []


func skill_id(slot: String) -> String:
	match slot:
		"skill_1": return skill_1
		"skill_2": return skill_2
		"defend": return defend
		"ultimate": return ultimate
	return ""
