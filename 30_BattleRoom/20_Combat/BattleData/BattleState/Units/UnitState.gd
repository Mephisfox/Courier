class_name BattleUnitState
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 11] Build unit state and query life and resources
## @GenChain: [Room unit definition] -> (initialize base stats, live resources and any equipped counter) -> [Unit state]
## @GenUnit: Return: Runtime unit fields, resource values and life status
## @Invariant: Authority: Unit data shape | LegalPath: Store the unit in the candidate table | Never: Store live resources on authored content


static func create(id: String, definition: BattleUnitDefinition) -> Dictionary:
	var unit := {
		"id": id, "definition": definition.id, "name": definition.display_name,
		"side": "enemy" if definition.enemy else "ally",
		"base_attack": definition.base_attack, "base_defense": definition.base_defense,
		"max_hp": definition.hp, "hp": definition.hp,
		"max_energy": definition.max_energy, "energy_unit": definition.energy_unit,
		"energy": definition.max_energy, "charge": 0,
		"powers": {},
	}
	UltimateCounter.configure(unit, definition.equipped_skill("ultimate"))
	return unit


static func resource_values(unit: Dictionary) -> Dictionary:
	return {"hp": unit["hp"], "energy": unit["energy"], "charge": unit["charge"]}


static func alive(table: Dictionary, id: String) -> bool:
	return int(table["units"].get(id, {}).get("hp", 0)) > 0
