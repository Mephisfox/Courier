# BattleRoom 配置推演与验收

当前版本见[领域函数内核验收](<./BattleRoom 领域函数内核验收.md>)。以下为旧版配置和当时实录。


## 敌方大招与 Observer · 2026-12-02

两类计数各自完成直接 Session、正常、跳过与无观察窗的独立对照。正式瓦尔克在第三次自身常规 Turn 完成后开大，失血对照在玩家 Round 的第二次正数失血后预约。定向套件、两组逐步实录与本轮复验命令见[敌方大招与 Observer 验收记录](<./Battle 敌方大招与 Observer 验收记录.md>)。

以下为上一轮 BattleRoom 解析器重写的预测和验收存档。历史结果与当时的导出文件名保留，复现示例中的房间参数采用现行名称。

## 实施者预报 · 双重震波与回气符

在首次运行演武场之前锁定以下预测。World 编队将塞琳换入第三席，局外修正将其初始精力从 40 调至 6。第一轮她只用免费普攻，常规个人回合结束回 10，进入敌方轮时精力为 16。

教官只会使用「双重震波」，不扣精力。每段打完存活的四席再进第二段。塞琳两次失血归属同一次敌方施放，具有不同的伤害编号。第一笔失血触发回气符，16 → 20。第二笔落到同一限次上，精力仍是 20。敌方交棒后，塞琳的「技能 2」费用为 20，教官出现在可选目标中。若撤下回气符且保持其余输入相同，在这一窗口应只有 16 精力，技能 2 的目标列表为空。

这是跨域检查。作者配置的是实际失血、持有者、敌方施放、按整招限一次、回 4 精力；由伤害、精力与选招三处规则分别回答失血是否发生、实回多少、下个窗口能否选招。

[装备](../10_Content/Battle/Powers/return_breath.tres) · [塞琳装配](./10_Content/Characters/Ally/塞琳/combat.tres) · [敌方技能](../10_Content/Battle/Skills/paired_wave.tres) · [演武遭遇](./10_Content/Battle/Encounters/Practice/practice.tres)

## 实施者预报 · 罗恩的均衡与群疗

另一组演武将第三席改为罗恩，开局 6 精力和 100 充能，普通行动优先选择技能 2。先锁定以下预测，再对照运行。罗恩与阿尔班均衡时两人从 6／40 变为 23／23，各自的常规回合结束再回到 33。敌方对四席各造成两次 6 点失血。罗恩在敌方演出中预约大招，以米菈为主目标，实际施放一次支付 100 充能。第一段四人各回 10，第二段各回 2，每段都是米菈、凯德、罗恩、阿尔班。随后可继续原有推进并取胜。

[罗恩装配](./10_Content/Characters/Ally/罗恩/combat.tres) · [精力均衡](./10_Content/Battle/Shared/Skills/balance_energy.tres) · [两段群疗](../10_Content/Battle/Skills/group_restore.tres)

## 复现方法

以下命令在 Windows PowerShell 的项目根目录运行。每次选用全新输出目录。`--log-file` 记录 Godot 自身的加载错误；Flat GUT 还应检查 JSON 的 `ok`、测试数与跳过数。`Out-Null` 让 PowerShell 等待这个图形子系统的 Godot 进程。

```powershell
$engine = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
$output = Join-Path $env:TEMP ('magical-battle-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $output | Out-Null
& $engine --headless --path . --editor --import --quit --log-file "$output/import.log" | Out-Null
& $engine --headless --path . --log-file "$output/full.log" --script res://addons/flat_gut/cli.gd -- --all "--json=$output/full.json" | Out-Null
Get-Content -Raw "$output/full.json" | ConvertFrom-Json | Select-Object ok,passed,failed,skipped
```

每个房间模式从主场景进入，同一套规则输入同时交给另一个独立 Session。每个进程导出两份记录。比较器仅归一化本场入场 ID，比较实际命令、整个提交状态、精确 RNG、事实顺序、选项、窗口、终局和规则 trace。演出行单独验证。

```powershell
foreach ($mode in 'normal','skip','without_observer_window') {
    $env:MAGICAL_BATTLE_TRACE = "$output/$mode.json"
    $env:MAGICAL_DIRECT_TRACE = "$output/$mode-direct.json"
    & $engine --headless --path . --log-file "$output/$mode.log" --script res://tests/battle_room_smoke.gd -- --stage=composition "--mode=$mode" "--save-dir=$output/save-$mode" | Out-Null
}
python tests/compare_battle_runs.py "$output/normal-direct.json" "$output/normal.json" "$output/skip.json" "$output/without_observer_window.json"
```

