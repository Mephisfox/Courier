# Resolution

Resolution整体为 Flow 决定何时执行响应，事实和 Power 配置决定这一笔执行哪些效果。

Progression 开放行动机会，玩家或 AI 根据当前局面选招。敌我可以用不同方式选招，双方共用出手资格的复核、Skill 执行和 Power 生效规则。Resolution 将选定的 Skill、双方面板和场上 Power 解析成一串顺序确定的读写。结算后的局面决定下一次有哪些合法选择。

## 命名

| 位置 | 命名与职责 |
| --- | --- |
| `Resolution.gd` | 技能施放与战斗边界的对外入口。 |
| `Flows/` | `FlowManager_` 拥有流程顺序。`Flow_` 实现依赖战局的流程判断，如本段该访问哪些目标。 |
| `Domains/` | `ResolveManager_` 拥有域内顺序。`Resolve_` 负责本域裁决与写入。`Hook_` 标识规则开放点。 |
| `Context/` | `Ctx_` 按用途归入 `Binding/`、`Reads/`、`Facts/`、`RuntimeState/`，分别处理操作数绑定与请求提交、共享读取、结算事实和运行状态。 |
| `Validation/` | `Validate_` 在装载时检查 Skill 或 Power 的 Operation 配置及其适用时点。 |

## 通信

**域内自由通信**，临时值留在本域。

**跨域由父 Flow 编排。具体归哪个 Flow，取决于玩法要求在哪个范围内保证这条顺序。** 例如「本次精力实际变化后转充能」归精力 Flow，「同一笔伤害的所有份额先扣精、再算失血」归伤害 Flow。`10_CastSkill` 编排一次施放，`20_EffectSeries` 展开每条效果的段和目标，`30_DealDamage`、`31_EnergyChange`、`32_RestoreHealth` 归在具体效果结算一组。目录编号用于导航，实际执行顺序看相应 Manager 的调用。

**跨域通信载体**放在拥有这次交接的 `Flows/<流程>/` 下，文件名与类型名一致。两个大写字母标识所属流程，下划线后写交付物。生产方和消费方在函数签名中声明类型，字段说明交付哪个对象、哪个时点的值。例如精力 Flow 返回 `EC_ActualChange`；伤害 Flow 收齐本笔全部扣精回执，才逐份构造 `DD_PaidShare`。生命域从中读取该承受者在全部扣精后的精力。[伤害编排](./Flows/30_DealDamage/FlowManager_DealDamage.gd) · [生命域入口](./Domains/HealthLoss/ResolveManager_HealthLoss.gd)

| 通信意图 | 调用与继续时机 |
| --- | --- |
| 执行效果 | Skill 或 Power 的 Operation 绑定后进入同一效果入口。外层逐段、段内逐目标，每笔及其同步响应返回后才取下一笔。 |
| 读取贡献 | 领域在计算点调用自己的 Hook，取得适用贡献及其来源，随即继续本域裁决。 |
| 响应事实 | 生产方记录已成立的事实，Flow 在开放点将 `PR_PublishedFact` 交给 Power 响应入口。获准的子效果全部返回后，原 Flow 从调用处继续。 |
| 提出请求 | 提交方将请求入队后即可继续。派生施放由 FollowUps 在约定边界出队复核，追加 Turn 由 Progression 接纳并安排。 |
