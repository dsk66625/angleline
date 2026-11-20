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

## 用户复核修正（2026-11-20 第二轮）

- **用户反馈**：不像、刀反了；此前对照的 `knife-ref2.jpg` 是检视动作握持，普通握持为平放，参考基准用错。
- **新参考**：`ref-cs2/knife-idle-1.jpg`（CS2 游戏内普通持握截图，来源 http://i1.hdslb.com/bfs/archive/ca1d1409daa88e5e04a076131722ad3a82ca36d7.jpg ；同批 `knife-idle-2.jpg`、`knife-idle-3.jpg` 来自 http://i0.hdslb.com/bfs/archive/8f086e05737da093ab0acc22bb84a3a65659df9b.jpg 与 http://i2.hdslb.com/bfs/archive/f3e8e1f9532d41982b389e14a79d6f07bd8a74a3.jpg ）。仅作 QA 对照，不进游戏资源。
- **修正**（`art/maps` @ `94aa04a`）：刃剖面按 idle 参考逐点重描——旧剖面弯向反（先平后陡、尖向下扎、凹口朝左上）；新剖面刃根陡下、向左放平、尖回勾向拳、凹口朝右上；刃面加宽至参考比例、整体 1.3 放大；`BASE_POS` 刀 y -0.11→-0.02 抬高取景，刃尖留在画面内左下。
- **目视**（`vm-views-17c.log`）：稳态 `vm-knife-settle.png`/`vm-knife-idle2.png` 与 idle 参考结构比例一致；检视绕环双翻、挥刀扫、部署翻转入握均连贯，刃尖不出画。
- **回归**：SELF_TEST PASS / WEAPON_CHECK 0 / KZ_CHECK 0 / VM_LAND 1.6mm（`self-test-knife3.log` 等）。

## 用户复核修正（2026-11-20 第三轮：正常持刀姿态）

- **用户反馈**：`knife-idle-1.jpg` 仍是检视姿势；正常持刀=刀平放在右手外侧、爪尖向前。
- **定版参考**：`ref-cs2/knife-idle-8.jpg`（Hotspawn《CS2 Knife Animations》爪子刀视频封面 https://i.ytimg.com/vi/n_OfThMopxA/maxresdefault.jpg ，视频 https://www.youtube.com/watch?v=n_OfThMopxA ，文章 https://www.hotspawn.com/counter-strike/news/all-cs2-knife-animations ）。柄横在掌心朝前左、指环在腕侧、刃自柄前顶向前上弧起、爪尖朝前、凹口朝后朝柄。`knife-idle-7.png` 另作刃形侧视参考（来源 http://i1.hdslb.com/bfs/archive/9ef8b45a21f5d128fc1d30beb2b4ef856f7d9c16.png ）。
- **重做**（`art/maps` @ `bf7e344`）：握轴改前后向（`fwd=(-0.75,0.10,-0.65)`），指根相位 0.15 使腕部水平向后、衣袖伸向右下；刃剖面在"柄轴×竖直"平面内弯弧（不再对镜头宽面），刃根陡起、向爪尖放平、凹口朝后朝柄，尺寸按参考刃:拳比例（0.60）；`BASE_POS` 刀 (0.03,-0.03,-0.26)、`BASE_ROT` 刀偏航 0.15。
- **过程教训**：`wrap_dir` 与握轴共线会导致求解退化（18a 手腕朝天）；弯弧方向须落在能被镜头读到的平面，全进景深就成针（18d/18e 返工）。
- **目视**（`vm-views-18g.log`）：稳态 `vm-knife-settle.png`/`vm-knife-idle2.png` 与 `knife-idle-8.jpg` 结构一致——横柄、腕侧环、爪向前上弯、凹口朝柄、袖向右下；检视绕环翻、挥刀扫、部署翻转入握均连贯。
- **回归**：SELF_TEST PASS / WEAPON_CHECK 0 / KZ_CHECK 0 / VM_LAND 1.6mm（`self-test-knife4.log` 等）。

## 用户确认参考后的定版（2026-11-20 第四轮）

- **过程**：用户先否掉全部候选（含 `knife-idle-8.jpg`），要求查清姿势。改为在 Hotspawn 爪子刀动画视频内定点截帧（浏览器视频控制），候选 G/H 交用户选择；**用户确认 H（`idle-video-2.png`，视频 6.0s）为正确持刀**。
- **定版参考**：`ref-cs2/idle-video-2.png`（https://www.youtube.com/watch?v=n_OfThMopxA 6.0s）：柄横在拳心朝右、指环在拳左（食指根/腕侧）、刃在右手外侧、凹口朝左下、爪尖朝右前下。
- **实现**（`art/maps` @ `a64618e`）：握轴 `fwd=(0.82,-0.30,-0.55)` 朝右前下，指根相位 0.15；刃在"柄轴×竖直"平面内自柄前顶向右下弯、凹口朝左下、爪尖朝右前下，刃:拳比例 0.75；指环挪向腕侧并改深色钢；取景 `BASE_POS` 刀 (0.11,-0.08,-0.20)、`BASE_ROT` 刀零。
- **目视**（`vm-views-19f.log`，另放大 `art-qa/knife-zoom.png` 核对）：稳态与确认帧结构一致——横柄、环在左、刃在右手外侧向右下、凹口朝左、袖向右下；检视绕环翻、挥刀扫、部署翻转入握连贯。
- **回归**：SELF_TEST PASS / WEAPON_CHECK 0 / KZ_CHECK 0 / VM_LAND 1.6mm（`self-test-knife5.log` 等）。

## 确认帧对照返工（2026-11-20 第五轮）

- **用户反馈**：参考对了但效果完全不一样。
- **独立视觉 diff**（子代理对照 `idle-video-2.png` 与渲染帧）：参考为柄近水平、环在拳左上、刃自柄右端先向右再上弯成月牙、凹口朝左下、刃面近竖直朝镜头、刃长约为拳宽 2/3。我方问题：刃根被拳腕遮挡、刃面斜朝上、可见刃长仅 1/3、环孔偏小。
- **修正**（`art/maps` @ `8ae8661`）：刃根外移至拳右缘之外（`fwd*0.14`），刃剖面在**屏幕平面**内画浅月牙（不再随握轴进深），刃根→尖向右上、凹口朝拳；柄加长至 0.205 接刃根；环深色钢留腕侧。
- **目视**（`vm-views-20f.log` + `art-qa/compare-hold.png` 整图并排 + `knife-zoom.png`）：环在拳左、刃在拳右外侧向右上弯、凹口朝拳、袖向右下，与确认帧结构一致。
- **回归**：SELF_TEST PASS / WEAPON_CHECK 0 / KZ_CHECK 0 / VM_LAND 1.6mm（`self-test-knife6.log` 等）。