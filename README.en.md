# Age of Sail HD-2D · v0.9.7-oss.2

[中文](README.md) · [Build for all four platforms](docs/release/build.md) · [Release notes](docs/release/release-notes.md#english)

A non-commercial, community-built HD-2D sailing engine using Godot 4.7.2 and typed GDScript. This project is independent of the original rights holders.

<p align="center">
  <img src="docs/assets/wechat_qrcode.jpg" alt="QR code for the WeChat Official Account 张七十七" width="220" /><br />
  <strong>Scan to follow 张七十七 on WeChat and send 大航海 in a private message.</strong><br />
  Get directions to the latest builds on Quark Drive and optional resources including the Neon Circuit Remix.
</p>

**Bring your own game.** Use a lawfully acquired copy of the Chinese DOS edition of Uncharted Waters II. The public repository and Release contain no original game files, scripts, commercial soundtrack masters, derived orchestral or FM audio, or third-party Remix tracks. Keep your source files, generated data and client builds private.

## Revision 2 of v0.9.7

Explore rebuilt streets in 130 ports and 3D bridges in 58. See the [release notes](docs/release/release-notes.md#english) for opening music, navigation, rendering and Android upgrades.

**Upgrading from [v0.9.7-oss](https://github.com/zhangqi84/age-of-sail-hd2d/releases/tag/v0.9.7-oss)** — Back up saves and signing files. On `main`, run `git pull --ff-only`, then **rerun `python tools/fetch_assets.py`** to verify and extract both v0.9.7-oss.2 ZIPs. The old packs lack new buildings and contain retired models that no longer match the index for the 130 ports. A fresh checkout avoids leftover files. Rebuild BYOG data and reimport in Godot. The previous Release remains available for its matching tag.

## Quick start

Use Python 3.11 in a virtual environment and the standard Godot 4.7.2 editor. Start with a clean checkout. Git LFS is unnecessary. The two SHA-256 verified downloads provide artwork, fonts and 11 original tracks.

```bash
git clone --branch v0.9.7-oss.2 https://github.com/zhangqi84/age-of-sail-hd2d.git
cd age-of-sail-hd2d
python -m pip install Pillow jsonschema opencc-python-reimplemented
python tools/fetch_assets.py
export DOS_DIR="$HOME/Games/dos-original"
python tools/build_content.py --project . --original "$DOS_DIR" --verify
godot --headless --path . --editor --import
godot --path .
```

## Optional Neon Circuit Remix

A fellow player helped arrange permission for the project to use this high-quality Remix of the Uncharted Waters II soundtrack. See [the original video](https://www.bilibili.com/video/BV1JoQ8B7EAF/) and [the artist 霓虹回路 on Bilibili](https://space.bilibili.com/232613228) for listening and availability. **You can skip this entirely.** Building and playing work without it. Selecting Remix under Settings → Sound → Music Style leaves the available soundtrack in use when the pack is absent.

If you have permission and your own compatible tracks and index, set `NK2_NEON_DIR` to your external pack directory before the data build. Validated files go into `data/music/neon_remix/`. See [pack requirements](docs/release/build.md#remix). No separate use or redistribution rights are granted here.

## Export a client

Install matching Godot export templates, then follow the commands for [Windows](docs/release/build.md#windows), [macOS](docs/release/build.md#macos), [Android](docs/release/build.md#android) or [iOS](docs/release/build.md#ios). Mobile builds generate WebP and ASTC textures locally. Supply your own signing credentials. Android produces one arm64 APK. For iOS, archive the generated Xcode project to export a signed IPA.

Code is under [GPL-3.0](LICENSE). Project artwork, modern text and 11 original tracks are under [CC BY-SA 4.0](ASSET_LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) and [license texts](THIRD_PARTY_LICENSES.txt) for exceptions.
