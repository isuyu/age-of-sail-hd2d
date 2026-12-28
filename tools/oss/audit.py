"""开源合规与红线审计脚本。

检查项：
1. 禁止存在任何 P0 版权受限音频与 P1 内部/隐私目录；
2. 禁止跟踪文本文件中出现本机绝对路径或商业母带引用；
3. content/music/remaster/index.json 与 pool.json 仅保留纯原创曲目且与磁盘一致；
4. 在 --public-mode 下额外检查：零 Git LFS 规则、零大体积 Release 二进制资产进 Git、
   必需的 LICENSE / ASSET_LICENSE / THIRD_PARTY_NOTICES.md / assets-manifest.json 齐全。
"""

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.oss import resource_paths  # noqa: E402
from tools.oss.policy import (  # noqa: E402
    ASSETS_MANIFEST,
    FORBIDDEN_TEXT_PATTERNS,
    PRIVATE_BUILD_PATTERNS,
    classify_release_asset,
    is_forbidden_path,
    is_private_only,
)

SKIP_SCAN_PATHS = {
    "tools/oss/policy.py",
    "tools/oss/audit.py",
    "tools/oss/sync_from_main.py",
    "docs/oss-branch-maintenance.md",
}

TEXT_SUFFIXES = {
    ".py",
    ".ps1",
    ".godot",
    ".plist",
    ".import",
    ".csv",
    ".cmd",
    ".xml",
    ".gd",
    ".gdshader",
    ".tscn",
    ".tres",
    ".json",
    ".md",
    ".txt",
    ".cfg",
    ".sh",
    ".yml",
    ".yaml",
    ".toml",
    ".ini",
    ".iss",
    ".c",
    ".h",
}

SKIP_DIRS = {
    ".git",
    ".godot",
    "data",
    "build",
    ".pytest_cache",
    ".ruff_cache",
    "__pycache__",
}


def iter_files(root: Path) -> list[str]:
    results = []
    for path in root.rglob("*"):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if rel.parts[0] in SKIP_DIRS or "__pycache__" in rel.parts:
            continue
        results.append(rel.as_posix())
    return sorted(results)


