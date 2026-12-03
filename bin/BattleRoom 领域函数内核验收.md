# BattleRoom 领域函数内核 · 实施与验收

2026-12-02，Godot 4.7.2.stable.steam.ed1daf0bf。生产内核从 103 份 GDScript 加 9 份执行场景切换到 84 份 GDScript。9 个 FlowManager、6 个 ResolveManager 和 20 份双字母载体分别承担流程编排、本域编排和交接。World、房间、演出和观察窗继续使用自己的 Godot 场景。[目录导航](<./BattleRoom 重写目录结构.md>) · [治理方案](<./BattleRoom 领域函数内核治理方案.md>) · [本次运行原始证据](../tests/records/领域函数内核验收.zip)

本记录中的 `Operations`、`RuntimeState`、`SharedRules` 和 `Pipelines` 是当时的目录名。现行路径见[目录导航](<./BattleRoom 重写目录结构.md>)。

## 沿生产代码读顺序

一次输入从 Session 进入 Progression。普通施放和插入大招都经 `BattleResolution.cast_skill` 调用 CastSkill。读取已获准费用、实际支付、记账、开放支付响应、行动开始、按时点执行配置、行动结束、消耗行动次数、退出本次行动、兑现派生，这些交接都能在函数调用处定位。新的选择窗口由 Progression 开放。[外部入口](../30_BattleRoom/20_Combat/Resolution/Resolution.gd) · [施放编排](../30_BattleRoom/20_Combat/Resolution/Flows/10_CastSkill/FlowManager_CastSkill.gd)

- **顺序。** FlowManager_EffectSeries 按段、按当前目标调用一笔并等待返回。Flow_EffectTargets 负责段首取席位、本笔资格和弹射取样。群疗与伤害共用这处循环。Skill 和 Power 从同一动词绑定入口进入。十个现役动词、贡献的配置形式及可用位置见[Operation 讨论记录](<../Operation 讨论记录.md>)。[展开与返回](../30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd) · [目标计算](../30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/Flow_EffectTargets.gd)
- **写入。** 一笔伤害先收齐实际精力回执，`debits.complete` 交出 `DD_PaidShare`；只有收到该交接物，生命域才开始逐份裁决。独立实测中，目标初始精力分别为 75、60，同样扣 24 后，生命公式依次读取 51、36，实际失血分别为 28、57。回气响应出现在失血之后。缺一份回执时，候选在首次生命写入前失败。[跨域顺序](../30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd) · [生命域顺序](../30_BattleRoom/20_Combat/Resolution/Domains/HealthLoss/ResolveManager_HealthLoss.gd) · [顺序专项](../tests/silver/test_domain_order.gd)
- **ECA。** Hook 在所属公式被读取，交回贡献和具体实例。已成立事实由生产者给出声明和实际字段；父 Flow 显式进入同步响应。响应 Flow 捕获、排序、逐项复核，取得触发资格后执行内容效果。子响应结束恢复原事实及伤害身份，外层才进入下一笔。[响应入口](../30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/FlowManager_PowerResponses.gd) · [事实记录](../30_BattleRoom/20_Combat/Resolution/Context/Facts/Ctx_FactRecorder.gd)
- **默认与配置共用解析。** 例如技能支付和技能配置的 `change_energy` 共用精力裁决。目标还差 3 点满精时，请求回 18 实回 3，关联充能也是 3。开场的局外面板修正按各自配置独立初始化精力与充能；这个输入场景的区别在边界 Flow 中可查。[精力 Flow](../30_BattleRoom/20_Combat/Resolution/Flows/31_EnergyChange/FlowManager_EnergyChange.gd) · [自动边界](../30_BattleRoom/20_Combat/Resolution/Flows/60_Boundaries/FlowManager_Boundaries.gd)

### 9 组旧场景、29 个入口的实际去向

| 旧组 | 旧入口 | 当前函数或归属 |
|---|---|---|
| SkillUse | `settle_skill`、`use_skill`、`skill_effects` | `FlowManager_CastSkill.settle / use / effects`。 |
| EffectSeries | `effect_series` | `FlowManager_EffectSeries.execute`。 |
| PowerResponses | `power_responses` | `FlowManager_PowerResponses.respond`。 |
| FollowUps | `follow_ups` | `FlowManager_FollowUps.settle`；取下一项、入场复核、执行后返回。 |
| Boundaries | `battle_opening`、`round_started`、`turn_started`、`turn_ended`、`round_ended`、`cycle_ended`、`unit_entered`、`cycle_started`、`settle_clock_boundary` | 前七项分别落在 `FlowManager_Boundaries.opening` 及同名边界方法；`cycle_started` 由 `round_started` 调 `on_allied_round` 生成周期交接物，再进入 `respond_and_deliver`；共用时钟边界成为 `clock_boundary`。 |
| Damage | `settle_hit` | `FlowManager_DealDamage.settle`，返回到原效果或自动边界。 |
| EnergyAndCharge | `change_energy`、`settle_energy_change`、`deliver_energy`、`change_charge`、`resolve_charge` | `FlowManager_EnergyChange.change / settle / deliver`；`Resolve_Charge.change / add / ensure` 执行指定类型的充能变化。 |
| Healing | `restore_health` | `FlowManager_RestoreHealth.restore` 串起治疗域、采纳和响应。 |
| PowerLifecycle | `starting_powers`、`apply_power`、`change_power_count`、`tick_powers`、`mark_action_uses`、`finish_power_uses`、`retire_action_powers` | `FlowManager_PowerLifecycle.starting_powers`、`ResolveManager_PowerLifecycle.apply`、`Resolve_ChangePowerCount.change`、`FlowManager_PowerLifecycle.tick`、`Resolve_ConsumePower.mark_action_uses / finish_action`、`Resolve_ActionPowers.retire`。 |

