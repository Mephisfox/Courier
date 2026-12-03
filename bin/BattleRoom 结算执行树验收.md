# BattleRoom 结算执行树 · 交接与验收

> 历史执行树版本。下文的场景、节点路径和记录属于该版本，当前入口见[领域函数内核验收](<./BattleRoom 领域函数内核验收.md>)。

## 从玩家的选择找到下一次写入

在 Godot 按下表直接打开对应场景。场景根下是按名字调用的规则入口。在入口下沿英文阶段和子节点向下读，兄弟按编辑器显示次序执行。遇到条件或循环，先看进入条件、循环单位和返回值。实际访问的规则以完整节点路径记入 `rule_entered`，可对上同一候选的行动、事实及响应身份。

| 原入口或需求 | 当前生产路径 | 返回和后续 |
|---|---|---|
| 地图进场和初始面板、Power | World → PrepareRoom → Session.begin → [Boundaries](./30_BattleRoom/20_Combat/Resolution/Flows/60_Boundaries/Boundaries.tscn) 的 `battle_opening` | 调整初值、附上开局 Power 后进入首个阵营轮。 |
| 玩家、AI 及插入大招施放 | Session.submit → Progression 确定机会与支付 → [SkillUse](./30_BattleRoom/20_Combat/Resolution/Flows/10_UseSkill/SkillUse.tscn) 的 `settle_skill → use_skill` | 付一次费，按时点执行配置，结清整招、关闭行动，再取延后请求。插入 Turn 的开始与恢复归 Progression。 |
| Skill 的配置阶段与逐笔展开 | [SkillUse](./30_BattleRoom/20_Combat/Resolution/Flows/10_UseSkill/SkillUse.tscn) 的 `skill_effects` → 作者 Operation → [EffectSeries](./30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/EffectSeries.tscn) | 走完当前目标及同步响应才取下一笔，一段结束才取下一段。Power 复用同一展开入口。 |
| 伤害与资源变化 | [Damage](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Damage/Damage.tscn) 的 `settle_hit`、[EnergyAndCharge](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Energy/EnergyAndCharge.tscn) 的 `settle_energy_change`、[Healing](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Healing/Healing.tscn) 的 `restore_health` | 父 Flow 读取领域结果，决定何时进入下一个域、何时结清响应。支付和受击在各自的交付边界复用资源变动。 |
| 实例募集、同步响应和后续施放 | [PowerResponses](./30_BattleRoom/20_Combat/Resolution/Flows/50_PowerResponses/PowerResponses.tscn)；[FollowUps](./30_BattleRoom/20_Combat/Resolution/Flows/70_FollowUps/FollowUps.tscn) | 固定本次响应者，排序，轮到时复核、占用限次并执行。同一事实的响应全部返回才能继续。派生技能由外层逐项复核。 |
| Power 生命周期 | [PowerLifecycle](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Power/PowerLifecycle.tscn) → 挂载、次数或期限对应的入口 | 领域节点写入实例，父 Flow 按顺序交付实际事实并结清同步响应。 |
| 开轮、收轮、周期、个人 Turn 和补位 | [Boundaries](./30_BattleRoom/20_Combat/Resolution/Flows/60_Boundaries/Boundaries.tscn) 中与事件同名的入口 | Progression 写轮与席位，具名入口处理快照、事实、自动效果与资源变动。额外 Turn 在推进边界受理。 |
| 胜负、提交、演出、回地图 | [Progression](./30_BattleRoom/20_Combat/Progression/Battle/FinishBattle.gd) 判定终局 → [Session](./30_BattleRoom/20_Combat/BattleSession.gd) → [Room](./30_BattleRoom/BattleRoom.gd) → [交回结果](./30_BattleRoom/30_FinishRoom/DeliverResult.gd) | 失败只返回诊断。成功结果供正常演出、跳过与可选的只读观察窗使用。 |

## 与前版和预见目录的差异

查一次受击先扣精后扣血，打开 [Damage](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Damage/Damage.tscn) 的 `settle_hit/ResourceAndHealthSettlement`。里面先访问 `SettleEnergyForAllShares`，再访问 `SettleHealthLosses`。查看精力实扣与关联充能，打开 [EnergyAndCharge](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Energy/EnergyAndCharge.tscn) 的 `settle_energy_change`，按 `ResolveEnergy → ResourceConsequences → ReturnActualChange` 阅读。

此前每份入口或子树经常单存场景，共 37 份。现有 9 份生产场景、103 份脚本。内核脚本装载场景并校验 29 个具名入口。原 28 个名字继续可用。收拢时增加的 `settle_clock_boundary` 只存一份顺序，供 `turn_started`、`round_ended` 和 `cycle_ended` 各自绑定时钟与对象后调用。开轮和收 Turn 有各自的执行树。[完整场景目录](<./BattleRoom 重写目录结构.md>)