def audit(root: Path, public_mode: bool = False) -> list[str]:
    errors: list[str] = []
    files = iter_files(root)
    patterns = [re.compile(p) for p in FORBIDDEN_TEXT_PATTERNS]

    for rel in files:
        if is_forbidden_path(rel):
            errors.append(f"[红线路径] 禁止出现在开源分支：{rel}")
        path = root / rel
        if path.is_symlink():
            errors.append(f"[链接] 不允许导出符号链接：{rel}")
            continue
        if public_mode:
            if is_private_only(rel):
                errors.append(f"[内部材料] {rel}")
            pack = classify_release_asset(rel)
            if pack is not None:
                errors.append(
                    f"[零LFS违例] 应走 Release 包 ({pack}) 的资产不应留在公开 Git 仓：{rel}"
                )
        if path.stat().st_size <= 1024 and path.read_bytes().startswith(
            b"version https://git-lfs.github.com/spec/"
        ):
            errors.append(f"[LFS 指针] {rel}")
        if (
            public_mode
            and path.name == ".gitattributes"
            and re.search(r"filter\s*=\s*lfs", path.read_text())
        ):
            errors.append(f"[LFS 规则] {rel}")
        if rel.startswith(resource_paths.CHUNKS + "/") and path.suffix == ".res":
            data = b"".join(resource_paths.unpack(path.read_bytes())[1])
            if resource_paths.LOCAL.search(data):
                errors.append(f"[区块内嵌路径] {rel}")
        elif classify_release_asset(rel) is not None:
            data = path.read_bytes()
            if any(
                token in data
                for token in (b"/Volumes/", b"/Users/", b"/home/", b"\\Users\\")
            ):
                errors.append(f"[资产内嵌路径] {rel}")
        if rel in SKIP_SCAN_PATHS:
            continue
        if path.suffix.lower() in TEXT_SUFFIXES or path.name in (
            ".gitignore",
            ".gitattributes",
        ):
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            # 维护树保留不导出的历史记录与安装器，既有隐私及版权检查仍全量执行。
            private = not public_mode and is_private_only(rel)
            for pat in patterns:
                if private and pat.pattern in PRIVATE_BUILD_PATTERNS:
                    continue
                if pat.search(text):
                    errors.append(f"[敏感/违禁引用] {rel} 命中 {pat.pattern}")

    # 校验音乐索引与候选池无原版/母带残留
    idx_path = root / "content/music/remaster/index.json"
    if not idx_path.is_file():
        errors.append("[音乐索引] 缺少 content/music/remaster/index.json")
    else:
        idx = json.loads(idx_path.read_text(encoding="utf-8"))
        tracks = idx.get("tracks", [])
        allowed = {
            f"orig_{name}.ogg"
            for name in (
                "city_africa",
                "city_americas",
                "city_china",
                "city_india",
                "city_japan",
                "city_mideast",
                "city_seasia",
                "port_market",
                "port_outpost",
                "sea_farwater",
                "sea_tailwind",
            )
        }
        if (
            len(tracks) != len(allowed)
            or {row.get("file") for row in tracks} != allowed
        ):
            errors.append("[音乐索引] 必须恰好包含获准的 11 首原创曲目")
        audio = {
            rel
            for rel in files
            if rel.startswith("content/")
            and Path(rel).suffix.lower()
            in {".ogg", ".wav", ".mp3", ".flac", ".m4a", ".opus"}
        }
        expected = (
            set()
            if public_mode
            else {"content/music/remaster/" + name for name in allowed}
        )
        if audio != expected:
            errors.append(
                f"[音乐文件] 实际与许可清单不一致：{sorted(audio ^ expected)[:5]}"
            )
        for row in tracks:
            name = row.get("file")
            if name in allowed and not public_mode:
                payload = idx_path.parent / name
                if payload.is_file() and hashlib.sha256(
                    payload.read_bytes()
                ).hexdigest() != row.get("sha256"):
                    errors.append(f"[音乐摘要] {name} 与索引不一致")
            tid = str(row.get("id", ""))
            if not tid.startswith("ORIG:") or tid == "ORIG:empty_eyes":
                errors.append(f"[音乐索引] 含非纯原创条目：{tid}")

    pool_path = root / "content/music/remaster/pool.json"
    if pool_path.is_file():
        pool = json.loads(pool_path.read_text(encoding="utf-8"))
        for key, ids in pool.get("scenes", {}).items():
            if "ORIG:empty_eyes" in ids:
                errors.append(f"[音乐候选池] {key} 仍含 ORIG:empty_eyes")

    if public_mode:
        for folder in ("data", "build", ".godot", "dist", "local"):
            if (root / folder).exists():
                errors.append(f"[构建输出] 不得存在于干净公开仓：{folder}")
        errors.extend(check_document_links(root, files))
        for required in (
            "LICENSE",
            "ASSET_LICENSE",
            "README.md",
            "README.en.md",
            "THIRD_PARTY_NOTICES.md",
            "THIRD_PARTY_LICENSES.txt",
            ASSETS_MANIFEST,
            "tools/fetch_assets.py",
            "tools/export/mobile_export.py",
            "tools/export/mobile_art.py",
            "tools/export/mobile_astc.py",
            "tools/export/requirements-astc.txt",
            "docs/release/build.md",
            "docs/release/release-notes.md",
            "docs/assets/wechat_qrcode.jpg",
        ):
            if not (root / required).is_file():
                errors.append(f"[发布缺件] 公开仓库缺少必需文件：{required}")

    return errors


def check_document_links(root: Path, files: list[str]) -> list[str]:
    """检查 Markdown 行内链接、图片和 HTML 图片，按大小写核对公开文件名。"""
    from urllib.parse import unquote, urlsplit

    root = root.resolve()
    errors = []
    targets = set(files)
    for rel in files:
        if not rel.endswith(".md"):
            continue
        text = (root / rel).read_text(encoding="utf-8")
        for link in re.findall(r'(?:\]\(|(?:href|src)=")([^"\s)]+)', text):
            url = urlsplit(link)
            if url.scheme or url.netloc:
                continue
            target = (root / rel).parent / unquote(url.path) if url.path else root / rel
            target = target.resolve()
            if not target.is_relative_to(root) or (
                target.relative_to(root).as_posix() not in targets
                and not target.is_dir()
            ):
                errors.append(f"[文档断链] {rel} → {link}")
            elif url.fragment and target.suffix == ".md":
                headings = re.findall(
                    r"^#+\s+(.+)$", target.read_text(encoding="utf-8"), re.M
                )
                anchors = {
                    re.sub(r"[^\w -]", "", h.lower()).replace(" ", "-")
                    for h in headings
                }
                if unquote(url.fragment) not in anchors:
                    errors.append(f"[文档锚点] {rel} → {link}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="待审计目录（默认仓库根目录）",
    )
    parser.add_argument(
        "--public-mode",
        action="store_true",
        help="启用公开仓库严格检查（零 LFS、Release 资产已剥离、协议齐全）",
    )
    args = parser.parse_args()
    errors = audit(args.root.resolve(), public_mode=args.public_mode)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        print(f"AUDIT FAILED: {len(errors)} 项问题", file=sys.stderr)
        return 1
    mode = "public" if args.public_mode else "oss-branch"
    print(f"AUDIT OK ({mode}): {args.root.resolve()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