**与目录预见的差异。** 已支付的伤害份额、规则时钟捕获的 Power 实例、配置效果的操作数等有真实生产者与消费者，分别成为 DD、PL、ES 载体。通用面板读取被攻击、治疗和防御共用，归 SharedRules。段计数和目标游标共享 Flow_EffectTargets；动词绑定按实际共性合并，专属伤害请求与派生请求分别有 Op 实现。RuntimeState 保留一次行动、候选请求和终止预算的独立寿命。原有的 9 个场景包数与 9 个 FlowManager 数量相同，新的 6 个域内编排另计。

**切换与清理。** 这次没有撤下正式技能、Power 或新增敌方大招机制。退出的是节点执行器、场景注入和释放、入口名索引、字符串跳转、共享可写 frame、节点路径日志和树形测试夹具。力竭仍生效，由准备房间从项目的 `battle/content/exhaustion_power` 配置装入 Catalog，内核在精力实际减少至零时使用已解析定义。旧执行树的树形、拖动和节点生命周期断言已退出；支付、回气、嵌套和插入后恢复等正式机制的断言迁入领域函数专项。[准备房间](../30_BattleRoom/10_Preparation/PrepareRoom.gd) · [正式 Session 专项](../tests/silver/test_domain_kernel.gd)

## 运行结果

从一个此前无 `.godot` 的新目录导入项目自有内容、World、BattleRoom、插件和测试，使用该副本运行下列定向测试。实际房间从工作目录的 World 入口运行；已核对两边用于求解、配置与测试的源码一致。

| 检查 | 实际结果 |
|---|---|
| Flat GUT 定向 13 套 | 107/107 项，1,777 条断言，0 跳过。逐项结果在证据包 `suites.json` 与各套 JSON。 |
| 调序 | 初始精力 90/100、充能 0。先回 18 再耗 20 得精力 80、充能 30；反序得 88、38。由正式 Session 施放两种配置。 |
| 多段和重入 | 两段群疗由 Skill 和 Power 发起，均按主目标、另一位、主目标、另一位写入。第一击引发反击时，结束顺序为子击、原第一击、第二击。嵌套失败也恢复父伤害与事件作用域。 |
| 自动效果与延后兑现 | 中毒在无施放身份的时钟边界结算，按来源区分；延后施放出队时复核，追加 Turn 由 Progression 审核。 |
| 回滚 | 循环响应或派生触及共同预算后整次候选丢弃。测试核对支付、预约、触发次数、请求、精确 RNG 和合法重试；原窗口可再次使用。 |
| 结构检查 | 扫描 84 个脚本，识别了 150 处 Manager 调用边。接受合法边，拒绝六种违规输入；向真实生命裁决源码的内存副本植入直调充能，报告具体文件和行。 |
| 真实房间 | 练习关 21 次输入、148 条提交事实；米菈普通遭遇 57 次输入、330 条提交事实。每组的直接 Session、正常播放、跳过、实际卸载观察窗全程逐步一致，均由我方获胜并回到地图。 |

校验覆盖状态、每步事实与顺序、窗口、可选项、精确 RNG、终局交接及观察窗实际装卸。证据包内两个遭遇各有四份导出和 `comparison.txt`，测试、导入和结构检查另存原始日志。环境在读取 Windows 根证书存储时给出系统提示，已逐条检查日志，未发现其他引擎错误或脚本错误。作者独立推演的结论留给作者填写。[证据包](../tests/records/领域函数内核验收.zip) · [现行四路比较入口](../tests/verify_battle_room.py)

### 复现

从项目根目录执行。第一条 Godot 命令导入资源，银级套件检查领域和房间行为，最后一条命令为两个遭遇各开三个独立测试档并生成四路实录。每条房间指令同时送给直接 Session，跨进程比较只归一化每场新生成的台面 ID，保留指令、台面、事实顺序、窗口、选项、诊断和精确 RNG。历史结构检查的原始结果保存在上方证据包中。

```powershell
$godot = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
& $godot --headless --path . --editor --import --quit
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --tier=silver | Out-Host
if ($LASTEXITCODE -ne 0) { throw 'Silver suite failed' }
$evidence = Join-Path $env:TEMP ('Magical-BattleRoom-' + [guid]::NewGuid().ToString('N'))
python -B tests/verify_battle_room.py --godot $godot --output $evidence
```

### 给内容作者的一道题

让凯德用 `breaker_hit` 攻击挂有回气符的瓦尔克。使用普通遭遇的初始面板，凯德基础攻击 54；瓦尔克 320 生命、0 防御，将精力设为 **24/100**、充能设为 0。请先写下瓦尔克的扣精、生命裁决读取的精力、失血量、回气响应取得触发资格的次数、实际回精，以及最终充能。可从技能、回气符和力竭三个资源及伤害 Manager 完成预测。[凯德技能](../10_Content/Battle/Skills/breaker_hit.tres) · [回气符](../10_Content/Battle/Powers/return_breath.tres) · [力竭](../10_Content/Battle/Powers/exhaustion.tres) · [伤害入口](../30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd)

写完再看证据包内 `domain_order.log` 的 `AUTHOR PROBE` 行，或执行 `--suite=domain_order --test=prediction_breaker_hit`。触发资格与失血事实的关联在该用例中独立断言，可据此区分“获得一次响应”和“回复了几点精力”。
