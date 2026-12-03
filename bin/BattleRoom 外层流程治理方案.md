# BattleRoom 外层流程治理方案

2026-12-03 采访定稿。本轮交付范围是现有战斗外层的治理。计数大招进入下一轮。用户选择让 `InputRecord` 从最小职责起步，首版只承接一次输入的有序事实与 trace。本文是实施方案，配套的[Goal Mode 提示词](<./BattleRoom 外层流程治理 Goal Mode Prompt.md>)可直接交给下一次施工任务。

## 从一个可以推演的场景验收

一次普通攻击打开演出窗口，玩家依次预约甲、乙的大招。在甲的演出里又预约丙。读外层代码，应当能推出 **甲施放 → 丙施放并结束自己的插入 Turn → 甲结束自己的插入 Turn → 乙重新检查资格并施放 → 乙结清 → 原常规 Turn 继续收尾**。能够指出乙在哪个窗口排队、丙的回执恢复谁、哪个调用会重新读取目标，才算把顺序写进了架构。[现有 Session 用例](./tests/silver/test_battle_session.gd)

目前 Session 的 `submit()` 和 `complete_playback()` 直接调用 `_progression.insertions`；常规行动的受理与施放分在 Session 和 Progression；玩家选项为了查询已有预约会调用插入流程。现有行为可用于核对，目录迁移需要同时修正这三条接线。

## 目标目录

房间的外壳继续由 `BattleRoom.gd` 对接 `10_Preparation/`、`20_Combat/`、`30_ResultDelivery/`、`View/` 与 `Diagnostics/`。本轮生产目录如下。

```text
30_BattleRoom/20_Combat/
├─ Session/
│  ├─ BattleSession.gd
│  ├─ BattleCandidate.gd
│  ├─ BattleWindow.gd
│  ├─ BattleIntent.gd
│  └─ BattleUpdate.gd
├─ Progress/
│  ├─ ProgressManager_Progression.gd
│  ├─ Progress_FinishBattle.gd
│  ├─ Round/
│  │  └─ Progress_Round.gd
│  ├─ Turn/
│  │  ├─ Progress_Turn.gd
│  │  └─ Progress_ScheduleRequestedTurns.gd
│  ├─ Action/
│  │  ├─ ProgressManager_RegularAction.gd
│  │  └─ Progress_AdmitSkillAction.gd
│  └─ Insertion/
│     ├─ ProgressManager_Insertions.gd
│     ├─ Progress_EnterReplacement.gd
│     └─ Turn/
│        └─ Progress_InsertUltimate.gd
├─ ActionValidation/
│  └─ SkillActionValidator.gd
├─ Decision/
│  ├─ PlayerActionOptions.gd
│  ├─ EnemyActionOptions.gd
│  └─ EnemyActionPattern.gd
├─ BattleData/
│  ├─ InputRecord.gd
│  └─ BattleState/
│     ├─ Units/
│     │  ├─ UnitState.gd
│     │  └─ Formation.gd
│     ├─ Powers/
│     │  └─ PowerInstance.gd
│     └─ Progression/
│        ├─ RoundState.gd
│        ├─ TurnState.gd
│        ├─ EnemyRoundBudget.gd
│        └─ InsertionState.gd
└─ Resolution/                       现有入口、Flows、Domains、Context、Validation
```

`ProgressManager_` 标明读者从哪里读调用、等待、分支和返回。`Progress_` 标明有明确玩法归属的执行步骤。普通数据、资格规则和决策文件沿用职责名。Resolution 只随真实调用点调整外部类型引用，沿用当前内核及其装载期校验。

## 谁交给谁

**Session 与数据。** 外部以开战、提交选择、演出完成三种方式驱动 Session。Session 核对输入身份，在候选局面上调用主流程，最后提交并发布 Update，或返回拒绝、回滚结果。窗口是对外交互描述；一个演出窗口可以跨多个提交步接纳预约。普通行动核对对应角色的个人 Turn 身份；演出预约按所属演出身份匹配；迟到的父窗完成回执不能消费子窗。输入类型、窗口描述、选项、错误状态以及提交/重试的可观察语义沿用现行接口。

