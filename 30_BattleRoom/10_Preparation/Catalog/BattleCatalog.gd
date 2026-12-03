class_name BattleCatalog
extends Resource
## @GenDomain: [30_BattleRoom][Combat][Catalog][Rev: 18] Index the room's definitions and their reachable references
## @GenChain: [Encounter, both sides' loadouts and shared system Power] -> (load reachable definitions and resolve their room-local IDs) -> [Battle initialization and resolution]
## @GenUnit: Return: Room-local definitions or a diagnostic naming the conflicting skills
## @Invariant: Authority: Definitions loaded for this room | LegalPath: Resolve combat IDs within this room | Never: Author a global content list here

@export_storage var units: Array[BattleUnitDefinition] = []
@export_storage var skills: Array[BattleSkill] = []
@export_storage var powers: Array[BattlePowerDefinition] = []
@export_storage var exhaustion: BattlePowerDefinition
@export_storage var encounter: BattleEncounter


func add_unit(definition: CharacterDefinition, loadout: BattleLoadout, enemy: bool) -> void:
	var result := BattleUnitDefinition.new()
	result.id = definition.id
	result.display_name = definition.display_name
	result.enemy = enemy
	result.hp = loadout.hp
	result.base_attack = loadout.base_attack
	result.base_defense = loadout.base_defense
	result.max_energy = loadout.max_energy
	result.energy_unit = loadout.energy_unit
	result.loadout_path = loadout.resource_path
	result.enemy_policy = loadout.enemy_policy
	result.skills.assign(loadout.skills)
	for equipped in result.skills:
		add_skill(equipped)
	for definition_power in loadout.starting_powers:
		add_power(definition_power)
		result.starting_powers.append(definition_power.id if definition_power != null else "")
	units.append(result)


func add_power(definition: BattlePowerDefinition) -> void:
	if definition == null or definition in powers:
		return
	powers.append(definition)
	for reaction in definition.reactions:
		if reaction != null:
			for spec in reaction.operations:
				_collect_reference(spec)


func add_skill(definition: BattleSkill) -> void:
	if definition == null or definition in skills:
		return
	skills.append(definition)
	for spec in definition.effects:
		_collect_reference(spec)


func _collect_reference(spec: BattleOperationSpec) -> void:
	if spec == null:
		return
	var resource := spec.referenced_resource
	if resource is BattlePowerDefinition:
		add_power(resource)
	elif resource is BattleSkill:
		add_skill(resource)


func contains_operation_reference(spec: BattleOperationSpec) -> bool:
	var resource := spec.referenced_resource
	if resource is BattleSkill:
		return resource in skills
	if resource is BattlePowerDefinition:
		return resource in powers
	return resource == null


func unit(id: String) -> BattleUnitDefinition:
	return _find(units, id)


func skill(id: String) -> BattleSkill:
	return _find(skills, id)


func power(id: String) -> BattlePowerDefinition:
	return _find(powers, id)


func validation_error() -> String:
	return BattleCatalogValidation.check(self)


func _find(definitions: Array, id: String) -> Resource:
	for definition: Resource in definitions:
		if definition != null and definition.id == id:
			return definition
	return null
