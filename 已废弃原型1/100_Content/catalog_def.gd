extends Resource
## @GenDomain: [100_Content][Roster][Definition][Rev: 1] CatalogDef groups the prototype content resources
## @GenChain: [Typed resource entries] -> (load the catalog) -> [Static definition collection]
## @GenUnit: Return: Unit, skill, rule, encounter and draw definitions
## @Invariant: Authority: Authored definition collection | LegalPath: ContentCatalog validates and indexes the resources | Never: Store per-profile or per-battle state here

const UnitDef := preload("res://100_Content/unit_def.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")
const RuleDefinition := preload("res://40_Battle/Rule/RuleDefinition.gd")
const EncounterDef := preload("res://100_Content/encounter_def.gd")
const DrawPoolDef := preload("res://100_Content/draw_pool_def.gd")

@export var units: Array[UnitDef] = []
@export var skills: Array[SkillDef] = []
@export var rules: Array[RuleDefinition] = []
@export var encounters: Array[EncounterDef] = []
@export var draw_pool: DrawPoolDef