**Candidate 与 InputRecord。** Candidate 持有工作台面、catalog、请求、限额、当前行动与嵌套伤害/事件作用域、因果栈及失败状态。Candidate 在写入发生时提供当时的执行身份，InputRecord 接收事实与 trace，分别维护 `fact_sequence` 和 `sequence` 及两者原有的引用关系。维持 seal 时附加演出身份的约定。成功由 Update 带出已提交事实和 trace；失败诊断可保留 trace，上一局面、队列及 RNG 可继续使用。原指令、最终状态和跨步实录分别走既有 Intent、Update 和 Diagnostics 交接。战斗数据的记录不启动 Power、插入或 UI。

**Round、Turn、Action。** 主流程保有各返回点和重新检查局面的机会。`PrepareRound + FinishRound` 合到同一文件，分别调用 `begin_round`、`finish_round`、`finish_cycle`；结清敌方 Round 后回到主流程再决定是否进入 Cycle Finish。`PrepareTurn + FinishTurn` 合为公共 `open` 和 `finish(reason)`。开放时先写 OPEN 再交付 turn_started；结束时等待 turn_ended 的同步响应和收尾，成功后写 CLOSED 并交付 turn_finished。追加常规 Turn 的资格与排程归 Turn，获准后登记为待开放。玩家仍能从本方开放的个人 Turn 中选人。

**常规行动、验证与决策。** 从现有 `BattleSession._admit_action` 和 `BattleProgression.settle_main_action` 提取一条完整的常规流程。绑定行动和身份 → 按当时的个人 Turn 与技能条件受理 → 对敌方提案复核并在受理后接纳其 RNG → 调用 `BattleResolution.cast_skill` → 即时技能记录本 Turn 已用，普通技能标记等待收尾 → 打开演出窗口。Action 的公共步骤与插入大招复用“对本次技能行动复核并交出核准费用”，每个调用方决定读取时点及失败后的返回。实际支付继续由 Resolution 执行一次。

`SkillActionValidator` 供选项预览、常规施放、大招及内核派生共用，负责各途径的装配要求、动态费用、目标与已配置的预约目标补选。派生普通技能保留自己的装配规则。结束个人 Turn 的资格归 Turn；玩家菜单和接收指令时读取同一判定。迁移时一并查 `Validate_PowerContribution` 对技能加价贡献声明的引用。`EnemyActionOptions` 独立提供合法选项，推进器也借此判断敌人能否行动。`ChooseEnemyAction` 改为 `EnemyActionPattern`，吸收只有它使用的 `BattleTargetDraw`。预览使用 RNG 副本，重复预览、拒绝和整次回滚均可复现。

**插入与恢复。** 当前演出身份、本窗 FIFO、父窗剩余请求及所捕获的 finish_turn_id 归 `InsertionState`；开局初始化、玩家选项和插入流程共读这一份状态。插入 Manager 决定立即兑现、预约入队、停在子窗及恢复父窗。保留普通行动空档可立即插入与演出中允许连续预约这两条路径。大招在预约、出队、独立 Turn 打开后三处按对应局面复核。开 Turn 后失格要结束刚打开的那个 Turn；求解失败按 Session 的整次回滚处理。补位执行入场效果后返回原推进位置。常规推进与插入返回时各自的追加 Turn 受理点须能从调用处读出。

## 施工顺序

1. 在改动前采集两场真实遭遇基线，记下既有失败。盘点准备房间初始化、Session/Room/View、Resolution 的派生调用与配置校验，以及直接构造旧 Prepare/Finish 的测试。源码移动时同步处理 Godot UID、`preload`、场景资源引用及全局类名。
2. 先分离 Candidate、InputRecord 和 InsertionState，接通现行发布、候选回滚、选项查询与开局初始化。以现有诊断原始字段和每笔索引作对照。
3. 贯通常规行动与插入大招两条生产路径，合并 Round/Turn 的开闭实现，分开 Action 的受理时点与 Validator 的规则。把 Session 对具体插入执行器、开战结算和玩法分支的直连收回主流程。保留内层派生复核的原时点。
4. 切换其余生产调用、定向测试和当前目录导航，移除迁移后失去用途的旧入口。按项目 [3G1I 文件头纪律](./3G1I.md) 核对修改过的脚本。验收时从外部三个正常入口反查调用图，并用实际运行核对每个返回点。

## 验收和证据

