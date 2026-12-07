@tool
class_name BattleLoadout
extends Resource
## @GenDomain: [10_Content][Characters][Definition][Rev: 8] Define the authored stat block and combat loadout shared by player characters and enemies
## @GenChain: [Character's combat resource] -> (read base stats, energy scale, equipped skill references, starting Powers and enemy policy) -> [BattleCatalog setup]
## @GenUnit: Return: Base stats, energy configuration, equipped skills, starting Powers and optional enemy policy
## @Invariant: Authority: Authored combat loadout | LegalPath: Link skill and starting Power resources in the Inspector | Never: Store identity or live unit state

@export var stats := StatBlock.new()
@export var max_energy := BattleResourceScale.DEFAULT_MAX_ENERGY
@export var energy_unit := BattleResourceScale.DEFAULT_ENERGY_UNIT
@export var skills: Array[BattleSkill] = []
@export var starting_powers: Array[BattlePowerDefinition] = []
@export var enemy_policy: BattleEnemyPolicy

@export_group("Insertion")
@export_enum("none", "charge", "counter") var insertion_mode := "none":
	set(value):
		insertion_mode = value
		if value == "none":
			inserted_turn_power = null
		if value == "charge":
			if max_charge < 1:
				max_charge = 100
		else:
			max_charge = 0
		if value == "counter":
			if counter_type.is_empty():
				counter_type = "own_regular_turn_finished"
			counter_count = maxi(1, counter_count)
		else:
			counter_skill = null
			counter_count = 0
			counter_type = ""
		notify_property_list_changed()
@export_range(1, 1000, 1, "or_greater") var max_charge := 0
@export_enum("own_regular_turn_finished", "own_health_lost") var counter_type := ""
@export_range(1, 1024, 1, "or_greater") var counter_count := 0
@export var counter_skill: BattleSkill
## Applied to the actor on entering its charge or counter Turn, before Prepare.
@export var inserted_turn_power: BattlePowerDefinition


func _validate_property(property: Dictionary) -> void:
	if (property.name == "inserted_turn_power" and insertion_mode == "none") or (
			property.name == "max_charge" and insertion_mode != "charge") or (
			property.name in ["counter_type", "counter_count", "counter_skill"] and insertion_mode != "counter"):
		property.usage &= ~(PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_STORAGE)


func _init() -> void:
	stats.max_hp = 1


func panel(gear: Array[GearDefinition]) -> Dictionary:
	var bonus := StatBlock.new()
	for piece in gear:
		bonus = bonus.plus(piece.stats)
	return {"own": stats, "gear": bonus, "total": stats.plus(bonus)}
