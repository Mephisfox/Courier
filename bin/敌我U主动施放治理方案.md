# Courier｜敌我 U 主动施放治理方案

米菈满充能入场时支付充能，给自己挂上「插入回合标记」。她可以当场用 U 消耗标记，也可以用 S2 治疗队友，支付 S2 的精力，在标记有效期间的常规 Turn 用 U。两条路线都只占用各自 Turn 允许的出手次数。瓦尔克依靠计数器取得额外 Turn，由配装指定这次尝试「震地横扫」。技能本身只负责本次施放。

## 本轮决定

- **已确认的内容约束。** 角色可以只装备 S1/S2/D。凡进入本场 Catalog 的 U，都必须显式引用一个可由单位持有的 `power_cost`，包含单独从 `counter_skill` 引入的 U。错误在战前报出技能 ID 和原因。校验对象是技能定义。单位当前能否取得、是否已持有该 Power，按战斗局面判断。
- **本轮采用的默认值。** 七名我方按 Git 历史版本 `a2540f0` 的槽位关系恢复 U，现有三份我方 U 均配置「插入回合标记」。玩家未装备 U 时隐藏按钮，已装备但暂时付不起或无目标时显示置灰并保留费用提示。沿用现有 U 的零精力、非即时和禁止派生规则。键盘选人及分层追击另案处理。
- 普通敌人的主动 U 由装备和常规技能优先级共同决定。瓦尔克正式配装继续使用 S2、S1 的常规优先级和独立的计数器固定技。用测试敌人演示普通敌方主动选 U。

## 路线图与职责

| 位置 | 它决定什么 |
| --- | --- |
| Progress | 充能或计数器决定独立 Turn 的入场。支付入场资格、挂可选 Power、结清 Prepare，再按该 Turn 的行动规则继续。插入等待期间收到其他申请按现有顺序处理。 |
| Decision | 玩家从当前已装备的主动槽中选择。普通敌人依轮预算和技能优先级提案。计数器 Turn 由 Progress 读取固定技能，使用共同的合法目标和费用查询，再按现有 RNG 规则选目标。 |
| ActionValidation | 针对请求来源检查行动者、窗口或 Turn、装备或固定技身份、所选目标及整笔费用。成功时绑定施放者本人的费用实例 ID。派生兑现单独检查技能能否派生。 |
| Resolution | 复核并支付绑定费用，结清支付产生的响应，开放行动开始，再执行技能效果。计数重置、满槽消费归所属 Turn。 |

一次交付，按下表顺序实施与验收。沿用当前文件夹和生产脚本。更新 Combat README 的玩家选项、普通敌方提案和 Boss 固定技分支。Resolution 四层图已有“已获准施放”的入口，核对其中的费用说明即可。[Combat 路线图](30_BattleRoom/20_Combat/README.md) · [Resolution 路线图](30_BattleRoom/20_Combat/Resolution/README.md)

## 改动顺序

1. **先定内容校验并迁移已有资源。** 在 Catalog 已调用的技能静态校验处规定 U 必须有单位 Power 费。继续允许普通技能省略费用或配置费用。米菈装 `medic_ultimate`，罗恩装 `group_restore`，阿尔班、凯德、莉薇娅、伊莱、塞琳装 `power_ultimate`。仅补当前配装的 U 引用和三份技能的费用，保留当前版本的其他配装。同步迁移 `health_ultimate.tres`、测试中动态生成的 U 及其测试所需的费用来源。计数器引用普通技能也是合法配置。已有无 U 角色和无插入能力但装备 U 的夹具都应通过战前校验。[技能定义](10_Content/Battle/Definitions/BattleSkill.gd) · [Catalog 校验](30_BattleRoom/10_Preparation/Catalog/BattleCatalogValidation.gd)
2. **同时打通候选和正式准入。** 玩家常规和充能插入都枚举已装备的 S1/S2/D/U。常规 Turn 继续检查已用即时技能，插入只主动出一招。玩家插入者在场存活且战斗仍可继续时，向玩家交还选招窗口。窗口按当前局面刷新各招的可选目标和费用。普通敌方允许把已装备 U 写进优先级，Catalog、候选筛选和正式提交使用相容的规则。普通指令继续核装备和行动权；计数器指令核本次 Turn 的身份、来源和固定技能；派生指令继续在配置和兑现两处拒绝 U。所有入口复用已有费用与目标判定。[玩家候选](30_BattleRoom/20_Combat/Decision/PlayerActionOptions.gd) · [敌方候选](30_BattleRoom/20_Combat/Decision/EnemyActionOptions.gd) · [正式准入](30_BattleRoom/20_Combat/ActionValidation/SkillActionValidator.gd) · [插入回合](30_BattleRoom/20_Combat/Progress/Insertion/Turn/Progress_InsertedTurn.gd) · [窗口推进](30_BattleRoom/20_Combat/Progress/ProgressManager_Progression.gd)
3. **接入鼠标 UI 并同步路线图。** 在现有技能栏加 U 按钮，复用当前目标选择、确认和取消路径。按钮显隐依装备，可用性和提示取自 Session 发布的当前角色选项。切换角色、演出结束、补位或标记到期后按新窗口重绘。保留当前 D 按钮的防御和结束回合行为。[战斗场景](30_BattleRoom/View/BattleView.tscn) · [技能栏](30_BattleRoom/View/BattleView.gd) · [目标选择](30_BattleRoom/View/Targeting/PlayerTargetSelection.gd)

