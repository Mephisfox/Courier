extends Resource
## @GenDomain: [100_Content][Roster][Definition][Rev: 1] DrawPoolDef describes the prototype acquisition pool
## @GenChain: [Authored pool] -> (read ordered eligible units and cost) -> [Acquisition parameters]
## @GenUnit: Return: Pool, initial roster and price
## @Invariant: Authority: Static pool configuration | LegalPath: Roster consumes the pool with stored RNG | Never: Store player ownership here

@export var members: Array[String] = []
@export var starting_party: Array[String] = []
@export var cost := 1
@export var free_currency := 10
@export var prefer_unowned := true
