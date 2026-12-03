class_name BattleOperationSpec
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 3] Describe one operation with its own target distribution and placement
## @GenChain: [Skill or Power resource] -> (bind participants and validate the operation at its open point) -> [One effect series, state change or request]
## @GenUnit: Return: Configured word, operands and execution unit
## @Invariant: Authority: Authored inputs | LegalPath: The producing flow admits the configured operation | Never: Derive distribution from its owning skill

enum Distribution { NONE, SPLASH, GROUP, BOUNCE }
enum Application { AFTER_EFFECTS, BEFORE_EFFECTS, BEFORE_UNTIL_ACTION_END }

@export var op := ""
@export var target := ""
@export_range(1, 1024, 1, "or_greater") var segments := 1
@export var distribution := Distribution.NONE
@export_range(0, 1024, 1, "or_greater") var bounce_count := 0
@export var application := Application.AFTER_EFFECTS
@export var arguments: Dictionary = {}
@export var referenced_resource: Resource


func describe() -> Dictionary:
	return {"op": op, "target": target, "segments": segments, "distribution": Distribution.find_key(distribution),
		"bounce_count": bounce_count, "application": Application.find_key(application), "arguments": arguments.duplicate(true),
		"reference": "" if referenced_resource == null else referenced_resource.get("id")}