## 验收

| 真实入口 | 可观察结果 |
| --- | --- |
| 战前准备 | 无 U 的角色可进场；装备或仅由固定技引用的 U 缺费时明确报错；引用 Action Power 也报错。技能的费用 Power 能随依赖装入。旧 U 资源有明确价格。 |
| 米菈常规与插入 | 满槽本身只赋予入场资格。无本人标记时，普通选招 U 置灰，直接提交 U 也失败。进入插入 Turn 后可直接点 U，标记只支付一次、无第二个 Turn。另一局改选 S2，只支付 S2 费用并照常回充，再于标记有效的常规 Turn 用 U。到期或只有他人施加的同名标记时拒绝；未装备时隐藏 U，切回已装备角色时正确显示。 |
| 插入窗口交还 | Prepare 后玩家可以选 U。补位响应消耗米菈的费用标记时，交还同一插入 Turn，U 置灰，玩家可选 D 完成本次主动出手。无效目标或陈旧窗口提交不能扣费。 |
| 普通敌方与瓦尔克 | 测试敌人的策略设为 U 优先。有本人费用时按当前合法目标施放，缺费时尝试下一个合法技能；预览保留 RNG，成功提交才采用选定动作的 RNG。瓦尔克仍在第三个本人常规 Finish 后入场重置计数，Prepare 后成功就支付标记并施放，缺费或无目标则空 Finish。固定技能允许引用普通技能；伪造另一个固定技被拒绝。 |
| 派生、战报和演出 | 配置或直接构造派生 U 均被拒，普通派生技能的已有费用照常。战报把支付关联到正确 Action 和实例，逐步播放与跳过演出得到相同终态。 |

优先扩展现有 `charge_insertion`、`resolution_handoff`、`domain_order`、`mouse_insertion`、`op_authoring` 等相关套件，再运行 Godot Flat GUT `--all`。记录实际通过、失败和跳过数，注明自动化鼠标测试和人工检查各覆盖了什么。上轮 86/86 仅作基线。

## Goal Mode 提示词

```text
/goal 在 D:\Courier 实现《敌我U主动施放治理方案.md》。一次打通玩家常规与充能插入的主动 U、普通敌方按配置优先级选择 U，并回归瓦尔克的固定技。所有进入本场 Catalog 的 U 都必须显式配置单位 Power 费用，角色可以不装备 U。按方案恢复七名角色的历史 U 配装，三份我方 U 使用现有「插入回合标记」。同步迁移旧资源与夹具，保留其他当前配装。让选招窗口、普通指令和固定技各自遵守其行动资格，共用目标、费用实例绑定与支付。玩家插入选招首次开放和补位后交还时，按当前局面发布各槽的可用状态，等待玩家选招。接入鼠标 U 按钮，未装备隐藏，装备但缺费或无目标置灰。沿用 U 的零精力、非即时、禁止派生规则。按方案验证米菈当场用 U 与留标记到常规 Turn、普通敌方优先级与预算、瓦尔克成功和空 Finish、陈旧请求、战报和回放。沿用现有文件结构，同步 Combat README 的局部路线图，复核 Resolution 说明。运行针对套件和 Godot Flat GUT 全量，报告实际结果、修复的一致性问题及未验证项。
```
