# Prepare · 战前准备路线图

每次从地图进入一场战斗，Prepare 读取一次局外快照，产出一个 `BattleEntry`。其中 `catalog` 提供本场可用的定义，`initial` 提供第一笔战斗输入前的局面。地图把两者交给房间，房间据此创建 Session。[地图入口](../../20_World/40_Map/Map.gd) · [准备入口](PrepareRoom.gd) · [房间交接](../BattleRoom.gd)

```mermaid
sequenceDiagram
    participant M as 地图
    participant P as Prepare
    participant R as 房间

    M->>P: 选定遭遇 + Profile 快照（编队、穿戴、开场修正）
    P->>P: 组装 catalog：合算单位面板，收集技能、起始 Power 及其引用
    P->>P: 校验本场定义、站位与开场修正
    P->>P: 建立 initial：首发、待机、敌方及开场数值
    P-->>M: 返回 BattleEntry（catalog + initial）
    M->>R: 交付 BattleEntry，进入 Combat
```

四名首发和一名待机角色都在此创建。Prepare 收集起始 Power 定义；Combat 开场时，Resolution 才按清单挂载实例。待机角色补位沿用本场已有单位，再结算入场事实。[本场 Catalog](Catalog/BattleCatalog.gd) · [入场校验](BattleEntryValidation.gd) · [初始局面](BuildInitialState.gd) · [起始挂载](../20_Combat/Resolution/Flows/Settlement/PowerLifecycle/Flow_PowerLifecycle.gd)

加载或校验失败时，地图显示原因并保留当前页面。成功时，房间用 `initial` 和 `catalog` 创建 Session，随后提交开战输入。[战斗路线图](../20_Combat/README.md) · [解析器路线图](../20_Combat/Resolution/README.md)

组装本场单位时，Prepare 读取快照中的穿戴，和编队详情共用 `BattleLoadout.panel()` 合算生命上限、攻击和防御。先登记角色自带的起始 Power，再依头、手、脚、胸、饰品顺序登记装备授予项及其引用。组合随本场 Catalog 一起校验；同一来源重新授予同一个 Power，开场按该 Power 的重施规则处理。整场战斗使用本次入场数值和清单。[面板计算](../../10_Content/Characters/BattleLoadout.gd) · [组装单位](Catalog/BattleCatalog.gd)
