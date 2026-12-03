class_name GachaPool
extends Resource
## @GenDomain: [10_Content][Gacha][Definition][Rev: 2] Define members, price and ownership preference for a draw pool
## @GenChain: [Pool resource and owned character paths] -> (apply the pool preference) -> [Eligible draw candidates]
## @GenUnit: Return: Characters available for the next draw
## @Invariant: Authority: Pool membership and selection preference | LegalPath: Select among the linked character resources | Never: Change the profile

@export var members: Array[CharacterDefinition] = []
@export_range(1, 999) var draw_price := 1
@export var prefer_unowned := true


func candidates(owned: Array) -> Array[CharacterDefinition]:
	if prefer_unowned:
		var unowned := members.filter(func(member: CharacterDefinition): return member != null and member.resource_path not in owned)
		if not unowned.is_empty():
			return unowned
	return members.filter(func(member: CharacterDefinition): return member != null)
