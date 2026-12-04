class_name BattleBuildInitialState
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][EncounterPreparation][Rev: 6] Build the room's initial snapshot from its validated inputs
## @GenChain: [Encounter, catalog, formation and World modifiers] -> (initialize seats, resources, clocks and RNG) -> [Initial table]
## @GenUnit: Return: Initial table or validation error | SafeOverflow: Keep invalid input out of the session
## @Invariant: Authority: Initial combat snapshot | LegalPath: Prepare once before room entry | Never: Write authored resources or read live World state


static func build(party: Array, table_id: String, catalog: BattleCatalog,
		modifiers: Dictionary = {}) -> Dictionary:
	var error := BattleEntryValidation.check(party, table_id, catalog, modifiers)
	if not error.is_empty():
		return {"error": error, "state": {}}
	return {"error": "", "state": from_validated(party, table_id, catalog, modifiers)}


static func from_validated(party: Array, table_id: String, catalog: BattleCatalog, modifiers: Dictionary) -> Dictionary:
	var encounter := catalog.encounter
	var allies: Array[String] = []
	var reserve := ""
	var enemies: Array[String] = []
	var units := {}
	for index in party.size():
		var definition := catalog.unit(party[index])
		var id := "a:" + definition.id
		units[id] = BattleUnitState.create(id, definition)
		if index < 4:
			allies.append(id)
		else:
			reserve = id
	for enemy in encounter.enemy_seats:
		var id := "e:" + enemy.id
		var definition := catalog.unit(enemy.id)
		enemies.append(id)
		units[id] = BattleUnitState.create(id, definition)
	if encounter.setup != null:
		for id in encounter.setup.hp_overrides:
			var combat_id := "a:" + id
			if combat_id in allies:
				var unit: Dictionary = units[combat_id]
				unit["hp"] = mini(encounter.setup.hp_overrides[id], unit["max_hp"])
	var rng := RandomNumberGenerator.new()
	rng.seed = encounter.seed_value
	var state := {
		"table_id": table_id, "step": 0, "winner": "", "allies": allies, "enemies": enemies,
		"units": units, "reserve": reserve,
		"rng": rng.state, "encounter": encounter.id,
		"modifiers": modifiers.duplicate(true),
	}
	BattleRoundState.initialize(state)
	BattleTurnState.initialize(state)
	BattleInsertionState.initialize(state)
	return state
