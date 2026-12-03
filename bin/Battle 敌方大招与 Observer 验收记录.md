# Battle 敌方大招与 Observer 验收记录

> 历史版本。当前生产结算入口与复验方法见[领域函数内核验收](<./BattleRoom 领域函数内核验收.md>)。本文记录当时的决策和实现。


2026-12-02，Godot 4.7.2。两种计数都经过大厅 → 地图 → BattleRoom → 终局。正式瓦尔克和失血对照各自完成直接 Session、正常播放、跳过、无观察窗四路逐提交比对。

## 从一份 Skill 预报一次开大

| 配置 | 计满的事实 | 收到请求的窗口 | 成功、恢复与重新计数 |
| --- | --- | --- | --- |
| 正式瓦尔克，自身常规 Turn 完成 ×3 | 提交 14、27、40 分别关闭 Turn 5、13、19。提交 40 的第 2 条事实使进度到 3 | 同次提交到达敌方行动空档，预约米菈。开启 Turn 21，主施放为 40/action/1 | 同步链返回后第 32 条事实清零。提交 41 恢复 Turn 20。提交 51 再计为 1 |
| 同招改为自身实际失血 ×2 | 提交 12 实扣 162，计 1。提交 16 实扣 38，第 4 条事实使进度到 2 | 玩家 Round，提交 16 的技能演出受理并绑定阿尔班。提交 17 的演出完成回执兑现，开启 Turn 12 | 17/action/1 成功，第 26 条事实清零。提交 18 恢复 Turn 8。提交 19 再失血计 1；提交 21 的致死伤害计 2，阵亡角色没有再次施放 |

两行各有一次自动敌大，实付精力、充能都是 0，外部敌大命令均为 0。常规版请求为 `attempt/40/ultimate/1`，失血版为 `attempt/16/ultimate/1`。实录中的完整身份还含本场前缀。用清零事实的 `source_fact` 查生产者，用 `request_id` 查预约、进入及恢复，用 `successful_action_id` 查主技能与派生结清的先后。[正式 Skill](./10_Content/Characters/Enemies/瓦尔克/Skills/boss_ultimate.tres) · [对照 Skill](./tests/fixtures/ultimate_counter/loss_ultimate.tres) · [两份实录的因果摘录](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/counter-evidence.json>)

## 四路实录

同一种子 1239，每一行使用相同外部选择和演出完成回执。三个房间分别用独立新档入场，无观察窗房间验证节点未实例化。比较器核对配置、每份外部命令、完整提交状态与选项、事实、逻辑 trace、窗口和精确 RNG，只归一化各进程生成的本场台面 ID。两组均为我方胜利。

| 场景 | 每路外部命令（含回执） | 每路提交事实 | 终局精确 RNG | 导出 |
| --- | ---: | ---: | ---: | --- |
| 常规 Turn ×3 | 81 | 497 | `6522879285604877545` | [直接](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/turn-accepted-normal-direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/turn-accepted-normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/turn-accepted-skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/turn-accepted-without_observer_window.json>) · [比较](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/turn-accepted-comparison.txt>) |
| 实际失血 ×2 | 32 | 224 | `-8147318310402969183` | [直接](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/loss-accepted-normal-direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/loss-accepted-normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/loss-accepted-skip.json>) · [无观察窗](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/loss-accepted-without_observer_window.json>) · [比较](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/loss-accepted-comparison.txt>) |

## 定向验证

8 套 Flat GUT 合计 **82 通过，0 失败，0 跳过**。Godot 编辑器导入退出码 0。沙箱运行时报告 Windows 根证书库读取失败，检查最终运行日志未出现 GDScript 错误。验证范围为这里列出的套件和实房。[导入日志](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/import-final.log>) · [套件汇总](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/directed-suites.json>)

