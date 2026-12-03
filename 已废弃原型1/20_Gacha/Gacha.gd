extends Control
## @GenDomain: [20_Gacha][Roster][View][Rev: 2] Gacha presents configured prices and committed balances
## @GenChain: [Draw pool and player input] -> (show prices and await GameRoot result) -> [Balance and draw feedback]
## @GenUnit: Return: Current balance and acquisition feedback | SafeOverflow: Show the save or currency error
## @Invariant: Authority: Gacha page presentation | LegalPath: Request purchases from GameRoot | Never: Display an acquired character before commit

const Roster := preload("res://100_Content/roster.gd")
const Catalog := preload("res://100_Content/content_catalog.gd")

var game: Node
@onready var balance: Label = %Balance
@onready var status: Label = %DrawStatus
@onready var claim: Button = %Claim
@onready var draw_button: Button = %Draw
@onready var back: Button = %Back


func setup(root: Node) -> void:
	game = root


func _ready() -> void:
	var pool := Catalog.draw_pool()
	claim.text = "免费领取 %d 抽卡币" % pool.free_currency
	draw_button.text = "抽取 1 次（消耗 %d）" % pool.cost
	_refresh(false)


func _back_to_lobby() -> void:
	game.go("lobby")


func _claim() -> void:
	_refresh(true)
	var result: String = await game.claim_currency()
	status.text = "已领取" if result.is_empty() else result
	_refresh(false)


func _draw() -> void:
	_refresh(true)
	var result: Dictionary = await game.draw_character()
	if result.has("id"):
		status.text = "获得 %s" % Roster.character_name(result["id"]) if result["new"] else "抽到 %s（已拥有）" % Roster.character_name(result["id"])
	else:
		status.text = result["error"]
	_refresh(false)


func _refresh(busy: bool) -> void:
	var profile: Dictionary = game.profile()
	balance.text = "抽卡币 %s  ·  已拥有 %s 人" % [profile["currency"], profile["owned"].size()]
	claim.disabled = busy
	draw_button.disabled = busy or profile["currency"] < Catalog.draw_pool().cost
	back.disabled = busy
