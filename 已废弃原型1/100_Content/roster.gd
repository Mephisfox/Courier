extends RefCounted
## @GenDomain: [100_Content][Roster][ContentContract][Rev: 2] Roster applies the authored acquisition and formation rules
## @GenChain: [Content catalog and player data] -> (validate, initialize or draw) -> [Candidate profile]
## @GenUnit: Return: Default profile, profile validity or drawn character
## @Invariant: Authority: Acquisition and party eligibility | LegalPath: Update only the candidate passed by the caller | Never: Write save files from content code

const Catalog := preload("res://100_Content/content_catalog.gd")


static func starting_party() -> Array:
	return Catalog.draw_pool().starting_party.duplicate()


static func default_document() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return {
		"profile": {"owned": starting_party(), "party": starting_party(), "currency": 0, "draw_rng": rng.state},
		"battle": {},
	}


static func valid_profile(profile: Dictionary) -> bool:
	var owned: Variant = profile.get("owned")
	var party: Variant = profile.get("party")
	var currency: Variant = profile.get("currency")
	if not owned is Array or not party is Array or not currency is int or currency < 0 or not profile.get("draw_rng") is int:
		return false
	var seen := {}
	for id in owned:
		if not id is String or seen.has(id) or not _is_character(id):
			return false
		seen[id] = true
	return valid_party(party, owned)


static func valid_party(party: Array, owned: Array) -> bool:
	if party.size() != 5:
		return false
	var seen := {}
	for id in party:
		if not id is String or not owned.has(id) or seen.has(id) or not _is_character(id):
			return false
		seen[id] = true
	return true


static func character_name(id: String) -> String:
	var definition := Catalog.unit(id)
	return definition.display_name if definition != null else (id if not id.is_empty() else "空位")


static func draw(profile: Dictionary) -> String:
	var definition := Catalog.draw_pool()
	var owned: Array = profile["owned"]
	var pool: Array = definition.members
	if definition.prefer_unowned:
		var unowned := pool.filter(func(candidate_id): return not owned.has(candidate_id))
		if not unowned.is_empty():
			pool = unowned
	var rng := RandomNumberGenerator.new()
	rng.state = int(profile["draw_rng"])
	var id := String(pool[rng.randi_range(0, pool.size() - 1)])
	profile["draw_rng"] = rng.state
	profile["currency"] -= definition.cost
	if not owned.has(id):
		owned.append(id)
	return id


static func _is_character(id: String) -> bool:
	var definition := Catalog.unit(id)
	return definition != null and not definition.enemy
