# v0.9.7-oss.3 四端构建指南 / Build guide

[中文首页](../../README.md) · [English overview](../../README.en.md) · [Windows](#windows) · [macOS](#macos) · [Android](#android) · [iOS](#ios) · [可选曲库](#remix)

首次构建按顺序完成环境、资产、数据和导入，再选目标平台。移动端另做[纹理准备](#mobile)。示例使用 Bash 或 PowerShell，从项目根目录执行。命令中的示例目录、包名和账户信息均由构建者自行替换。保留足够空间存放源码、两份 ZIP、解压资源、临时副本、纹理缓存和最终应用。

| 产物 | 构建主机 | 附加工具 |
|---|---|---|
| Windows x86_64 EXE | Windows 或 macOS | Windows 模板，Windows 本机冒烟 |
| macOS Universal APP | macOS | macOS 模板 |
| Android 单 APK | macOS 或 Linux x86_64/arm64 | Android 与主机模板、JDK 17、SDK/NDK、Gradle、WebP、ASTC |
| iPhone / iPad APP、IPA | macOS | iOS 与 macOS 模板、完整 Xcode、Apple 签名、WebP、ASTC |

**已安装 [v0.9.7-oss.2](https://github.com/zhangqi84/age-of-sail-hd2d/releases/tag/v0.9.7-oss.2) 资产包？在 `main` 上执行 `git pull --ff-only` 即可，无需重下 2.63 GiB。** 本次仅更新引擎脚本与 Android 构建号，两份资产包完全不变。若之前按标签克隆，先执行 `git switch main`。

**全新克隆**后运行 `python tools/fetch_assets.py`，脚本会自动从 `v0.9.7-oss.2` 下载并校验两包。已下载但尚未解压时，可把两份 ZIP 放入 `releases/`，运行 `python tools/fetch_assets.py --local-dir ./releases`。从更早版本升级时，请备份存档和签名资料，并按首次构建步骤在新目录准备资产和数据。

## 环境和数据 / Common setup

1. 安装 Git、Python 3.11 和 [Godot 4.7.2 标准版](https://godotengine.org/download/archive/)。在编辑器的「管理导出模板」安装 **4.7.2.stable 官方模板**。运行 `godot --version` 应以 `4.7.2.stable.official.` 开头。Windows 请将控制台版可执行文件路径赋给下文的 `$Godot`。macOS 可将应用内的可执行文件链接到 PATH 或设置 `GODOT`。
2. 准备合法取得的 DOS 中文版原件，放在仓库外的独立目录。路径直接指向含 `MAIN.EXE` 等文件的层级。保持[输入清单](../inputs/original-files.sha256)中的文件名和大小写。无需提供私人研究目录或音乐包。
3. 在干净的工作目录执行以下命令。已有旧构建时另建工作目录，避免旧曲库残留或 `build/members` 已存在导致拒绝覆盖。换版本前备份存档与本地签名资料。

**macOS / Linux · Bash**

```bash
git clone --branch v0.9.7-oss.3 https://github.com/zhangqi84/age-of-sail-hd2d.git
cd age-of-sail-hd2d
python3.11 -m venv .venv
source .venv/bin/activate
python -m pip install Pillow==11.3.0 jsonschema opencc-python-reimplemented
export GODOT="$(command -v godot)"  # 或指定 Godot 可执行文件的绝对路径
"$GODOT" --version
export DOS_DIR="$HOME/Games/dos-original"
python tools/fetch_assets.py
python tools/ci/check_lfs_real.py
python tools/build_content.py --project . --original "$DOS_DIR" --verify
"$GODOT" --headless --path . --editor --import
"$GODOT" --headless --path . -- --smoke-title
```

**Windows · PowerShell**

```powershell
git clone --branch v0.9.7-oss.3 https://github.com/zhangqi84/age-of-sail-hd2d.git
Set-Location age-of-sail-hd2d
py -3.11 -m venv .venv
$Py = ".\.venv\Scripts\python.exe"
$Godot = (Get-Command godot).Source
$Dos = Join-Path $HOME "Games\dos-original"
& $Godot --version
& $Py -m pip install Pillow==11.3.0 jsonschema opencc-python-reimplemented
& $Py tools/fetch_assets.py
& $Py tools/ci/check_lfs_real.py
& $Py tools/build_content.py --project . --original $Dos --verify
& $Godot --headless --path . --editor --import
& $Godot --headless --path . -- --smoke-title
```

下载脚本按[资产清单](../../content/assets-manifest.json)核对 `assets-hd2d.zip` 和 `assets-shared.zip` 的 SHA-256 再解压。离线时以 `python tools/fetch_assets.py --local-dir ./releases` 替换下载步骤，两个对应版本的压缩包都放进该目录。仓库不需安装 Git LFS。数据构建成功会生成 `data/manifest.json`，启动检查应出现 `NK2_SMOKE_TITLE_READY` 且无 `ERROR:`。实际游玩执行 `"$GODOT" --path .` 或 `& $Godot --path .`。

## Remix

**完全可选。** 热心玩家帮忙联系授权的高品质《大航海时代Ⅱ》Remix 由 B 站 UP 主[霓虹回路](https://space.bilibili.com/232613228)创作，可到[原视频](https://www.bilibili.com/video/BV1JoQ8B7EAF/)试听并了解获取方式。公开仓库及两份资产包都不含这 23 首音频或专属索引。跳过后可正常编译游玩，设置 → 声音 → 配乐风格中的 Remix 选项不改变实际播放。使用授权不包含第三方单独使用或再分发权。

已有合法、兼容的个人曲库时，在上述 **build_content 之前** 设置 `export NK2_NEON_DIR="$HOME/Music/neon_remix"`，PowerShell 用 `$env:NK2_NEON_DIR = Join-Path $HOME "Music\neon_remix"`。该仓库外目录直接放 `index.json` 和对应的 Ogg Vorbis 文件。构建会验证后复制到 `data/music/neon_remix/`，自动纳入清单及四端导出。索引声明 `format=music-pack-v1`、`sample_rate=48000`、`channels=2`。每条 `tracks` 记录含稳定 ID、文件名、SHA-256、实际采样帧数及循环字段，规则见[校验器](../../tools/content/music_remaster.py)。文件集合、帧数或摘要不符将停止构建。无需曲库时取消环境变量，在全新目录按默认步骤重建。

A fellow player helped arrange permission for the project to use this high-quality Remix. The [artist](https://space.bilibili.com/232613228) and [original video](https://www.bilibili.com/video/BV1JoQ8B7EAF/) are on Bilibili. Skip it freely. Without the pack, selecting Remix leaves playback unchanged. For a lawfully acquired compatible pack, point `NK2_NEON_DIR` at the external folder containing the index and Ogg files before building. No redistribution rights are granted.

## Windows

在已完成准备的 PowerShell 会话中运行。默认不签名。如需签名，请用自己的代码签名证书和 Windows SDK 的 SignTool，在生成所有包后签名，再用 `signtool verify /pa` 校验。

```powershell
New-Item -ItemType Directory -Force dist/windows | Out-Null
& $Py tools/export_game.py --project . --godot $Godot --preset "Windows Desktop" --output dist/windows/NewKoukai2.exe --release --check-art
& $Py tools/ci/smoke_export.py --binary dist/windows/NewKoukai2.exe
```

在 macOS 上交叉导出可用 `mkdir -p dist/windows`，再运行 `python tools/export_game.py --project . --godot "$GODOT" --preset "Windows Desktop" --output dist/windows/NewKoukai2.exe --release --check-art`。将整个输出目录复制到 Windows 后进行启动检查。保留同目录的主 PCK、`art.pck`、`audio.pck` 和许可文件。

## macOS

```bash
mkdir -p dist/macos
python tools/export_game.py --project . --godot "$GODOT" --preset macOS \
  --output dist/macos/NewKoukai2.app --release --check-art
python tools/ci/smoke_export.py --binary dist/macos/NewKoukai2.app
```

保留 APP 内的 `Contents/Resources` 分包及旁边的许可说明。默认不做 Developer ID 签名和公证。自用如需本地临时签名，可执行 `codesign --force --deep --sign - dist/macos/NewKoukai2.app`，然后以 `codesign --verify --deep --strict dist/macos/NewKoukai2.app` 核验。临时签名不能替代 Developer ID 和公证。

## Mobile

移动端在 **macOS 或 Linux Bash** 中继续使用同一个 Python 3.11 环境。iOS 只支持 macOS。需要 `unzip`、libwebp 的 `cwebp` 与匹配主机的 Godot 模板。macOS 可用 `brew install webp astcenc`，Linux 可用发行版的 `webp` 与 `astcenc` 包。独立 astcenc 命令仅供诊断，实际编码使用下列固定版本的 Python 绑定。

```bash
python -m pip install -r tools/export/requirements-astc.txt
cwebp -version
python -c "import astc_encoder, PIL, archspec"
export NK2_MOBILE_OUT="$PWD/build/mobile-out"
export OUT="$NK2_MOBILE_OUT"
```

`--out` 优先于 `NK2_MOBILE_OUT`，默认 `build/mobile-out`。项目内只允许写到 `build/` 下，也可以使用项目外的独立目录。非标准位置可设 `CWEBP` 和 `GODOT` 指向可执行文件。勿提交输出、证书、密钥或签名配置。

后续两端命令都会调用 [mobile_art.py](../../tools/export/mobile_art.py) 生成 WebP、拆分模型，再调用 [mobile_astc.py](../../tools/export/mobile_astc.py) 按画质阈值选择 4×4 或 8×8 的硬件纹理块。保留原图回退。可用 `NK2_ASTC_CACHE` 指定缓存，默认在 `$OUT/astc-cache`，报告位于 `$OUT/models/astc-report.json`。首次构建耗时较长。诊断用 `--no-city-astc` 或 `--lossless`，复核时带相同参数。

## Android

**准备 SDK**　使用 Android Studio SDK Manager 安装 Command-line Tools，或将 `sdkmanager` 加入 PATH。安装 OpenJDK 17。版本取自 Godot 4.7.2 的 `android_source.zip/config.gradle`。macOS 示例见下，Linux 请用实际 SDK 和 JDK 根目录替换前两行。

```bash
export ANDROID_HOME="$HOME/Library/Android/sdk"
export JAVA_HOME="$(/usr/libexec/java_home -v 17)"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
sdkmanager --sdk_root="$ANDROID_HOME" "platform-tools" "platforms;android-36" \
  "build-tools;36.1.0" "ndk;29.0.14206865" "cmake;3.10.2.4988404"
sdkmanager --sdk_root="$ANDROID_HOME" --licenses
java -version
```

在 Godot 编辑器设置 → 导出 → Android 中，将 Java SDK Path 和 Android SDK Path 分别设为上述目录。首次 Gradle 构建需要联网。脚本解压官方 Android 源模板，配置 NKP 免二次压缩，使用 Android 构建号 6。详见 [Godot Android 导出](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)。

仅设置环境变量时，已有编辑器配置可能仍指向旧 JDK，报“编辑器设置中需要有效的 Java SDK 路径”。除了在编辑器中手动更正，macOS 也可用以下命令配置一个全新的独立编辑器副本，保留日常编辑器设置。仅在首次配置时运行，目录须为新建专用目录，使用默认模板安装位置。

```bash
mkdir -p "$OUT"
ENGINE="$(mktemp -d "$OUT/engine.XXXXXX")"
cp -R /Applications/Godot.app "$ENGINE/Godot.app"
touch "$ENGINE/_sc_"
python tools/ci/prepare_android.py --config-home "$ENGINE" \
  --android-sdk "$ANDROID_HOME" --java-sdk "$JAVA_HOME"
mv "$ENGINE/godot" "$ENGINE/editor_data"
ln -s "$HOME/Library/Application Support/Godot/export_templates" "$ENGINE/editor_data/export_templates"
export GODOT="$ENGINE/Godot.app/Contents/MacOS/Godot"
```

**调试与安装**　使用编辑器生成的调试密钥。也可在本机设置 `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`、`GODOT_ANDROID_KEYSTORE_DEBUG_USER`、`GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD`。打开设备 USB 调试并授权，只连接目标设备。

```bash
python tools/export/mobile_export.py --preset Android
adb devices
adb install -r "$OUT/android/debug/NewKoukai2.apk"
```

**正式 APK**　用自己的私有目录和新文件名创建密钥。已有密钥时跳过生成步骤，保持更新签名一致。以下使用 PKCS12，密钥和容器使用同一密码。密码只在交互提示中输入，勿写入脚本、命令历史或仓库。

```bash
mkdir -p "$HOME/.android"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$HOME/.android/sail-release.p12"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="sail"
keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 3072 -validity 10000 \
  -keystore "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" -alias "$GODOT_ANDROID_KEYSTORE_RELEASE_USER"
read -r -s -p "Keystore password: " GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
echo
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
python tools/export/mobile_export.py --preset Android --release --out "$OUT"
unset GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
APK="$OUT/android/release/NewKoukai2.apk"
BT="$ANDROID_HOME/build-tools/36.1.0"
"$BT/zipalign" -c -P 16 4 "$APK"
"$BT/apksigner" verify --verbose --print-certs "$APK"
"$BT/aapt" dump badging "$APK"
python tools/export/mobile_export.py --preset Android --release --check-only
adb install -r "$APK"
```

脚本对未签名包先做 [16 KiB ZIP 对齐](https://developer.android.com/tools/zipalign)，再签名并复核。该检查针对 APK 内未压缩库的对齐。单 APK 覆盖项目支持的 Android 10+、arm64-v8a、Vulkan 1.1 设备，不含 x86 或 32 位 ABI。调试包和正式包签名不同，覆盖安装失败时先备份存档，勿直接卸载。APK 校验与无头启动无法代替真机测试。

## iOS

**准备 Apple 开发环境**　在 Mac 安装完整 Xcode 并首次打开，安装 iOS 平台组件，登录 Apple 开发者账号，在项目对应团队下准备唯一 Bundle Identifier。启用真机开发者模式并连接、信任设备。公开预设中团队、Bundle ID、签名身份、描述文件 UUID 均为空。脚本只在临时副本写入团队与包名。详见 [Godot iOS 导出](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html)。

```bash
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-path
read -r -p "Your 10-character Apple Team ID: " APPLE_TEAM_ID
read -r -p "Your registered bundle identifier: " APPLE_BUNDLE_ID
export APPLE_TEAM_ID APPLE_BUNDLE_ID
python tools/export/mobile_export.py --preset iOS --release --out "$OUT"
python tools/export/mobile_export.py --preset iOS --release --check-only
PROJ="$OUT/ios/release/NewKoukai2.xcodeproj"
xcodebuild -list -project "$PROJ"
open "$PROJ"
```

保留工程旁的 PCK、框架和资源。在 Xcode 的 Signing & Capabilities 选择团队，核对 Bundle Identifier。自动签名可由 Xcode 创建或下载匹配描述文件。手动签名时安装自己的证书和 Provisioning Profile，关闭自动签名，在 Release 中选择对应身份和描述文件。以下命令以自动签名为例。手动模式去掉 `-allowProvisioningUpdates` 并采用本机工程设置。

**Release 真机安装**　通过 `xcrun devicectl list devices` 查看已连接设备，输入自己设备的标识。选择与真机匹配的开发签名，或在 Xcode 中选择设备并 Run。

```bash
xcrun devicectl list devices
read -r -p "Device identifier: " DEVICE
xcodebuild -project "$PROJ" -scheme NewKoukai2 -configuration Release \
  -destination "platform=iOS,id=$DEVICE" -derivedDataPath "$OUT/DerivedData" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
APP="$OUT/DerivedData/Build/Products/Release-iphoneos/NewKoukai2.app"
codesign --verify --deep --strict "$APP"
xcrun devicectl device install app --device "$DEVICE" "$APP"
```

**归档与 IPA**　需要支持对应分发方式的 Apple 开发者资格、证书与描述文件。示例供已登记设备调试使用。先运行 `xcodebuild -help` 核对本机支持的导出方法。也可在 Organizer 选择归档后通过 Distribute App → Development / Debugging 本地导出。

```bash
ARCHIVE="$OUT/ios/NewKoukai2.xcarchive"
xcodebuild -project "$PROJ" -scheme NewKoukai2 -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  -derivedDataPath "$OUT/DerivedData" -allowProvisioningUpdates archive
PLIST="$OUT/ios/ExportOptions.plist"
plutil -create xml1 "$PLIST"
plutil -insert method -string debugging "$PLIST"
plutil -insert signingStyle -string automatic "$PLIST"
plutil -insert teamID -string "$APPLE_TEAM_ID" "$PLIST"
plutil -lint "$PLIST"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$PLIST" \
  -exportPath "$OUT/ios/ipa" -allowProvisioningUpdates
unzip -t "$OUT"/ios/ipa/*.ipa
```

Ad Hoc 导出需选已登记设备的分发描述文件，并按本机 Xcode 说明改用 `release-testing`。个人免费团队的真机运行能力与 IPA 分发权限不同。自动签名若失败，请检查团队、Bundle ID、证书、描述文件与设备是否匹配。安装后实测片头跳过、触摸、旋转与安全区、存读档和音频切换。

Godot 4.7.2 模板在 Xcode 中可能提示相机、麦克风或照片库的用途说明为空，另有 `dummy.h` 的 `#pragma once` 警告及未使用 AppIntents 时跳过元数据提取的提示。在游戏不访问这些权限的情况下，这些模板提示不影响本地构建或签名后的真机测试。提交 TestFlight 或 App Store 前请核对 `Info.plist`，移除未使用的空权限声明，并为确实使用的权限填写真实用途。

## 开发自测 / Checks

移动脚本输出 `MOBILE_PACK_OK` 后还会用主机模板无头加载游戏并检查 `NK2_SMOKE_TITLE_READY`。运行测试和 `tools/ci/lint.py` 前须先用 `python tools/fetch_assets.py` 拉取完整资产，否则美术索引校验会报告缺失文件。公开模式审计只在**未下载资产的干净源码副本**执行。维护者如需在已下载资产的副本上检查压缩海图路径，Python 3.11–3.13 还需安装 `zstandard`，Python 3.14 起使用标准库。

```bash
python -m pip install pytest numpy fonttools ruff==0.13.3 gdtoolkit==4.5.0
python -m pytest -q tools
python tools/ci/lint.py
python tools/export/build_notices.py --check
```

本版源码标签为 `v0.9.7-oss.3`，资产清单中的 `release_tag` 仍为 `v0.9.7-oss.2`。未通过 SHA-256 校验的文件不要解压。签名和构建日志可能包含个人信息，提交问题时先脱敏。
