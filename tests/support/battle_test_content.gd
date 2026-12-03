extends RefCounted
## @GenDomain: [tests][Combat][Fixture][Rev: 6] Build battle content variants and identify self-sourced Power mounts
## @GenChain: [Fixture arguments or candidate units] -> (equip skills by slot and create local definitions or read starting instances) -> [Battle test inputs and observations]
## @GenUnit: Return: Test-local resources accepted by the normal catalog
## @Invariant: Authority: Fixture definitions | LegalPath: Register variants in the test-local catalog | Never: Write authored production resources


static func candidate(initial: Dictionary, catalog: BattleCatalog) -> BattleCandidate:
	return BattleCandidate.new(initial, catalog, "test/command", "test/attempt")


static func mount(run: BattleCandidate, holder: String, source: String, definition: BattlePowerDefinition,
		temporary: bool = false) -> Dictionary:
	return ResolveManager_PowerLifecycle.apply(run, source, holder, definition, "fixture", temporary).attachment


static func damage(run: BattleCandidate, request: DD_Request) -> String:
	return FlowManager_DealDamage.settle(run, request)


static func change_energy(run: BattleCandidate, source: String, recipient: String, amount: int) -> Dictionary:
	return FlowManager_EnergyChange.change(run, source, recipient, amount, "fixture").fields()


static func heal(run: BattleCandidate, source: String, recipient: String, power_percent: int) -> Dictionary:
	return FlowManager_RestoreHealth.restore(run, source, recipient, power_percent, "fixture").fields()


static func equip(catalog: BattleCatalog, unit: BattleUnitDefinition, skill: BattleSkill) -> void:
	catalog.add_skill(skill)
	var equipped: Array[BattleSkill] = []
	for other in unit.skills:
		if other.slot() != skill.slot():
			equipped.append(other)
	equipped.append(skill)
	unit.skills = equipped


static func operation(id: String, target: String, arguments: Dictionary, referenced_resource: Resource = null) -> BattleOperationSpec:
	var spec := BattleOperationSpec.new()
	spec.op = id
	spec.target = target
	spec.arguments = arguments
	spec.referenced_resource = referenced_resource
	return spec


static func damage_skill(id: String, hits: int, power_percent: int, pose: int = 0) -> BattleSkill:
	var skill := BattleSkill.new()
	skill.id = id
	skill.display_name = id
	skill.effects = [operation("deal_damage", "action.selected_target",
		{"power_percent": power_percent, "pose_damage": pose})]
	skill.effects[0].segments = hits
	return skill


static func reaction(id: String, event: String, scope: String, conditions: Array[Dictionary],
		operations: Array[BattleOperationSpec]) -> BattleEventReaction:
	var result := BattleEventReaction.new()
	result.id = id
	result.display_name = id
	result.event = event
	result.scope = scope
	result.conditions = conditions
	result.operations = operations
	return result


static func give_reaction(catalog: BattleCatalog, unit: BattleUnitDefinition, response: BattleEventReaction) -> void:
	var power := BattlePowerDefinition.new()
	power.id = response.id + "_power"
	power.display_name = response.display_name
	power.reactions = [response]
	give_power(catalog, unit, power)


static func give_power(catalog: BattleCatalog, unit: BattleUnitDefinition, power: BattlePowerDefinition) -> void:
	catalog.add_power(power)
	unit.starting_powers.append(power.id)


static func starting_power(unit: Dictionary, definition: String) -> Dictionary:
	for instance: Dictionary in unit["powers"].values():
		if instance["definition"] == definition and instance["source"] == unit["id"]:
			return instance
	return {}


static func power_count(unit: Dictionary, definition: String) -> int:
	return int(starting_power(unit, definition).get("count", -1))
