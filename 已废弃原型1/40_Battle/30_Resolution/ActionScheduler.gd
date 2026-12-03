extends RefCounted
## @GenDomain: [40_Battle][Combat][Scheduler][Rev: 1] ActionScheduler drains derived actions after their enclosing action
## @GenChain: [Pending requests and updated candidate] -> (revalidate and run in request order) -> [Fully resolved candidate or chain error]
## @GenUnit: Return: Empty on completion or error on a runaway chain
## @Invariant: Authority: Derived action order | LegalPath: Run each valid request through ActionFlow | Never: Enter the flow recursively from a rule

const ActionFlow := preload("res://40_Battle/30_Resolution/10_Flow/ActionFlow.gd")
const MAX_REQUESTS_PER_INPUT := 128


static func drain(table: Dictionary, facts: Array[Dictionary], queue: Array[Dictionary]) -> String:
	var cursor := 0
	while cursor < queue.size():
		if cursor >= MAX_REQUESTS_PER_INPUT:
			return "本次行动的派生请求超出结算上限"
		var request := queue[cursor]
		cursor += 1
		if ActionFlow.can_start(table, request):
			ActionFlow.run(table, facts, queue, request)
	return ""
