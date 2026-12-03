extends BattleRecordTimeline
## @GenDomain: [tests][Combat][TraceExport][Rev: 7] Bind acceptance runs to the room's production transcript exporter
## @GenChain: [Test output environment and real inputs] -> (use the room transcript) -> [Comparable JSON evidence]
## @GenUnit: Return: Test export environment key
## @Invariant: Authority: Test output location | LegalPath: Use the shared diagnostic projection | Never: Derive results from UI text

const OUTPUT_ENV := "MAGICAL_BATTLE_TRACE"
