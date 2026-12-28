# v0.9.7-oss.2 更新说明

**从 [v0.9.7-oss](https://github.com/zhangqi84/age-of-sail-hd2d/releases/tag/v0.9.7-oss) 升级**　先备份存档和签名资料。在本地 `main` 执行 `git pull --ff-only` 后，**必须重新运行 `python tools/fetch_assets.py`**，按新清单校验并解压 v0.9.7-oss.2 的两份 ZIP。130 港的模型索引已变更，旧包缺少新街屋，并含有已淘汰的模型。建议使用干净目录，避免残留文件。随后重新生成 BYOG 数据并导入 Godot。旧 Release 保留，可搭配原标签继续使用。

本次修订沿用游戏版本 **0.9.7**，以下变化相对 `v0.9.7-oss`。

- **片头和配乐**　片头按稳定曲目 ID 选择 `track_20`，跟随霓虹回路 Remix 偏好，最后 2.5 秒随画面淡出。播完或跳过后，标题从头播放可用的 `track_17`。未装 Remix 或单曲校验失败时回退到本地交响版，再尝试本地片头分轨。都没有时保留视频环境声与音效，无需安装额外曲库。
- **人物情报**　修复人物和提督数值达到 100 时挤入相邻栏的问题，任命界面按实际字宽排版。
- **海峡航行**　修复旗舰在狭窄水道经过港口时突然跳位的问题。未测区柔雾并入不透明水面着色，取消叠加透明平面，雾效不增加过绘。
- **海上流畅度**　预热天气渲染管线、后台混合并上传天气色表、减少重复光照更新、按扇区更新树木、缩小附近泊位搜索范围、限制诊断历史长度。
- **画面设置**　海上迷雾和总海图测绘网格可分别开关。默认以轻雾标示未测区域。
- **港口**　58 港新增沿水岸布置的 3D 桥梁和栈道。130 港重新布置街屋，重制 129 款建筑，按地块等比落位。入夜后窗灯逐扇亮起，修复店铺挂牌位置、点击区域和门板木纹。移除 20 款废弃模型及旧登记。
- **Android**　`versionCode` 从 4 升至 5。沿用原应用包名和签名密钥，可直接覆盖旧版以保留存档。安装前先备份，避免卸载。

## v0.9.7-oss 历史更新

从 v0.9.5-oss 升级时，请在新目录按[四端构建指南](build.md)重新获取资源与生成数据，并先备份存档。

- **手机和平板**适配横屏、安全区、触控数字盘、惯性滚动和手势缩放。移动端以 60 FPS 为优化目标，减少海陆绘制和跨区加载阻塞，按画质门槛选用 WebP 与硬件 ASTC。实际帧率取决于设备与场景。
- **古典航海 UI v1.1 / v1.2** 将名单、详情和调量操作逐级压盖，保留上一级上下文。改进舰队、人事、码头、造船厂和交易界面的可读性。
- **海战**新增全图观察态、点船查看情报、旗舰光环及可折叠的四阵营风向小地图。修复战后配乐衔接。
- **测绘与航速**新增 90×45 总海图网格、揭图框与交图进度，3D 海面可用柔雾标出未测区。暴风雨临时降至 0.25× 保护航行。委任、设航同速调速，无目标漂航也响应倍率。
- **舰队与经济**单港可寄泊 10 艘，存款上限为 1000 万，强化大明郑和宝船。改善新船船长选择和酒馆水手状态显示。
- **开源构建**公开包仅含 11 首原创音乐。第三方 Remix 完全可选，缺包时继续使用可用配乐。请参阅[许可与来源说明](../../THIRD_PARTY_NOTICES.md)。

## English

**Upgrading from [v0.9.7-oss](https://github.com/zhangqi84/age-of-sail-hd2d/releases/tag/v0.9.7-oss)** — Back up saves and signing files. On `main`, run `git pull --ff-only`, then **rerun `python tools/fetch_assets.py`** to verify and extract both v0.9.7-oss.2 ZIPs. The old packs lack new buildings and contain retired models that no longer match the index for the 130 ports. A fresh checkout avoids leftover files. Rebuild BYOG data and reimport in Godot. The previous Release remains available for its matching tag.

The game stays at **0.9.7**. Changes since `v0.9.7-oss` include the following.

- **Opening music** follows the Neon Circuit Remix preference for `track_20` and fades with the last 2.5 seconds of video. Finishing or skipping starts the available title track `track_17` from the beginning. If Remix is missing or fails verification, the player tries the local orchestral track, then a verified local backup. With neither installed, the video continues with ambient sound and effects.
- **Character and admiral panels** keep values of 100 in the correct column. Appointment screens fit numbers to their measured width.
- **Navigation** keeps the flagship on course when passing ports in narrow channels. Survey mist now runs in the opaque water shader with zero additional overdraw.
- **Smoother sailing** comes from weather pipeline warmup, background color table blending and uploads, fewer redundant lighting updates, sector-based tree updates, local berth searches and bounded diagnostic history.
- **Graphics settings** provide separate switches for sea mist and the chart grid. Light mist marks unsurveyed areas by default.
- **Ports** gain 3D bridges and boardwalks in 58 locations. All 130 ports use revised building layouts with 129 reworked models, proportional placement and individually lit windows at night. Shop signs, click targets and wooden door textures have been corrected. Twenty retired models and their references have been removed.
- **Android** raises `versionCode` from 4 to 5. Back up saves and install in place using the same application ID and signing key to keep your progress.

### Previous release

Since v0.9.5-oss, phone and tablet layouts support touch input, safe areas and gestures. WebP, hardware ASTC and rendering changes target 60 FPS where supported. The classic nautical UI v1.1/v1.2 stacks dialogs and restores the previous view on back. Naval battles add a spectator view, ship inspection and a collapsible four-faction minimap. The world chart adds a 90×45 survey grid, progress indicators and optional sea mist. Storms slow time to 0.25×. Delegated and plotted sailing follow the same speed controls. Ports can hold ten moored ships each, the deposit cap is ten million and Zheng He's treasure ship has been strengthened. Back up saves and rebuild from a fresh checkout using the [build guide](build.md).
