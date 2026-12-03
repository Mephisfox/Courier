class_name BattleResultPanel
extends PanelContainer
## @GenDomain: [30_BattleRoom][Combat][ResultPanel][Rev: 1] Present the winner and delivery feedback
## @GenChain: [Winner and World feedback] -> (show result and action text) -> [Player request to retry or leave]
## @GenUnit: Return: Painted terminal panel and button signal
## @Invariant: Authority: Terminal presentation | LegalPath: Forward the player's request to the room | Never: Save or navigate from the panel

signal action_requested


func show_result(winner: String) -> void:
	%ResultTitle.text = "战斗胜利" if winner == "ally" else "战斗失败"
	show()


func show_delivery(message: String, accepted: bool) -> void:
	%ResultStatus.text = message
	%ResultButton.text = "返回地图" if accepted else "重试保存"


func _button_pressed() -> void:
	action_requested.emit()
