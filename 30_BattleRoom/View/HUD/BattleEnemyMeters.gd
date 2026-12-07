class_name BattleEnemyMeters
extends Control
## Playback resources for one occupied field position.

func present(unit: Dictionary) -> void:
	%Health.max_value = unit.max_hp
	%Health.set_value_no_signal(unit.hp)
	%Energy.present(unit.energy, unit.max_energy, unit.energy_unit)
	%Charge.visible = unit.insertion_mode == "charge"
	if %Charge.visible:
		%Charge.max_value = unit.max_charge
		%Charge.set_value_no_signal(unit.charge)
	%UltimateCounter.visible = unit.has("ultimate_counter")
	if %UltimateCounter.visible:
		%UltimateCounter.text = str(unit.ultimate_counter.remaining)
