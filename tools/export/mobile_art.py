"""移动包 WebP 缓存。缓存仅提供候选文件，导出插件仍按 Godot 解码结果区分无损与绘景画质检查。"""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile


# 只有不透明绘景进入候选。UI、线稿、精灵、数据贴图和带透明通道的图都走无损。
PAINTINGS = {
    "shared/facilities",
    "shared/endings",
    "shared/story",
    "shared/discoveries",
    "shared/sea_events",
    "shared/ship_cards",
    "shared/ship_cards/v",
}


def painting(path: str) -> bool:
    return path.endswith(".png") and (
        path.startswith("hd2d/battle/coast/")
        or Path(path).parent.as_posix() in PAINTINGS
    )


def prepare(root: Path, cache: Path, quality: int = 0) -> None:
    art = root / "content/art"
    rows = json.loads((art / "export_manifest.json").read_bytes())["files"]
    cache.mkdir(parents=True, exist_ok=True)

    options = (
        ["-q", str(quality), "-sharp_yuv"]
        if quality
        else ["-lossless", "-exact", "-q", "75"]
    )

    def encode(row: dict) -> int:
        digest = row["sha256"]
        source = (art / row["path"]).resolve()
        if not re.fullmatch("[0-9a-f]{64}", digest) or not source.is_relative_to(art):
            raise ValueError("无效的美术清单路径或摘要")
        dest = cache / (digest + ".webp")
        if not dest.is_file():
            # -exact 保留完全透明像素下的颜色。用原子替换避免中断留下半个缓存文件。
            with tempfile.TemporaryDirectory(dir=cache) as tmp:
                temp = Path(tmp) / "image.webp"
                subprocess.run(
                    [
                        os.getenv("CWEBP", "cwebp"),
                        "-quiet",
                        "-m",
                        "4",
                        *options,
                        source,
                        "-o",
                        temp,
                    ],
                    check=True,
                )
                temp.replace(dest)
        return max(0, source.stat().st_size - dest.stat().st_size)

    pngs = [
        row
        for row in rows
        if row["path"].endswith(".png") and (not quality or painting(row["path"]))
    ]
    with ThreadPoolExecutor(max_workers=5) as pool:
        saved = sum(pool.map(encode, sorted(pngs, key=lambda r: -r["size"])))
    print(
        f"NK2_WEBP_CACHE quality={quality} png={len(pngs)} candidate_saved={saved}",
        flush=True,
    )


def model_parts(data: bytes):
    """按内嵌图像的 bufferView 切片。连同 JSON、填充与未引用区段逐字节保留。"""
    if data[:4] != b"glTF" or data[16:20] != b"JSON":
        raise ValueError("GLB 缺少 JSON 块")
    end = 20 + struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:end])
    spans = set()
    for image in doc.get("images", []):
        if "bufferView" not in image:
            continue
        view = doc["bufferViews"][image["bufferView"]]
        start = end + 8 + view.get("byteOffset", 0)
        stop = start + view["byteLength"]
        if view["buffer"] or not end < start < stop <= len(data):
            raise ValueError("GLB 图像区域越界")
        spans.add((start, stop))
    cursor = 0
    for start, stop in sorted(spans):
        if start < cursor:
            raise ValueError("GLB 图像区域重叠")
        if cursor < start:
            yield data[cursor:start]
        yield data[start:stop]
        cursor = stop
    if cursor < len(data):
        yield data[cursor:]


def pack_models(root: Path, cache: Path, city_astc: bool = True) -> Path:
    """模型与贴图按内容去重，共享分块沿用 NKP 原有的按条目压缩和校验。"""
    from hashlib import sha256
    from tools.pack import nkp

    art = root / "content/art"
    rows = json.loads((art / "export_manifest.json").read_bytes())["files"]
    models = [row for row in rows if row["path"].endswith(".glb")]
    fingerprint = b"NK2GLB01" + json.dumps(models, sort_keys=True).encode()
    selected = {}
    if city_astc:
        from tools.export import mobile_astc

        astc_cache = Path(os.getenv("NK2_ASTC_CACHE", cache.parent / "astc-cache"))
        result = mobile_astc.prepare(root, rows, astc_cache)
        selected = mobile_astc.select(result)
        fingerprint += (
            mobile_astc.VERSION
            + json.dumps(
                {k: v["sha256"] for k, v in selected.items()}, sort_keys=True
            ).encode()
        )
        cache.mkdir(exist_ok=True, parents=True)
        (cache / "astc-report.json").write_text(
            json.dumps(result, indent=2, sort_keys=True)
        )
        print(f"NK2_ASTC selected={len(selected)} candidates={len(result)}", flush=True)
    digest = sha256(fingerprint).hexdigest()
    target = cache / (digest + ".nkp")
    if target.is_file():
        return target

    def read(row: dict) -> bytes:
        path = (art / row["path"]).resolve()
        if not path.is_relative_to(art):
            raise ValueError("模型路径越界")
        data = path.read_bytes()
        if sha256(data).hexdigest() != row["sha256"]:
            raise ValueError("模型 SHA 不符：" + row["path"])
        return data

    def entries():
        seen = set()
        for name, info in selected.items():
            payload = (astc_cache / (info["key"] + ".astc")).read_bytes()
            if sha256(payload).hexdigest() != info["sha256"]:
                raise ValueError("ASTC 缓存摘要不符：" + name)
            yield name, payload, nkp.TYPE_BINARY
        for row in models:
            # 8 字节标识 + 原模型摘要 + 顺序排列的各分块摘要，摘要均为 32 字节。
            recipe = bytearray(b"NK2GLB01" + bytes.fromhex(row["sha256"]))
            data = read(row)
            for part in model_parts(data):
                key = sha256(part).digest()
                recipe.extend(key)
                if key not in seen:
                    seen.add(key)
                    yield "mobile_parts/" + key.hex(), part, nkp.TYPE_BINARY
            yield row["path"], recipe, nkp.TYPE_BINARY

    cache.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=cache) as temp:
        staged = Path(temp) / "models.nkp"
        nkp.write(
            staged,
            {"pack": "art.mobile.models", "root": "", "kind": "art"},
            entries(),
        )
        staged.replace(target)
    print(f"NK2_MODELS glb={len(models)} bytes={target.stat().st_size}", flush=True)
    return target
