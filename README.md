# Age of Sail HD-2D · v0.9.7-oss.3

**[四端构建指南 / Build guide](docs/release/build.md)** · [更新说明](docs/release/release-notes.md) · [繁體版](docs/release/release-notes.zh_hant.md) · [English](README.en.md)

用 Godot 4.7.2 和强类型 GDScript 开发的非商业航海游戏开源引擎。规则层可无头运行，画面采用 HD-2D。Windows、macOS、Android、iOS 共用同一套代码与数据。

<p align="center">
  <img src="docs/assets/wechat_qrcode.jpg" alt="微信公众号「张七十七」关注二维码" width="220" /><br />
  <strong>扫码关注微信公众号「张七十七」，私信回复「大航海」</strong><br />
  获取最新成品下载（夸克网盘）与霓虹回路 Remix 音乐等扩展资源指引。
</p>

**自备正版数据（BYOG）**　本项目与原版版权方无关联。公开仓库和 GitHub Release 不包含 DOS 原件、原版剧本、商业 CD 母带、原版派生交响曲、FM 音效或第三方 Remix。请使用合法取得的《大航海时代Ⅱ》DOS 中文版原件，在本机生成游戏数据。请勿上传原件、生成的 `data/` 或包含这些数据的安装包。

## v0.9.7-oss.3 更新

**已安装 [v0.9.7-oss.2](https://github.com/zhangqi84/age-of-sail-hd2d/releases/tag/v0.9.7-oss.2) 资产包？在 `main` 上执行 `git pull --ff-only` 即可，无需重下 2.63 GiB。** 本次仅更新引擎脚本与 Android 构建号，两份资产包完全不变。若之前按标签克隆，先执行 `git switch main`。

**全新克隆**后运行 `python tools/fetch_assets.py`，脚本会自动从 `v0.9.7-oss.2` 下载并校验两包。已下载但尚未解压时，可把两份 ZIP 放入 `releases/`，运行 `python tools/fetch_assets.py --local-dir ./releases`。从更早版本升级时，请备份存档和签名资料，并按首次构建步骤在新目录准备资产和数据。

- **港内夜景（`#2059`）** 修复提灯下人物头发和额头越亮反而越暗、出现黑灰斑的现象，减轻桌面端头顶的过曝辉光。
- **对话点按（`#2060`）** 点击或轻触屏幕任意非功能区即可补全当前句，再点继续。按钮和滚动条仍可操作。修复触屏与模拟鼠标设备号不一致时的事件配对，避免同一次点按穿透到 3D 场景。
- **Android（`#2061`）** 游戏对外版本保持 **0.9.7**，Android 构建号 `versionCode` 从 5 升至 **6**。

## 从 v0.9.5-oss 到 v0.9.7-oss

- 手机和平板适配安全区、触控、滚动和横屏分栏。移动端采用 WebP 与硬件 ASTC 纹理，优化加载和绘制，以 60 FPS 为目标。
- 古典航海 UI v1.1 / v1.2 采用逐级压盖叠层。人事、交易、造船与补给窗口支持逐层返回。
- 海战观察态支持查看全图和点船查情报，四阵营风向小地图可折叠。总海图新增 90×45 测绘网格与交图进度，3D 海面可选柔雾。
- 暴风雨期间临时降至 0.25×。委任与设航按同一倍率调速。单港寄泊上限提高至 10 艘，银行存款上限提高至 1000 万，强化大明郑和宝船。

## 从源码运行

公开仓零 Git LFS。准备官方 Godot 4.7.2 标准版与 Python 3.11，以下命令在虚拟环境中运行。将 `DOS_DIR` 指向包含原件的目录。Windows PowerShell、导出模板和签名配置见[构建指南](docs/release/build.md)。

```bash
git clone --branch v0.9.7-oss.3 https://github.com/zhangqi84/age-of-sail-hd2d.git
cd age-of-sail-hd2d
python -m pip install Pillow jsonschema opencc-python-reimplemented
python tools/fetch_assets.py
export DOS_DIR="$HOME/Games/dos-original"
python tools/build_content.py --project . --original "$DOS_DIR" --verify
godot --headless --path . --editor --import
godot --path .
```

`fetch_assets.py` 按 [manifest](content/assets-manifest.json) 下载并校验两份 ZIP，包含美术、字体及 11 首原创曲。已有压缩包时改用 `python tools/fetch_assets.py --local-dir ./releases`。

### 可选配乐 · 霓虹回路 Remix

这套高品质《大航海时代Ⅱ》Remix 配乐由热心玩家帮忙联系授权。请前往 B 站 UP 主[霓虹回路的主页](https://space.bilibili.com/232613228)或[原视频试听及了解获取方式](https://www.bilibili.com/video/BV1JoQ8B7EAF/)。**完全可以跳过，编译和游玩不受影响**。未安装时，切换「设置 → 声音 → 配乐风格」中的 Remix 选项不会改变实际播放的配乐。

已获合法使用权并备齐曲目和索引的用户，可在构建前将 `NK2_NEON_DIR` 指向仓库外的个人曲库，构建后位于 `data/music/neon_remix/`。详见[可选曲库格式和步骤](docs/release/build.md#remix)。项目使用授权不授予单独使用或再分发权。

## 构建和验证

| 目标 | 构建入口 | 产物 |
|---|---|---|
| [Windows](docs/release/build.md#windows) | `tools/export_game.py` · Windows Desktop | x86_64 EXE 与资源包 |
| [macOS](docs/release/build.md#macos) | `tools/export_game.py` · macOS | Universal APP |
| [Android](docs/release/build.md#android) | `tools/export/mobile_export.py --preset Android` | arm64 调试或正式签名单 APK |
| [iOS](docs/release/build.md#ios) | `tools/export/mobile_export.py --preset iOS` | Xcode 工程，签名后安装或归档导出 IPA |

[构建指南](docs/release/build.md)列出安装依赖、ASTC、签名、真机验证与自测命令。遇到问题请在 Issues 附上版本号、系统、设备、复现步骤与去除个人信息的错误日志。

## 许可

- 源代码与构建脚本使用 [GPL-3.0](LICENSE)。
- 自制美术、现代文本与 11 首原创配乐使用 [CC BY-SA 4.0](ASSET_LICENSE)。
- 字体、音色库、地理数据、环境声及其他组件详见[第三方说明](THIRD_PARTY_NOTICES.md)和[许可原文](THIRD_PARTY_LICENSES.txt)。自备内容不适用本项目的开源许可。
