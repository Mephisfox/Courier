extends RefCounted
## @GenDomain: [tests][Combat][Fixture][Rev: 7] Build battle content variants and identify self-sourced Power mounts
## @GenChain: [Fixture arguments or candidate units] -> (equip skills by slot and create local definitions or read starting instances) -> [Battle test inputs and observations]
## @GenUnit: Return: Test-local resources accepted by the normal catalog
## @Invariant: Authority: Fixture definitions | LegalPath: Register variants in the test-local catalog | Never: Write authored production resources


static func candidate(initial: Dictionary, catalog: BattleCatalog) -> BattleCandidate:
	return BattleCandidate.new(initial, catalog, "test/command", "test/attempt")


static func mount(run: BattleCandidate, holder: String, source: String, definition: BattlePowerDefinition,
		temporary: bool = false) -> Dictionary:
	run.catalog.add_power(definition)
	return Resolve_InstallPower.apply(run, source, holder, definition, "fixture", temporary).attachment


static func damage(run: BattleCandidate, request: DD_Request) -> String:
	var frame := FlowManager_DealDamage.task(run, request)
	run.execution.settle(run, frame)
	return frame.result.id if run.failure.is_empty() and frame.result != null else ""


static func change_energy(run: BattleCandidate, source: String, recipient: String, amount: int) -> Dictionary:
	var frame := FlowManager_EnergyChange.task(run, source, recipient, amount, "fixture",
		FlowManager_EnergyChange.Delivery.BY_ENERGY_FLOW)
	run.execution.settle(run, frame)
	return frame.result.fields()


static func heal(run: BattleCandidate, source: String, recipient: String, power_percent: int) -> Dictionary:
	var frame := FlowManager_RestoreHealth.task(run, source, recipient, power_percent)
	run.execution.settle(run, frame)
	return frame.result.fields()


static func equip(catalog: BattleCatalog, unit: BattleUnitDefinition, skill: BattleSkill) -> void:
	catalog.add_skill(skill)
	var equipped: Array[BattleSkill] = []
	for other in unit.skills:
		if other.slot() != skill.slot():
			equipped.append(other)
	equipped.append(skill)
	unit.skills = equipped


static var _op_types := {
	"change_energy": OpChangeEnergy,
	"deal_damage": OpDealDamage,
	"restore_health": OpRestoreHealth,
	"apply_power": OpApplyPower,
	"request_action": OpRequestAction,
	"request_turn": OpRequestTurn,
	"change_charge": OpChangeCharge,
	"share_damage": OpShareDamage,
	"modify_attack": OpModifyAttack,
	"modify_defense": OpModifyDefense,
	"modify_healing_received": OpModifyHealingReceived,
	"modify_damage_taken": OpModifyDamageTaken,
}


static func operation(id: String, target: String, parameters: Dictionary, linked: Resource = null) -> BattleOperationSpec:
	var spec: BattleOperationSpec = _op_types[id].new()
	spec.target = target
	for key: String in parameters:
		if spec is OpChangeEnergy and key == "amount" and parameters[key] is String:
			spec.amount_from = parameters[key]
		else:
			spec.set(key, parameters[key])
	if spec is OpApplyPower:
		spec.power = linked as BattlePowerDefinition
	elif spec is OpRequestAction:
		spec.skill = linked as BattleSkill
	return spec


static func damage_skill(id: String, hits: int, power_percent: int, pose: int = 0) -> BattleSkill:
	var skill := BattleSkill.new()
	skill.id = id
	skill.display_name = id
	skill.effects = [operation("deal_damage", "action.selected_target",
		{"power_percent": power_percent, "pose_damage": pose})]
	skill.effects[0].segments = hits
	return skill


static func on_event(label: String, event: String, scope: String, conditions: Array[Dictionary],
		spec: BattleOperationSpec) -> BattleOperationSpec:
	spec.resource_name = label
	spec.timing = event
	spec.scope = scope
	spec.conditions = conditions
	return spec


static func event_power(label: String, event: String, scope: String, conditions: Array[Dictionary],
		operations: Array[BattleOperationSpec]) -> BattlePowerDefinition:
	var power := BattlePowerDefinition.new()
	power.id = label + "_power"
	power.display_name = label
	for operation_spec in operations:
		var spec := operation_spec.duplicate() as BattleOperationSpec
		power.operations.append(on_event(label, event, scope, conditions, spec))
	return power


static func give_reaction(catalog: BattleCatalog, unit: BattleUnitDefinition, spec: BattleOperationSpec) -> void:
	var power := BattlePowerDefinition.new()
	power.id = spec.resource_name + "_power"
	power.display_name = power.id
	power.operations = [spec]
	give_power(catalog, unit, power)


static func give_power(catalog: BattleCatalog, unit: BattleUnitDefinition, power: BattlePowerDefinition) -> void:
	catalog.add_power(power)
	unit.starting_powers.append(power.id)


static func starting_power(unit: Dictionary, definition: String) -> Dictionary:
	for instance: Dictionary in unit["powers"].values():
		if instance["definition"] == definition and instance["source"] == unit["id"]:
			return instance
	return {}


## Install independent sources in real mount order for tests of nested callbacks.
static func mount_separately(run: BattleCandidate, holder: String, source: String, rules: BattlePowerDefinition) -> Array[BattlePowerDefinition]:
	var installed: Array[BattlePowerDefinition] = []
	for spec in rules.operations:
		var power := BattlePowerDefinition.new()
		power.id = "%s_%d" % [rules.id, installed.size()]
		power.display_name = rules.display_name
		power.operations = [spec]
		mount(run, holder, source, power)
		installed.append(power)
	return installed
