class_name BattleUnitDefinition
extends Resource
## @GenDomain: [30_BattleRoom][Combat][Definition][Rev: 10] Carry resolved unit identity, base stats and equipped actions
## @GenChain: [CharacterDefinition and BattleLoadout] -> (resolve equipped skills by their four derived slots) -> [Candidate units and skill execution]
## @GenUnit: Return: Unit identity, base stats, energy configuration, starting Power IDs and optional enemy policy
## @Invariant: Authority: Static unit data | LegalPath: Read through the room's BattleCatalog | Never: Store live unit resources here

@export var id := ""
@export var display_name := ""
@export var enemy := false
@export var hp := 1
@export var base_attack := 0
@export var base_defense := 0
@export var max_energy := BattleResourceScale.DEFAULT_MAX_ENERGY
@export var energy_unit := BattleResourceScale.DEFAULT_ENERGY_UNIT
@export_storage var insertion_mode := "none"
@export_storage var max_charge := 0
@export_storage var counter_type := ""
@export_storage var counter_count := 0
@export_storage var counter_skill: BattleSkill
@export_storage var inserted_turn_power: BattlePowerDefinition
@export_storage var skills: Array[BattleSkill] = []
@export var starting_powers: Array[String] = []
@export_storage var loadout_path := ""
@export_storage var enemy_policy: BattleEnemyPolicy


func equipped_skill(slot: String) -> BattleSkill:
	for skill in skills:
		if skill != null and skill.slot() == slot:
			return skill
	return null


func skill_id(slot: String) -> String:
	var skill := equipped_skill(slot)
	return skill.id if skill != null else ""
