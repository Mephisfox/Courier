class_name Ctx_ResolutionLimits
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Rule][Rev: 1] Bound synchronous reactions and deferred actions within one candidate
## @GenChain: [Activated response or dequeued skill and cause identity] -> (charge one shared budget) -> [Permission or diagnostic]
## @GenUnit: Return: Empty on admission, limit details on failure
## @Invariant: Authority: Solver termination budget | LegalPath: Admit before execution | Never: Consume a Power's gameplay limit here

const MAX_WORK := 128
const MAX_NESTED_FACTS := 20

var used := 0


func admit(cause_id: String, fact_depth: int) -> Dictionary:
	if used >= MAX_WORK or fact_depth > MAX_NESTED_FACTS:
		return {"cause_id": cause_id, "work_used": used, "limit": MAX_WORK,
			"fact_depth": fact_depth, "max_nested_facts": MAX_NESTED_FACTS}
	used += 1
	return {}
