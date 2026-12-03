extends Control
## @GenDomain: [10_Lobby][Navigation][View][Rev: 1] Lobby links to the prototype pages
## @GenChain: [Current save availability] -> (display entry buttons) -> [GameRoot requests]
## @GenUnit: Return: Lobby navigation controls
## @Invariant: Authority: Lobby button labels and route requests | LegalPath: Submit requests to GameRoot | Never: Replace the current page directly

var game: Node


func setup(root: Node) -> void:
	game = root


func _ready() -> void:
	%Battle.text = "继续战斗测试" if game.has_battle() else "战斗测试"


func _go_to(destination: String) -> void:
	game.go(destination)


func _open_guard_demo() -> void:
	game.go("battle", [], "guard_demo")
