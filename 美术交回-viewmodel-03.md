# 美术交回 viewmodel-03：爪刀握持重做（按视觉检测门禁）

分支 `art/maps` @ `a0a3954`。上一轮（v0.9.5）"稳态剪影与参考一致"的结论已被撤回：旧 `build_knife` 绕过握持求解器自摆 holder 坐标系，拳与柄不同框、指环悬空。本轮按工作流「视觉检测」门禁重做并逐张目视收敛。

## 改了什么

- `art/viewmodel/weapons.gd::build_knife` 重写：
  - 手改用 `VmHands.wrap_pose` + `VmHands.place`（与步枪/手枪同一路径），握轴 `up=(0.32,0.90,-0.28)`、掌侧朝镜头、绕向 `(-0.75,0.15,-0.65)`、握半径 0.0115。
  - 新增静态"拳壳"手套块（canonical `(0,-0.016,-0.058)`，尺寸 0.078×0.050×0.062）：程序化手指总长只够绕柄约 190°，指尖到不了掌面；拳壳把柄与指根包进单一手套块，掌侧只露指脊，消除透空梯状感。
  - 指环改为套食指近节（MCP 沿近节方向 0.008、再压入壳内 0.012），半径 0.0115；柄长 0.084，拳底只露约 1cm 柄尾接刃根；柄尾颈接指环。
  - 刃剖面加宽（刃根宽约 3.8cm，约拳宽 40%），仍在武器 XY 屏幕平面，宽面始终朝镜头；刃根接柄尾。
  - `Knife` 节点改挂武器根（原 `HandFire/Knife`），pivot=指环中心，meta `spin_axis`=食指近节方向；检视/部署绕指环轴翻转入握。
- `art/viewmodel/hands.gd`：`build/_prox/_dist/_bake_finger` 加 `bulk`（刀用 1.15 加厚手指并补关节球，消除指缝）、`build` 加 `sleeve_len`（刀用 0.26，衣袖伸向屏幕右下）；`bulk>1` 时指尖球加大收圆管口。默认值不变，枪不受影响。
- `art/viewmodel/viewmodel.gd`：刀节点路径改 `Knife`；新增 `_spin_knife(angle)` 绕 meta 轴旋转，替换原 `rotation.x` 四处。
- `viewmodel_views.gd`：刀节点路径同步；`knife-deploy` 截图点 8→14 tick（原来只拍到抬升起点，现拍翻转中段）。

## 目视结论（逐张打开 PNG，对照 `ref-cs2/knife-ref2.jpg` 与上一版）

最终证据帧：`.toolchain/art-qa/vm-views-16g.log` 对应 `Godot/app_userdata/角线试玩/vm-*.png`；solo 辅助 `vm-solo-16c.log`。

- `vm-knife-settle.png` / `vm-knife-idle2.png`：闭合手套拳、掌侧指脊、指环藏入拳内、宽钩刃自拳底勾向左下、柄尾露拳底、衣袖伸向右下——与参考结构一致。**像**。
- `vm-knife-deploy.png`（14 tick）：抬升中段绕指环翻转入握，成立。
- `vm-knife-inspect.png`：绕指环轴双翻，刃宽面可读，柄扫过拳侧无致命穿模。
- `vm-knife-slash.png`：挥刀摆位连贯，拳/刃/袖关系不变。
- `vm-knife-solo0..3.png`（16c）：四机位握持包裹一致，无悬空件（辅助检查）。
- `vm-rifle-idle.png` / `vm-pistol-idle.png`：与上一版一致，无回归。

## 回归（headless，美术工作树）

SELF_TEST PASS（数值与基线逐字一致）/ WEAPON_CHECK errors=0 / KZ_CHECK errors=0 / VM_LAND max_per_tick_dy=0.0016（阈值 0.004）。日志 `art-qa/self-test-knife2.log`、`weapon-knife2.log`、`kz-knife2.log`、`vm-land-knife2.log`。

## 有意调整的锚点

- 刀节点路径 `HandFire/Knife` → `Knife`（viewmodel.gd 与 viewmodel_views.gd 已同步；逻辑侧无引用）。
- `Knife` meta `spin_axis` 为检视/部署旋转轴。
- 刀测站位与碰撞未动（weapon_check 原站位通过）。

## 已知上限（如实）

- 指脊仍为分段管状低模手套，近看有管口帽面；拇指为简化短块。
- 刃为原创钢色平磨钩刃，非参考皮肤金色（品牌原创要求）。
- 检视翻转个别相位柄贴近拳壳边缘；未做逐相位穿模扫描。
- 未跑 GPU 基准（本轮纯几何/表现，draw call 109 与上轮 107 同量级）；发版轮再按同会话暖缓存对照。

## 交回状态

待用户复核关键帧；用户确认"像"后合入 `main` 并按修订号发版（建议 v0.9.9）。