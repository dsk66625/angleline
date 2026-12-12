# 美术交回 dust2（2026-12-12）

分支 `art/maps`，基线 `31e326c`。新增 CS2 最新版 1:1 比例复刻地图 **Dust2**：
`dust2_world.gd`（`class_name Dust2World extends TrialWorld`）、
无头验证 `dust2_check.gd`、评审工具 `dust2_preview.gd`。
**靶场 `world.gd` 与 D/01 `duel_world.gd` 零改动**，全部原回归逐字通过。

## 1. 布局与 CS2 最新版要素

全部采用 100% 原创 Godot 程序化几何与程序化沙漠材质（零 Valve 素材），按 CS2 `de_dust2` 实测比例
（1 HU = 0.0254 m，总跨度 102.8 × 110.8 m）对照官方雷达校准构建：

- **T 出生点与 T 台**：含 **CS2 现代防直架中门墙**（阻断 T 家站姿直架中门，必须走自杀道/右侧才能对枪）、T 台阶梯下至 B 洞外、T 家东坡通 A 大外。
- **中路与猫道**：自杀道、中门斜双扇木门（保留经典中央狙击缝）、中路斜坡、**X 箱**（可单人蹲跳上箱再上猫道）、猫道矮护墙与 A 小阶梯。
- **CT 出生点与 A 小高架桥**：CT 出生点穿行 A 小高架下（净空 4.06 m），**2024 年 7 月 CS2 更新的 CT 单人跳 A 小双阶箱**位于电梯口（单人连跳直接上 A 小，已通过真实 `TrialFighter` 物理验收），电梯斜坡平滑接至 A 大交叉口。
- **A 大与 A 包点**：A 门小黑屋（双侧斜木门 + 室内双层箱）、蓝箱、A 坑深斜坡（-112 u）与 A 坑高台阶梯（+64 u）、A 大汽车、A 斜坡、A 包点（默认箱/双层箱/红框标线）、鹅位 `GOOSE` / `A` 标牌与圆桶。
- **B 洞与 B 包点**：B 洞外阶梯、上层拱顶 B 洞、L 形阶梯下至下层 B 洞直通中路；B 包点含 B 高台（+32 u）、后高台（+64 u）、大箱/默认双箱/B 车、B 门斜双木门、**B 狗洞（仅允许蹲跳穿过，外侧配木质跳台斜坡）**。

## 2. 渲染与接口

- 19 组程序化世界空间三平面材质（沙漠砂地、风化砂岩块、灰泥、木门、军绿/木质箱、蓝铁集装箱、圆桶等），MultiMesh 批处理仅 471 盒 + 圆柱批处理，207 个静态碰撞体（楼梯均采用视觉台阶 + 平滑防卡脚斜坡碰撞体）。
- 兼容 `main` 的 `shared_sky` 复用机制（避免切图时 GL Sky RID 泄漏），并开启 Filmic 色调映射与 140 m 平行光阴影。
- 导出 `MAP_ID="DUST2"`、`MAP_NAME="Dust2"`、`SPAWNS`（Slot 0 = T 出生点，Slot 1 = CT 出生点）、`SPAWN_YAW`、`TELEPORTS`（8 个经典报点自由跑图传送点）、`BOUNDS`。

## 3. 验证留痕

- 无头回归：`DUST2_CHECK errors=0`、`DUEL_CHECK errors=0`、`SELF_TEST PASS`、`WEAPON_CHECK errors=0`、`KZ_CHECK errors=0`。
- 私有桌面 GL 实截 3 轮（`.toolchain/dust2-qa/pass1..pass3/`），逐张目视 14 张 1920×1080 视图及 `radar-compare.png`（1:1 雷达叠图校准）：修复了第一轮 `basis.scaled` 导致的斜坡错切、阳光过曝、八角桶与鹅位墙缝，及第三轮中路/CT 共面 Z-fighting、B 洞顶透光与 CT 高架背墙。