跨进程读档以同一独立存档依次运行 `--stage=opening`、`--stage=finish`。第一程通过大厅实际抽卡、编队、保存，打完一次行动离场。第二程直接读取该档，获胜后制造一次保存失败，用结果面板重试，检查同一结果只增加一个修订号，最后返回已通关地图。两次应使用不同的实录文件名。

## 给内容作者留的出题入口

先从角色装配沿资源引用找到一个未验过的组合。在 Inspector 更改该角色的技能／开局 Power、该技能的效果或该遭遇的配置即可。也可保留 Content，用不同初始精力、队员或遭遇检验同一机制的边界。记录一个明确的预测，再运行 `explore`。运行者可以指定真实遭遇资源，房间驱动仍经地图入场。

```powershell
$env:MAGICAL_BATTLE_TRACE = "$output/explore.json"
$env:MAGICAL_DIRECT_TRACE = "$output/explore-direct.json"
& $engine --headless --path . --log-file "$output/explore.log" --script res://tests/battle_room_smoke.gd -- --stage=explore --member=罗恩 --preferred-slot=skill_2 --initial-energy=6 --mode=normal "--save-dir=$output/save-explore" | Out-Null
```

| 运行前请作者填写 | 运行后核对 |
| --- | --- |
| 选择哪份 Skill／Power，谁是施放者、持有者、施加来源 | `configuration` 中的装配、槽位、词汇及 `operation_source` |
| 哪些阶段会各读一次、谁会看到上一笔的写入 | 对应 `attempt_id` 的 `result.facts`、`effect_target` 和 `reaction_conditions` |
| 预计实际写入几笔、限次和资源如何变化 | `fact_sequence`、`damage_id`、触发实例与作用单位 |
| 下个窗口哪一招能选、可选哪些目标 | `result.window` 与 `result.player_options` |

用户独立预测与核验留给下一次亲验。两组实施者自验均使用运行前写下的预测。第一例中的“撤下回气符”是可另选的对照题。

## 实施结果与核验证据

验证环境为 Godot 4.7.2.stable.steam.ed1daf0bf，生产主场景进入地图，真实 `BattleRoom.tscn` 创建生产 Session。正式导入日志无加载错误。独立沙箱内运行 Godot 时会在插件启动前打印 Windows 根证书存储读取提示；实房和全量日志另行核查了脚本错误、断言和退出结果。[最终导入](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/final-import-godot.log>) · [Flat GUT 完整 JSON](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/flat-gut-final.json>)

| 项目 | 实际结果 |
| --- | --- |
| Flat GUT | 12 个套件，103 项通过，0 失败，0 跳过。原 83/83 为重写前的历史验收。 |
| 塞琳与回气符 | 21 条命令，148 条已提交事实，我方胜。敌方普通施放中第 16 条事实失血 12，第 17 条精力 16→20，第 33 条再次失血 12。第 13 步发布时 `flurry.targets` 包含教官。初始精力单独下调 1，则精力 15→19，同一步目标列表为空。 |
| 罗恩均衡与群疗 | 37 条命令，293 条已提交事实，我方胜。第 6 步均衡 23／23，第 9 步两人均为 33；第 10 步四席各失血两次，第 11 步仅预约，第 12 步付费且按预测顺序实际恢复 10×4、2×4。 |
| 输入与观察层独立 | 上述每组均有正常、跳过、无 Monitor 三个独立新档与独立导出。每个房间命令都与同一入场快照创建的直接 Session 完整比较。另用 Python 对比不同进程导出，此处仅替换本场表 ID，实写、规则 RNG、trace、选项和终局全部一致。 |
| World 离场 | 默认关开场进程 3 条命令，离场时未写战斗进度。重启载入同一编队后 49 条命令取胜。封堵测试档临时槽时通关未提前写入，解除后重试同一结果，存档修订号仅增加一次。 |
| 站位与预算 | 敌方靠拢 normal／skip／without_monitor 三场，我方空位补位和全灭末次补位各一场通过。另验敌方预算 80、两次各耗 40、两个常规 Finish 各回 40，下一轮重新发布 80。 |

**逐步实录**

- 塞琳：[直接 Session](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/final-composition-normal-direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/final-composition-normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/final-composition-skip.json>) · [无 Monitor](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/final-composition-without_monitor.json>) · [费用差一点的对照](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/below-price-final-composition-skip.json>)
- 罗恩：[直接 Session](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/warden-final-explore-normal-direct.json>) · [正常](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/warden-final-explore-normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/warden-final-explore-skip.json>) · [无 Monitor](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/warden-final-explore-without_monitor.json>)
- 进出房：[开场与中途离开](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/persist-final-opening-normal.json>) · [重启、胜利与存档重试](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/persist-final-finish-normal.json>)
- 实房专项：[敌方靠拢](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/formation-final-enemy_gap-normal.json>) · [跳过](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/formation-final-enemy_gap-skip.json>) · [无 Monitor](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/formation-final-enemy_gap-without_monitor.json>) · [固定空位](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/formation-final-ally_gap-normal.json>) · [末次补位](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/formation-final-last_chance-normal.json>) · [预算与 HUD](</C:/Users/admin/.codex/visualizations/2026/12/01/01a23187-530b-70a1-ba5b-1d0e8e6d12e8/battleroom-rewrite/budget-final.json>)

