class_name BattleStatus
extends Control

func present(frame: Dictionary, hint: String, caption: String = "") -> void:
	%Round.visible = not frame.is_empty()
	if %Round.visible:
		%Round.text = "第 %d 轮" % frame.round
	%Hint.text = hint
	%Caption.text = caption
