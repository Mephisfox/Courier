class_name BattleEnemyMeters
extends Panel
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 5] Present enemy resources, equipped counter and published energy limit
## @GenChain: [Playback resources and committed budget] -> (fill bars and format the budget) -> [Enemy status controls]
## @GenUnit: Return: Enemy meters and budget display
## @Invariant: Authority: Enemy status appearance | LegalPath: Present the supplied values | Never: Recompute combat eligibility or spend


func present(unit: Dictionary, next_budget: int) -> void:
	%Health.max_value = unit["max_hp"]
	%Health.set_value_no_signal(unit["hp"])
	%Energy.present(unit["energy"], unit["max_energy"], unit["energy_unit"])
	%UltimateCounter.visible = unit.has("ultimate_counter")
	if %UltimateCounter.visible:
		%UltimateCounter.text = "大招 %d" % unit.ultimate_counter.remaining
	%EnergyBudget.visible = next_budget >= 0 and unit["hp"] > 0
	%EnergyBudget.text = "下轮耗精上限 %d" % next_budget