| 实际套件 | 通过 | 覆盖点 |
| --- | ---: | --- |
| [ultimate_observer](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/ultimate_observer-accepted.json>) | 10 | 两种计数、空目标与补位、饱和、实例隔离、成功才清零、旧回执、拒绝外部和派生绕过、回滚重试、跨窗回查 |
| [skill_configuration](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/skill_configuration-accepted.json>) | 5 | 改类别与装配、Inspector 属性和资源保存重载、技能 2 加价。我方大招改 60 费，59 时不可用，60 时按钮、状态与演出就绪，预约仍有 60，兑现扣到 0 |
| [enemy_round_budget](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/enemy_round_budget-accepted.json>) | 6 | 敌大零费与常规预算独立、普通 AI 和回合恢复 |
| [group_ultimate_target](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/group_ultimate_target-accepted.json>) | 2 | 预约主目标先阵亡，可补选时付一次费，无剩余合法目标时拒绝 |
| [combat_timelines](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/combat_timelines-accepted.json>) | 19 | 常规 Finish 前的预约、多份插入与补位、预约顺序及恢复 |
| [battle_session](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/battle_session-accepted.json>) | 12 | 正式 Session 输入、发布与回执边界 |
| [response_rewrite](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/response_rewrite-accepted.json>) | 4 | 事实交付、响应与派生结清 |
| [battle_core](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/battle_core-accepted.json>) | 24 | 战斗装载、核心技能、资源和候选边界 |

- **同窗和子窗。** 同一行动空档的两名敌人各自计满，A、B 先绑定两个有独立 ID 的父窗口请求。A 开大后玩家预约 C，实际 A → C → B，再返回普通窗口。观察窗可从 B 的清零追到首个就绪事实。
- **正常失格与求解错误。** 插入 Prepare 使施放者阵亡时，本次关闭并继续父队列，另一人可成功施放。如果只使预约的目标阵亡，本招关闭补选时，该尝试结束；下一合法窗口立即用同一就绪来源、全新请求及仍存活的目标施放。这个用例曾在一次提交跨两个窗口时复现漏收，收窄防重复边界后通过。派生求解超限时，整候选回滚，重试才消耗。[回归用例](./tests/silver/test_ultimate_observer.gd)
- **实房专项。** 常规预算显示 80，两次各付 40、两个常规 Finish 各回 40，下一轮仍显示 80。无观察窗下的敌方阵亡靠拢与后续出手也通过。[预算实录](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/budget-accepted.json>) · [站位实录](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/observer-governance/formation-accepted.json>)

## 实际落点与旧链清理

- 单次事实归 Bus 的有序交付。`DeliverFact.publish` 公布实际失血或 Turn 已关闭后，Observer 在同一候选上折算。跨提交保存的只有 `table.ultimate_counters[actor]` 中的技能、进度和首次就绪身份。观察入口与当前两种规则合在一个文件，候选失败时与资源、队列及 RNG 一起回滚。[事实交付](./30_BattleRoom/20_Combat/Resolution/Bus/Facts/DeliverFact.gd) · [观察规则](./30_BattleRoom/20_Combat/Observer/UltimateCounters.gd)
- `ReadyUltimates` 负责把已就绪的整批绑定到窗口，复用 Decision 的确定性目标抽样。Progression 负责先后、复核及恢复，UseSkill 负责双方的实际支付和结算。同一行动窗口已绑定的来源仅在该窗口去重。观察窗放到 View，接收已提交结果、独立标记的房间记录和失败诊断。[受理](./30_BattleRoom/20_Combat/Progression/Insertion/ReadyUltimates.gd) · [窗口与续接](./30_BattleRoom/20_Combat/Progression/BattleLoop.gd) · [实际目录](<./BattleRoom 重写目录结构.md>)
- 正式三份我方大招各配 100 充能。瓦尔克的普通 AI 只配置常规招序与预算。角色计时、旧周期、Finish 专门减时、Room 轮询代交、敌大专用外部意图、常规 Turn 大招和旧 Monitor 节点均已退役。原“常规放大招”“敌大扣精”“付费防御”夹具改为现行合法路径。正式源码、资源与测试的旧符号清查命令见下。
- Round、Turn、Action 的待办组织仍由现有 Progression 和 Resolution 分别持有。此次验收固定其交接所需的可观测行为，包含追加常规 Turn 正常计数、插入大招不计常规 Finish、系统补位及父窗口恢复。后置额外回合的玩法状态见[回合讨论](./战斗玩法讨论记录.md)。