### 方案第 6 节的反例

| 边界 | 正例与反例 | 复现套件 |
| --- | --- | --- |
| 构筑能否改变下一窗口 | 实际失血两次、按敌方行动一次回精。改变一个开局点数，观察费用 20 的招式从有目标变为空列表。 | 上述两份塞琳实录 |
| 段、目标与来源 | 两段群疗每段先主目标再走席位；同样效果由 Power 启动时沿用段笔顺序。独立回合可以没有施放身份，施放者、挂载者、持有者可以分属三人。 | `effect_series`、`response_rewrite` |
| 采用与耗用 | 非致死攻击保留两个免死，致死时仅优先者耗用。攻击修正若在其公式位置取整后没有改变输出，有限次数保留；负向贡献将原始伤害压为 0 可以耗用。 | `damage_rewrite`、`battle_core` |
| 组写与同步可见 | 2／8 均衡为 5／5，第一人的条件可看到双方已相等；普通逐人修改时该条件失败。可重入的组先发布所有实写，再处理响应，后续新写 B=6 在画面上保持。多承受者伤害中的精力先 15 后 22 同样有逐帧断言。 | `effect_series`、`response_rewrite`、`damage_rewrite` |
| 延后与回滚 | 入场先申请追击再补费用，兑现看到补后的状态。费用不足、目标不合法、跨阵营追加 Turn 均有可关联的拒绝记录。无限回精／扣精触发诊断，丢弃候选内资源、限次、请求及规则 RNG；失败的预约完成保留整个队列与原窗口，修复循环后可重试。 | `battle_core`、`battle_session`、`response_rewrite` |
| 替换与到期 | 同一时点原实例先被刷新时，后续候选复核跳过旧实例；已入队的伤害保留入队系数。不同定义可复用阵营时钟，到期先卸载，再以剩余时间 0 的离场实例执行响应。 | `dot_lifecycle`、`exhaustion` |

运行单套时，把全量命令的 `--all` 换为如 `--suite=damage_rewrite`，并指定新 JSON 文件。未替任何用户登记亲验通过。[专项测试目录](./tests/silver) · [跨进程比较器](./tests/compare_battle_runs.py)

### 此次替换及清理

- `SkillDamageEffect` 的专用索敌和逐击循环、Operation 内的旧整笔伤害主体、可写的伤害窗口、旧事件总线与旧响应解释器退出正常链。行动、阶段伤害与采纳都从新入口结算。旧 `scale_damage` 修改待扣字段的断言改为开放点字段校验和整数公式结果；零实损不触发 `health_lost`。
- 词汇新增或明确了 `deal_damage`、`restore_health`、`change_energy`、`balance_energy`、`refill_energy`，并区分调用时直接结算的效果和稍后处理的 `request_action`／`request_turn`／`request_damage`。互斥致死保护、受疗倍率和阻回精均有领域声明的贡献读取点。实际 Content 能以同一条规则支持多个来源。
- 开场专用技能、预绑目标与独立开场 AI 分支退出。普通敌招按可用资源、预算及优先顺序选择。旧站位验收依赖开场强制攻击指定角色，现通过普通技能、合法目标和真实地图配置构成相应局面。
- 删除无执行责任的阶段实例、Action 上的 Power 转发、只为测试造意图的 Session 方法、重复的伤害编号列表、复制实写的 DamageResult、单纯包装字典的 BattleState。演出读取 `action_started`、`unit_entered` 和 `power_changed`，退役重复的 `shot`、`replacement`、`power_count_changed` 事实。
- 测试保留实际驱动与断言；移除无人装载的旧援护与精力演示夹具，保留被时钟测试读取的中毒资源。生产房间不调用重放驱动。对当前项目源码、场景、资源及测试检查已退役类名／路径、失配的 UID、空战斗目录、未使用的外部资源引用。旧原型和参考项目独立存放。
- 实际采用的局部决定包括一至三名敌人的遭遇、群体按段首存活席位取样、弹射只在有多个候选时取随机数、致死互斥同优先按挂载顺序。塞琳的回气符、罗恩的均衡与群疗是本次技术验收也能在正式装载入口选用的装配。

[当前目录与预见的差异](<./BattleRoom 重写目录结构.md>) · [实际调用与写入边界](<./Battle 要素交接词典.md>)