| 问题 | 可区分的结果 | 现有入口 |
|---|---|---|
| 子窗结清后回到谁 | 甲、丙、乙按开篇顺序执行，父队列的乙仍不能重复预约；错误回执不能结束当前子窗 | [Session 嵌套预约及重试](./tests/silver/test_battle_session.gd) |
| 哪些写入一起回滚 | 预约兑现后故意触发求解失败，检查局面、预约、费用、Power 和精确 RNG，原窗口能够重试；失败 trace 可读 | [Session 专项](./tests/silver/test_battle_session.gd) |
| Round 的开闭在哪里返回 | 敌方 Round 开始的持续伤害击倒我方角色，补位后继续敌方首动；敌方 Round 结束的持续伤害结清后只过一次 cycle_ended | [战斗时序测试](./tests/silver/test_combat_timelines.gd) |
| 机会、施放和响应有无混用 | 追加普通 Turn 给出新机会；即时技继续本 Turn；派生在内核复核。AI 预览及拒绝保持 RNG，支付在施放端发生一次 | [Session 专项](./tests/silver/test_battle_session.gd) · [时序专项](./tests/silver/test_combat_timelines.gd) |
| 人能否顺着目录核对组合 | 在普通施放与同步响应中各选一笔，按实际入口指出资格读取、写入、带因果身份的事实和返回点；核对 Diagnostics 的原始行和请求引用 | [四路实录驱动](./tests/verify_battle_room.py) |

以下命令在项目根运行。先用本机 Godot 和一个新证据目录采改前基线，施工后使用同一环境采改后结果。四路脚本会自己创建目标目录。

```powershell
$godot = 'F:/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
$evidenceRoot = Join-Path $env:TEMP ('magical-outer-flows-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
& $godot --headless --path . --editor --import --quit
python -B tests/verify_battle_room.py --godot $godot --output (Join-Path $evidenceRoot 'before')
```

施工后继续使用同一个 `$evidenceRoot`。

```powershell
& $godot --headless --path . --editor --import --quit
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --suite=battle_session
& $godot --headless --path . --script res://addons/flat_gut/cli.gd -- --tier=silver
python -B tests/verify_battle_room.py --godot $godot --output (Join-Path $evidenceRoot 'after')
```

每轮驱动在 `composition` 与 `medic-regular` 各采直接 Session、正常播放、跳过、卸载观察窗四路，比较完整发布、实录索引、请求路径与终局交付。同一版本四路一致仍可能掩盖四路共有的回归。对两个版本各遭遇的 `direct.json` 再调用驱动内的 `compare` 比配置及逐步发布，调用 `settlement_items` 比原始行和请求映射；从房间记录核对终局回地图。保留基线、改后证据位置、实际命令和差异。旧实录中恰好出现的行为先标为实现证据；若偏差涉及未确认的玩法，由用户裁决。结构验收以能沿新入口读出上述顺序为准。

两轮采集成功后，可在同一 PowerShell 中直接比较。历史《BattleRoom 外围治理验收.zip》的 direct.json 早于当前诊断格式，缺少 `items` 和 `request_paths`；改前基线须由本次工作区的驱动采集。

```powershell
@'
from pathlib import Path
import sys

sys.path.insert(0, "tests")
from verify_battle_room import ENCOUNTERS, compare, read_trace, settlement_items

root = Path(sys.argv[1])
for name in ENCOUNTERS:
    before, after = [root / version / name for version in ("before", "after")]
    old, new = [read_trace(folder / "direct.json") for folder in (before, after)]
    compare(old, new, name)
    if settlement_items(old) != settlement_items(new):
        raise SystemExit(f"{name}: settlement rows or request paths changed")
    returns = []
    for folder in (before, after):
        room = read_trace(folder / "normal.json")
        returns.append([r for r in room["room_records"] if r.get("point") == "world_return"])
    if len(returns[0]) != 1 or returns[0] != returns[1]:
        raise SystemExit(f"{name}: terminal delivery changed")
    print(f"{name}: {len(new['steps'])} steps, settlement and delivery match")
'@ | python -B - $evidenceRoot
```

## 下一轮接线位置

用户确认计数大招另做。未来 `BattleData/Observation/UltimateCounter.gd` 按本次有序事实更新 `BattleData/BattleState/Skills/UltimateCounterState.gd`。事实本来就由写入者交付。有就绪实例时，由 `Progress/Insertion/` 在允许窗口发布给外部前受理，当同一事实使多名角色同时就绪时，双方均按固定席位顺序自动受理。这些是下一轮的约束，本轮以现役内容验证架构。将来若有独立插入 Action，可再建 `Insertion/Action/`；当前派生追击沿用 Resolution 的调用链。
