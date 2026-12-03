# Operation 讨论记录

Skill 组合 Operation。Power 提供公式贡献，并在指定时点执行 Operation。解析器定义目标、读写、执行顺序和触发次数。

本文保留逐项讨论的草案和演变。现行配置、开放点与实例耗用以[交接词典](<./bin/Battle 要素交接词典.md>)及[实际目录](<./bin/BattleRoom 重写目录结构.md>)为准。

## Skill 静态配置【主体已实现】

- 基础配置：ID、名称已实现。`texture` 字段未实现。
- `skill_type` 决定装配槽和施放入口。
- `target_rule` 决定选招时的主目标资格。各条 Operation 用自己的 `target` 绑定执行对象。
- 整招在实际施放时校验并支付一次。费用字段随类别显示。
- `immediate`：决定常规施放结清后是否继续当前个人 Turn。
- `effects`：Operation 列表。解析器按阶段执行，具体 Operation 可以配置自己支持的时点。

### 四种现役技能类别与四个装配槽

| Skill 类别 | 类别参数 | 施放与 Turn |
| --- | --- | --- |
| 技能 1、技能 2 | `energy_cost`，可为 0 | 在自己的常规 Turn 使用。技能 2 加价由持有者当时的 Power 决定。 |
| 大招 `ultimate` | 玩家触发用 `charge_cost`；自动触发用 `counter_type`、`counter_count` | 敌我共用插入 Turn。玩家预约时保留充能，实际施放时支付。计数大招免费，主技能与派生结清后复位。 |
| 防御 | 无 | 在自己的常规 Turn 使用。回精或挂 Power 由效果配置。 |

角色的 `skills` 引用正式装配，类别由 Skill 自己声明。玩家大招从 Progression 的插入窗口进入共用施放 Flow。敌方按常规技能序列和预算选招。

### 独立计数器

瓦尔克每完成三个自身常规 Turn 就绪。技能也可选按自身每份实际失血计数。计数器读取已写入的事实，Progress 在下一个合法窗口受理，目标与施放进入现有技能链。血条按装配显示剩余次数。[统一大招与独立计数器短方案](./统一大招与独立计数器短方案.md)

### 开场技【已删除】

- 删除 `demo_opening` 和 `opening_actions` 专用入口。开场技在玩法上属于跨敌我 Round 的额外出手，大招是唯一可以插入敌我 Round 的技能。开场伤害作为演出基本无意义。

---

## Power 静态配置【主体已实现】

- **基础配置**：ID、名称与 `presentation` 已实现。`texture` 字段未实现。
- **挂载与重施**配置是否按来源分开、重施覆盖还是叠层，以及层数上限。
- **期限**配置初始期限与扣减时点，归零移除。可整场有效。
- **计数**配置可选的初始值与上限，由 Operation 增减。
- **结算贡献**声明结算读取的项目、值和条件，如伤害倍率或援护比例。
- **事件响应**配置事件、持有者与事件的关系、条件和限次，按序执行 Operation。

贡献消耗已实现。Hook 募集只读，采纳该贡献的规则负责耗用具体实例。援护分摊采纳后扣层，伤害次数在本笔结算中扣除，行动次数在整招结束时扣除。

---

## Operation 列表

现役绑定支持 `deal_damage`、`change_energy`、`restore_health`、`apply_power`、`refill_energy`、`ensure_charge`、`change_count`、`request_action`、`request_turn`、`request_damage`。具体入口允许的操作由 Skill 时点或 Power 响应声明决定。作者写的词、每笔如何执行以及装入时的检查可分别查阅。[逐词执行](./30_BattleRoom/20_Combat/Resolution/Flows/20_EffectSeries/FlowManager_EffectSeries.gd) · [操作校验](./30_BattleRoom/20_Combat/Resolution/Validation/Validate_Operation.gd)

### deal_damage【已实现】

- 主目标外分发：无、扩散、群体、弹射。
- 每击生命伤害: 每击生命伤害倍率，全部为百分比如76%。
- 每击精力伤害：全部为固值。
- 基础段数：例如 `flurry` 为 76% × 2。
【重要！】：
在 ECA 架构下，**Content 可配置的 Operation 与不可配置或按默认配置执行的规则，都是同一个战斗解析器的组成部分。** 目录按职责划分，两部分沿同一条因果链执行。

- `Ctx_BindDamageRequest` 为 Skill 或 Power 的 `deal_damage` 绑定当前这一笔的伤害参数。[伤害请求绑定](./30_BattleRoom/20_Combat/Resolution/Context/Binding/Ctx_BindDamageRequest.gd)
- 一笔伤害由 FlowManager 先收齐每份实际精力回执，随后生命域按扣后值裁决；实例耗用、事实交付和响应返回在入口中可见。[伤害调用顺序](./30_BattleRoom/20_Combat/Resolution/Flows/30_DealDamage/FlowManager_DealDamage.gd)
- ECA 在约定的结算时点接入 Power。比如扣血后交付实扣结果，供受伤响应读取。

### change_energy【已实现】

- 目标配置：指定精力变化的对象。
- 主目标外分发：无、扩散、群体、弹射。支持多段，分发使用同一精力变化量。
- 精力变化量：正值回复，负值扣除。
- 执行顺序：进入 Skill 的主体效果阶段，阶段内按配置顺序执行。

### apply_power【已实现】

- 目标配置：指定 Power 的持有者。
- 施加来源：由调用上下文提供。`guard` 中，施放者是来源，选中的友方是持有者。

- Power 配置：引用要挂载的 Power 定义。按该定义处理首次挂载、刷新或叠层。
- Skill 的 `application` 支持三种时点：主体效果前、主体效果前且只在本次行动有效（ActionPower）、主体效果后。默认主体效果后。
- 主目标外分发支持无、群体，段数固定为 1。

### restore_health【已实现】

- 目标配置：指定恢复生命的存活单位。
- 主目标外分发：无、扩散、群体、弹射。扩散可为邻位配置独立倍率。
- 每笔恢复量按来源攻击力与配置倍率计算。
- 支持多段。两段群疗先结清第一段的全部目标，再进入第二段。

### scale_damage【承伤倍率已实现为贡献，独立动词待讨论】

- 现行 Power 通过 `values.damage_taken_percent` 提供百分比承伤倍率，由伤害管线募集。
- `scale_damage` 作为独立 `op` 的命名与职责待讨论。

### share_damage【援护分摊已实现为贡献，独立动词待讨论】

- 原讨论将分摊视为主目标内分发，增加承受者，同时减少原目标的份额。
- 现行 Power 通过 `values.guard_share_percent` 提供分摊比例，由伤害管线把本笔生命与精力伤害分给实际承受者。
- `share_damage` 作为独立 `op` 的命名与职责待讨论。

## 目标

**已实现。** 支持分发的 Operation 各自配置主目标外分发。「无」表示该条 Operation 只向指定目标发起效果。先打主目标再给自己回血时，由两条 Operation 各填目标。

**待讨论。** 随机选一次并让后续伤害、上毒共用该目标时，再讨论独立的索敌 Operation。