规则入口与标记 `scope_owner` 的 Resolve 子树各有自己的调用数据。只接收 `requires` 和在场的 `optional_inputs`，成功后只交回 `produces`。同一次结算仍共用战斗候选。子树可内嵌或单存，边界由节点声明。无脚本的普通 Node 可以包住连续步骤，作为可折叠的英文阶段组。执行与校验沿相同树序穿过分组，组名出现在子节点的诊断路径中。[规则执行](./30_BattleRoom/20_Combat/Resolution/BattleRuleNode.gd)

### 上一轮执行树重写的玩法记录

主动敌大观察、计数状态、预约来源和计数项已从正式内容退出。窗口读者可以装卸。罗恩的技能 2 改用现役 [power_hit](../10_Content/Battle/Skills/power_hit.tres)。旧均衡技能、专用结算与断言退役。候选与规则调用的数据寿命分别由 Session 和当前调用负责。敌大两种旧计数的[历史实录](<./Battle 敌方大招与 Observer 验收记录.md>)可供今后重新出题。

**主动改写了一条旧断言。** 一笔受击先结清所有承伤者的精力和充能。随后，每位承伤者依次跑完自己的生命公式和实扣，再轮到下一位。此前“全员先算血、全员再写血”的实现顺序在此退出。父 Flow 等所有承伤者写完，才按实际结果登记各份事实并逐一结清响应。演出可呈现零失血的一击，响应实际失血的 Power 只收到正失血。多目标施加 Power 时，每次访问的 `visits[i].reads` 各自记录该对象的免疫来源。[Damage](./30_BattleRoom/20_Combat/Resolution/Flows/Domains/Damage/Damage.tscn)

## 内容作者亲验题

**先填预测，再展开下面的命令。** 用正式米菈大招指向一名开局仍有力竭的队友。米菈攻击 38、充能 100；莉薇娅生命 10，缺失生命超过 60，精力与充能都是 0。当前是我方第一个常规行动窗口。通过玩家的插入窗口施放一次大招。请预测下列四项。

1. 米菈在哪个 Turn 支付哪种资源，付几次？
2. 莉薇娅的精力与充能各变多少，可看到几份实际回精事实？
3. 莉薇娅的生命变多少，治疗归属哪个 Turn？
4. 完成演出后，原常规机会交给谁？

从 [medic_ultimate](../10_Content/Battle/Skills/medic_ultimate.tres) 和 [exhaustion](../10_Content/Battle/Powers/exhaustion.tres) 出发，打开 SkillUse、EnergyAndCharge、Healing。该题在测试局面中引用两份正式资源，按 Session 的实际选择窗口提交。另选组合可使用[真实房间驱动](./tests/run_resolution_acceptance.ps1)的 explore 模式。

<details><summary>预测写完后，运行亲验题</summary>

```powershell
$godot = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
& $godot --headless --path D:/Magical --script res://addons/flat_gut/cli.gd -- --suite=execution_tree --test=medic_ultimate_targets_exhausted_ally
```

终端输出四个终值依次为施放者充能、目标精力、目标充能、目标生命，随后是演出结束后的窗口类型。测试同时核对实际治疗事实、插入 Turn 身份、回精事实数和恢复后的常规行动人选。[推演与断言](./tests/silver/test_execution_tree.gd)

</details>

用户独立亲验待执行。

## 本轮验收与复现

上一轮场景收拢时，Godot 4.7.2 导入成功，Flat GUT 全量 14 套、119/119，1,965 项断言。下方两组实房各自对比三种播放配置与直接 Session，并按相同输入对照收拢前的存档实录。[场景收拢报告与逐步记录](./tests/records/结算执行树场景收拢验收.zip) · [收拢前基线](./tests/records/结算执行树验收.zip)

去掉总装场景后复跑执行树专项 14/14，共 112 项断言。源码与场景检查确认 29 个具名入口、字面调用、资源路径及 Pipeline 领域边界。两组实房分别以原输入重跑 21 步和 57 步，三种播放配置与直接 Session 四路一致，连同 `rule_entered` 在内的完整逐步轨迹也与场景收拢后的记录相同。

**顺序由谁决定。** 在生产内核装入一份有真实精力变动节点的场景副本，初始精力 90/100、充能 0。其余条件相同，记录下表。第三次将同一个节点移回原位。节点列来自实际访问轨迹，数值来自该次候选的领域写入。[场景副本源](./tests/fixtures/execution_tree/EnergyOrder.tscn) · [实验和断言](./tests/silver/test_execution_tree.gd)

| 实际经过的子节点 | 精力终值 | 充能终值 | 两次实际精力变动 |
|---|---:|---:|---|
| Recover18 → Spend20 | 80 | 30 | +10、−20 |
| Spend20 → Recover18 | 88 | 38 | −20、+18 |
| Recover18 → Spend20 | 80 | 30 | +10、−20 |

把 `SettleHealthLosses` 移到扣精之前，结构诊断指出 `Damage/settle_hit/ResourceAndHealthSettlement/SettleHealthLosses requires energy_after_by_recipient before this stage`。把这份场景交给 Session，开局即退回原检查点，实际规则访问与提交事实均为零。把精力转充能移到精力写入之前，或移除治疗的实际写入，也会指出具体的缺失产物。删除逐目标或逐承伤者循环依赖的子节点，能查出每次循环缺少的返回值，即使绕过装载校验运行也会停止候选。开发者可以移动技能开放时点，重复或漏装时点会得到具名错误。