## 在项目根目录复验

PowerShell 示例按本轮执行的参数组织。每次使用全新输出目录。`--wait-for-enemy-ultimate` 让实房驱动在正式瓦尔克开出一次大招前优先选择防御，战斗仍由生产代码推进。

```powershell
$engine = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
$out = Join-Path $env:TEMP ('magical-observer-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $out | Out-Null
& $engine --headless --path . --editor --import --quit --log-file "$out/import-final.log" | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }

foreach ($suite in 'ultimate_observer','skill_configuration','enemy_round_budget','battle_session','group_ultimate_target','combat_timelines','response_rewrite','battle_core') {
    & $engine --headless --path . --log-file "$out/$suite-accepted.log" --script res://addons/flat_gut/cli.gd -- "--suite=$suite" "--json=$out/$suite-accepted.json" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "$suite failed" }
    Get-Content -Raw "$out/$suite-accepted.json" | ConvertFrom-Json | Select-Object ok,passed,failed,skipped
}

foreach ($case in 'turn','loss') {
    $roomArgs = if ($case -eq 'turn') {
        '--encounter=res://10_Content/Battle/Encounters/regular.tres', '--wait-for-enemy-ultimate'
    } else {
        '--encounter=res://tests/fixtures/ultimate_counter/encounter.tres'
    }
    foreach ($mode in 'normal','skip','without_observer_window') {
        $stem = "$out/$case-accepted-$mode"
        $env:MAGICAL_BATTLE_TRACE = "$stem.json"
        $env:MAGICAL_DIRECT_TRACE = "$stem-direct.json"
        & $engine --headless --path . --log-file "$stem.log" --script res://tests/battle_room_smoke.gd -- --stage=explore "--mode=$mode" "--save-dir=$stem-save" @roomArgs | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "$case $mode failed" }
    }
    $prefix = "$out/$case-accepted"
    python tests/compare_battle_runs.py "$prefix-normal-direct.json" "$prefix-normal.json" "$prefix-skip.json" "$prefix-without_observer_window.json"
    if ($LASTEXITCODE -ne 0) { throw "$case diverged" }
}
```

另外两个实房专项及旧符号搜索如下。搜索无命中时 rg 返回 1。

```powershell
$env:MAGICAL_BATTLE_TRACE = "$out/budget-accepted.json"
& $engine --headless --path . --log-file "$out/budget-accepted.log" --script res://tests/battle_room_enemy_budget.gd -- "--save-dir=$out/budget-accepted-save" | Out-Null
$env:MAGICAL_BATTLE_TRACE = "$out/formation-accepted.json"
& $engine --headless --path . --log-file "$out/formation-accepted.log" --script res://tests/battle_room_formation.gd -- --scenario=enemy_gap --mode=without_observer_window "--save-dir=$out/formation-accepted-save" | Out-Null
rg -n 'cast_mode|CAST_INSERTED|CAST_REGULAR|boss_timer|ultimate_timer|ultimate_period|next_enemy_ultimate_intent|_propose_enemy_ultimates|CombatMonitor|without_monitor|refresh_reservations' 10_Content 20_World 30_BattleRoom tests
```

## 留给配置者的一道亲验题

用失血对照遭遇，把同一 Skill 的阈值从 2 改为 1，保留群攻、补选、种子与初始构筑。先预测第一次正数失血属于哪个 Round，是行动空档立即开大还是进入当前演出预约，以及一次开大应对应几次付款、清零和恢复。再用上面的 loss 三模式命令和新存档导出。到 `source_fact → ultimate_reserved → action_started → ultimate_counter_changed → ultimate_resumed` 逐项核对。原 ×2 对照资源可直接恢复。这一组留作用户独立亲验。
