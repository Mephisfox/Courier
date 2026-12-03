extends Resource
## @GenDomain: [40_Battle][Combat][Definition][Rev: 1] RuleDefinition describes an authored rule and its state limits
## @GenChain: [Unit or skill grant ID] -> (look up authored entries) -> [Validated reactive entries and state defaults]
## @GenUnit: Return: Shared definition consumed by the interpreter
## @Invariant: Authority: Static rule identity and entries | LegalPath: Keep instance values in the checkpoint | Never: Store per-unit mutations on this resource

@export var id := ""
@export var display_name := ""
@export var initial_count := 0
@export var max_count := 0
@export var binding_presentation := ""
@export var entries: Array[Dictionary] = []