把回精和耗精分别包进嵌套阶段，状态与事实逐项相同，组本身不会产生访问记录。拖动整组，精力从 80 变成 88，移回后恢复 80。另一项实验让治疗的写入读取父层独有的 `stage`。同一子树内嵌、单独保存再加载时报告相同的越界位置；在子树入口声明该输入后两级契约接通。入口重名也会使内核拒绝结算。[三个回归用例](./tests/silver/test_execution_tree.gd)

| 玩法问题 | 本轮观测及入口 |
|---|---|
| 支付、回精和回血能否分别预测？ | 米菈技能 2 支付 20 精力。对离上限 3 点的队友请求回精 18，实际回精 3；随后以米菈的 38 攻击和 63% 治疗系数回复 24 生命。米菈与目标分别获得 20 和 3 充能。关联充能和精力由同一份实际精力变动事实交付。[米菈技能](../10_Content/Battle/Skills/medic_heal.tres) |
| 通用展开能否解释多段治疗和伤害？ | 两段群疗指定甲，场上另有乙。Skill 和 Power 触发同一词都依次得到甲、乙、甲、乙。两段伤害第一击引起反击时，三笔伤害的完成 ID 依次是 2、1、3。反击先返回第一击，第一击再返回第二段。另一项回气用例中，两击各扣 12 精力、25 生命，中间回精 4，只触发一次。[展开验证](./tests/silver/test_effect_series.gd) · [重入验证](./tests/silver/test_execution_tree.gd) |
| 自动边界与延后请求何时兑现？ | 中毒可以在没有当前 Skill 的边界结算，保有来源与请求身份。响应申请的对方阵营个人 Turn 在 Progression 复核时被拒；播放期间预约的玩家大招可插在敌方 Turn，并在结束后归还推进权。[自动时钟](./tests/silver/test_dot_lifecycle.gd) · [请求与插入 Turn](./tests/silver/test_battle_session.gd) |
| 边界后失败会留下哪些东西？ | 循环派生在支付、使用次数及候选 RNG 已有变化之后达到上限。Session 交付失败诊断，维持提交前的检查点。随后在同一窗口提交合法输入，与全新 Session 直接提交这份合法输入所得状态、窗口、选项和事实一致；新的求解尝试有独立标识。预约用例另核对失败后队列完好，纠正循环条件后可按原次序兑现。[候选与重试](./tests/silver/test_battle_session.gd) · [同步响应终止保护](./tests/silver/test_response_rewrite.gd) |

### 真实房间与独立求解

每组固定同一配置、种子 1239 和输入。独立 Session 与三次实房运行逐步比较窗口、合法选项、已提交事实、实际规则轨迹、状态与完整 64 位 RNG。三次实房各用新的存档，分别验证正常播放、确有跳过播放、确已卸下观察窗。各自从 World 进入，胜利后回到 Map，地点标为已通关。比较时归一化每次入场产生的房间身份。[比较器](./tests/compare_battle_runs.py) 同版逐项比较全部轨迹。跨版本只略去变化的节点访问诊断及轨迹行号，其余玩法轨迹、指令、状态、事实、窗口、合法选项和 RNG 逐步相同。演武场脚本在凯德出手的演出窗口预约米菈大招。

| 配置 | 每路指令 | 每路已提交事实 | 四路比较 |
|---|---:|---:|---|
| 演武场，塞琳初始精力 6 | 21 | 148 | 一致，我方胜 |
| 正式三敌，米菈初始精力 40、充能 100，优先技能 2，在敌方 Round 预约大招 | 57 | 330 | 一致，我方胜 |

从项目根目录运行。每次另选新的输出目录，脚本会保留 `direct.json`、三份实房 JSON、日志、存档和 `comparison.txt`。

```powershell
$godot = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
& $godot --headless --path . --editor --import --quit
python tests/check_resolution_boundaries.py
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --suite=execution_tree
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --all
$runDir = Join-Path $env:TEMP ('magical-tree-' + [guid]::NewGuid().ToString('N'))
$baseline = Join-Path $runDir 'previous'
Expand-Archive -LiteralPath './tests/records/结算执行树验收.zip' -DestinationPath $baseline
& ./tests/run_resolution_acceptance.ps1 -OutputDirectory (Join-Path $runDir 'composition') -BaselineReport (Join-Path $baseline 'accepted-composition/direct.json')
& ./tests/run_resolution_acceptance.ps1 -OutputDirectory (Join-Path $runDir 'medic-regular') -Stage explore -Member '米菈' -InitialEnergy 40 -PreferredSlot skill_2 -Encounter 'res://10_Content/Battle/Encounters/regular.tres' -BaselineReport (Join-Path $baseline 'accepted-medic-regular/direct.json')
```
