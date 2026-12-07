# Op 配置词典

在 Skill 或 Power 的 **Abilities → Op List** 中添加具体动词。每个条目独立参与施放、事实响应、公式读取或领域提议。

## 从四个条目读起

| 条目 | 从 Inspector 读出的玩法 |
| --- | --- |
| [试验震波的 OpChangeEnergy](../../../../tests/fixtures/shared_ops/wave.tres) | `on_cast` 给 `action.actor` 请求 +4 精力。把 Amount 改成 6，这次施放就请求 +6。同技能的治疗和伤害仍用各自条目。 |
| [公式对照的 OpModifyAttack](../../../../tests/fixtures/shared_ops/panel.tres) | `read_attack` 为 `power.holder` 提供 Bonus 10，每个挂载层贡献一次。伤害或治疗读攻击时合算，只有加值可编辑。基础面板在准备阶段由角色与装备提供。 |
| [受到援护的 OpShareDamage](../../Powers/guard_cover.tres) | `damage_allocation` 募集提议。Target 固定 `power.source`，施加者分摊持有者的伤害。Percent 默认 50%，Layer Cost 1，节点为 `adopted`。被拒绝时保层，已采纳即使整数份额为零仍扣层。 |
| [回气符的 OpChangeEnergy](../../Powers/return_breath.tres) | `health_lost` 表示实际失血，Scope 为 `target`，持有者必须是这次的实际失血者。另选「本次施放者与持有者敌对」，每 Action 一次。Target 为 `power.holder`，Amount 为 4，Layer Cost 为 1，节点为 `triggered`。 |

**Scope 决定谁有资格响应这次事实，Target 决定效果落到谁身上。** 回气符初始 3 层、上限 3 层，写在 Power 上。复核条件、绑定效果并确认合法目标后，占机会、扣一层，再发出 +4。末层也能兑现，满精实收 0 仍占用此次机会。缺少合法单位目标时保留机会和层数。

受到援护开启 Per Source，关闭 Stack Layers，同源重施刷新，异源各留一份。分配域先收齐有效提议，分母取 100 和总比例的较大值。生命与精力伤害分别分配整数份额，余数按大小、站位、份额顺序分配，总数守恒。[采纳](../../../../30_BattleRoom/20_Combat/Resolution/Domains/DamageAllocation/Hook_DamageAllocation.gd) · [取整](../../../../30_BattleRoom/20_Combat/Resolution/Domains/DamageAllocation/Resolve_DamageAllocation.gd)

## 字段分组

| 分组 | 如何使用 |
| --- | --- |
| Response | Timing 选开放点。事实响应用 Scope、具名条件和 Once Per 筛选响应者。读点、唯一合法项或固定值只读。限次按条目登记。 |
| Target | `action.actor` 为行动者，`action.selected_target` 为行动选择的主目标，`power.holder` 为持有者，`power.source` 为施加者，`event.*` 取当前事实指定的单位。 |
| Effect | 本动词读取的金额、倍率、加值或资源引用。 |
| Cost | Layer Cost 是单次层耗，0 为免费。有层耗时展示节点。事实响应在获准后扣层，分摊在获采纳后扣层。挂载、期限、初始层数、上限与重施在 Power 上设置。 |
| Delivery | 在已开放的用法里配置段数及访问目标的方式。单体访问主目标，群体依次访问同阵营在场存活单位。溅射先结主目标再读取邻位。弹射在上一击结清后抽取下一目标，次数是额外访问次数。 |

## 12 个动词

