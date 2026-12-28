# v0.9.7-oss 更新说明

从 v0.9.5-oss 升级时，请在新目录按[四端构建指南](build.md)重新获取资源与生成数据，并先备份存档。

- **手机和平板**适配横屏、安全区、触控数字盘、惯性滚动和手势缩放。移动端以 60 FPS 为优化目标，减少海陆绘制和跨区加载阻塞，按画质门槛选用 WebP 与硬件 ASTC。实际帧率取决于设备与场景。
- **古典航海 UI v1.1 / v1.2** 将名单、详情和调量操作逐级压盖，保留上一级上下文。改进舰队、人事、码头、造船厂和交易界面的可读性。
- **海战**新增全图观察态、点船查看情报、旗舰光环及可折叠的四阵营风向小地图。修复战后配乐衔接。
- **测绘与航速**新增 90×45 总海图网格、揭图框与交图进度，3D 海面可用柔雾标出未测区。暴风雨临时降至 0.25× 保护航行。委任、设航同速调速，无目标漂航也响应倍率。
- **舰队与经济**单港可寄泊 10 艘，存款上限为 1000 万，强化大明郑和宝船。改善新船船长选择和酒馆水手状态显示。
- **开源构建**公开包仅含 11 首原创音乐。第三方 Remix 完全可选，缺包时继续使用可用配乐。请参阅[许可与来源说明](../../THIRD_PARTY_NOTICES.md)。

## English

Since v0.9.5-oss, phone and tablet layouts support touch input, safe areas and gestures. WebP, hardware ASTC and rendering changes target 60 FPS where supported. The classic nautical UI v1.1/v1.2 stacks dialogs and restores the previous view on back. Naval battles add a spectator view, ship inspection and a collapsible four-faction minimap. The world chart adds a 90×45 survey grid, progress indicators and optional sea mist. Storms slow time to 0.25×. Delegated and plotted sailing follow the same speed controls. Ports can hold ten moored ships each, the deposit cap is ten million and Zheng He's treasure ship has been strengthened. Back up saves and rebuild from a fresh checkout using the [build guide](build.md).
