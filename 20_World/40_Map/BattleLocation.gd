class_name BattleLocation
extends Button
## @GenDomain: [20_World][Map][View][Rev: 2] BattleLocation links one map node to an authored encounter path
## @GenChain: [Map button and Inspector assignment] -> (read level ID and encounter path on entry) -> [Room preparation]
## @GenUnit: Return: Configured level and encounter
## @Invariant: Authority: Map location identity | LegalPath: Entry through the map button | Never: Apply battle results

@export var location_id := ""
@export_file("*.tres") var encounter_path: String
