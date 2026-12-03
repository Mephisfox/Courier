extends Control
## @GenDomain: [20_World][Gacha][View][Rev: 3] Gacha claims currency and draws character resources from the configured pool
## @GenChain: [Pool and player input] -> (build candidate and commit through Profile) -> [Committed balance and draw result]
## @GenUnit: Return: Balance and acquisition feedback | SafeOverflow: Report save errors and keep the committed balance
## @Invariant: Authority: Gacha presentation and acquisition requests | LegalPath: Commit the candidate through Profile | Never: Display an acquisition before it is saved

@export_file("*.tscn") var lobby_scene: String
@export var pool: GachaPool
@export_range(0, 999) var free_claim_amount := 0


func _ready() -> void:
	%Claim.text = "免费领取 %d 抽卡币" % free_claim_amount
	if pool != null:
		%Draw.text = "抽取 1 次（消耗 %d）" % pool.draw_price
	_refresh_balance()


func _claim() -> void:
	var candidate: Dictionary = Profile.snapshot()
	candidate["currency"] += free_claim_amount
	var error: String = Profile.commit(candidate)
	%DrawStatus.text = "已领取抽卡币" if error.is_empty() else error
	_refresh_balance()


func _draw_character() -> void:
	var candidate: Dictionary = Profile.snapshot()
	if pool == null or pool.draw_price < 1:
		%DrawStatus.text = "卡池配置无效"
		return
	if candidate["currency"] < pool.draw_price:
		%DrawStatus.text = "抽卡币不足"
		return
	var owned: Array = candidate["owned"]
	var candidates := pool.candidates(owned)
	if candidates.is_empty():
		%DrawStatus.text = "卡池没有可抽取角色"
		return
	var rng := RandomNumberGenerator.new()
	rng.state = candidate["draw_rng"]
	var character := candidates[rng.randi_range(0, candidates.size() - 1)]
	var already_owned := character.resource_path in owned
	if not already_owned:
		owned.append(character.resource_path)
	candidate["draw_rng"] = rng.state
	candidate["currency"] -= pool.draw_price
	var error: String = Profile.commit(candidate)
	if error.is_empty():
		%DrawStatus.text = "抽到 %s（已拥有）" % character.display_name if already_owned else "获得 %s" % character.display_name
	else:
		%DrawStatus.text = error
	_refresh_balance()


func _refresh_balance() -> void:
	var profile: Dictionary = Profile.snapshot()
	%Balance.text = "抽卡币 %d  ·  已拥有 %d 人" % [profile["currency"], profile["owned"].size()]
	%Draw.disabled = pool == null or pool.members.is_empty() or pool.draw_price < 1 or profile["currency"] < pool.draw_price


func _back_to_lobby() -> void:
	var error := get_tree().change_scene_to_file(lobby_scene)
	if error != OK:
		%DrawStatus.text = "无法返回大厅（%s）。" % error_string(error)