| 动词 | 专属输入和已开放的用法 |
| --- | --- |
| `OpChangeEnergy` | 有符号 Amount。实际失血时还可取 `event.actual_damage`、选群体。实际精力改变时可取 `event.actual_energy`。普通施放回精固定单次。 |
| `OpChangeCharge` | 有符号充能增减量。 |
| `OpModifyAttack`、`OpModifyDefense` | 各自的 Bonus，固定读点与持有者。 |
| `OpModifyHealingReceived` | 受疗 Percent，100 为原倍率。 |
| `OpModifyDamageTaken` | 承伤 Percent 和 Factor Group。旧倍率保留 `legacy_unspecified` 的语义。需要合算时可显式选 `received_damage`。先后影响取整又缺少裁决的组合报歧义。 |
| `OpShareDamage` | 分摊 Percent 为 1–100%，Power 挂在单位上。 |
| `OpDealDamage` | Power Percent 为主目标攻击倍率，Pose Damage 为精力伤害。当前 Op 确认接触命中。`on_cast` 可配段数及单体、群体、溅射、弹射。选溅射再填副目标倍率和精伤，选弹射再填次数。 |
| `OpRestoreHealth` | 治疗使用攻击倍率。`on_cast` 和 `energy_changed` 可以使用多段和群体治疗。 |
| `OpApplyPower` | 引用 Power。施放时可选主体前或后，也可群体施加。被引用的 Power 定义单位挂载或本 Action 挂载。 |
| `OpRequestAction` | 指定非大招 Skill，请求一次派生行动。 |
| `OpRequestTurn` | 为目标单位请求额外 Turn，无专属数值。 |

[双重震波](../../Skills/paired_wave.tres) 选择群体、段数 2，每段分别访问一轮目标。[溅射技能](../../../../tests/fixtures/formation/splash.tres) 可同时读到主目标和邻位的伤害参数。

## 具名条件

| 条件 | 已开放的位置及判断 |
| --- | --- |
| 本次施放者与持有者敌对 | 失血回精，`event.caster_side != power.holder_side`，区分施放者与直接伤害来源。 |
| 本笔伤害来源是施加者 | 承伤公式，`power.source == event.source`。[行动内易伤](../../../../tests/fixtures/combat_rewrite/action_power_two_hits.tres) |
| 本次是常规 Turn | Turn 结束请求额外 Turn，`event.turn_kind == "regular"`。 |
| 本次请求目标为指定单位 | 确认命中时施加 Power，比较 `event.requested_target` 与指定单位 ID。 |
| 持有者生命百分比低于阈值 | 失血时改变充能，比较当前 `power.holder_hp_percent` 与阈值。前一个响应如果已经治疗，按治疗后的生命判断。 |
| 本次使用指定技能 | Action 结束请求派生行动，比较 `event.skill` 与技能 ID。 |
| 当前阵营是持有者所属阵营 | 阵营轮结束回精，比较 `event.side` 与 `power.holder_side`。 |
| 行动者为指定单位 | Turn 开始施加 Power，比较 `event.actor` 与单位 ID。 |

条件选 None 表示移除该句。选择含参数的短句后，再填写单位 ID、技能 ID 或生命百分比。多条条件须同时成立。已有条件、目标、限次、层耗、访问方式与数值来源都会限制可切换的 Timing。先明确修改冲突项，再选新时点。手写资源也走 Catalog 装载检查。

例如有期限的 Power，要从普通事实改到 `power_expired`，先将 Scope 明确选成 `field`，移除在到期时不可用的条件或限次，并选择两处都提供的 Target。切换后固定响应刚刚到期的实例（`expired_instance`），切回时恢复 `field`。

## 开发者怎样开放下一项

1. 修改已开放的数值或引用，直接编辑 Skill 或 Power 的 Op 子资源。新条件先声明短句、操作数和参数，将它开放给确实提供所需事实的绑定，补能区分真假的用例。
2. 已有动词要接一个新时点或访问方式，由所属流程提供输入和先后规则，验证真实结算后，在共享配置规则中向 Inspector 与 Catalog 开放该用法。
3. 新运算在本目录增加 `OpXxx.gd`，继承 `BattleOperationSpec`，在所属效果、公式或提议域实现一次，登记到真实开放点。验证原生表单、手写装载和实际结算。Skill 与 Power 可在各自合法时点复用同一实现。

同一事实下，多个 Power 按实例挂载先后复核。拖动 Op List 只移动条目，Skill 槽位、公式合算、分摊取整各自掌握先后。缺少裁决且先后影响结果的组合在装载时报告冲突。[开放点](../../../../30_BattleRoom/20_Combat/Resolution/Context/Facts/Ctx_OpOpenings.gd) · [具名条件定义](../OpConditions.gd) · [Op 结算规则](../../../../30_BattleRoom/20_Combat/Resolution/Op结算规则.md)
