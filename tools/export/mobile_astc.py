"""移动端导出副本专用。NK2ASTC1 存完整 LDR sRGB 块链，原图始终留包。"""

from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from hashlib import sha256
from io import BytesIO
import json
import math
import os
from pathlib import Path
import struct
import tempfile
import time

from PIL import Image, ImageChops, ImageStat

PREFIX = "mobile_astc/"
MAGIC = b"NK2ASTC1"
# 宽、高、方块边长、含基级的层数、sRGB 标记、保留位；后接从大到小的裸块。
HEADER = struct.Struct("<8sHHBBBB")
QUALITY = 60
VERSION = b"m3-astcenc-py-0.1.12-srgb-box-v1"
PAINTINGS = {
    "shared/facilities",
    "shared/story",
    "shared/endings",
    "shared/discoveries",
    "shared/ship_cards",
    "shared/ship_cards/v",
}


def category(path: str) -> str:
    """只准入美术清单中的指定目录，船卡线稿、像素图和海面数据不入选。"""
    p = Path(path)
    if ".." in p.parts or p.is_absolute():
        return ""
    if path.startswith("hd2d/city/") and p.suffix == ".glb":
        return "glb"
    if p.suffix != ".png":
        return ""
    if p.parent.as_posix() in PAINTINGS:
        return p.parts[1]
    if path.startswith("hd2d/battle/coast/"):
        return "coast"
    if p.parent.as_posix() in ("hd2d/city/precincts", "hd2d/city/districts"):
        return p.parent.name
    if path.startswith("hd2d/city/") and p.name == "ground.png":
        return "ground"
    return ""


def albedos(data: bytes):
    """只有所有贴图引用都是底色才允许替换。多材质按原 image 序号单独寻址。"""
    if data[:4] != b"glTF" or data[16:20] != b"JSON":
        raise ValueError("无效 GLB")
    end = 20 + struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:end])
    if doc.get("extensionsUsed"):
        return
    used = set()
    for material in doc.get("materials", []):
        pbr = material.get("pbrMetallicRoughness", {})
        if (
            any(k.endswith("Texture") for k in material)
            or "metallicRoughnessTexture" in pbr
        ):
            return
        if "baseColorTexture" in pbr:
            used.add(doc["textures"][pbr["baseColorTexture"]["index"]]["source"])
    for index in sorted(used):
        image = doc["images"][index]
        if (
            image["mimeType"] not in ("image/jpeg", "image/png")
            or "bufferView" not in image
        ):
            continue
        view = doc["bufferViews"][image["bufferView"]]
        start = end + 8 + view.get("byteOffset", 0)
        stop = start + view["byteLength"]
        if view["buffer"] or not end < start < stop <= len(data):
            raise ValueError("ASTC 底图范围无效")
        source = data[start:stop]
        with Image.open(BytesIO(source)) as im:
            if not (256 <= min(im.size) and max(im.size) <= 2048) or im.mode != "RGB":
                continue
        single = (
            len(doc["images"]) == len(doc["materials"]) == len(doc["textures"]) == 1
        )
        yield "" if single else "/" + str(index), source


@dataclass(frozen=True)
class Source:
    path: str
    key: str
    data: bytes
    mipmaps: bool


def sources(root: Path, rows: list[dict]):
    art = root / "content/art"
    for row in rows:
        path = row["path"]
        group = category(path)
        if not group:
            continue
        f = (art / path).resolve()
        if not f.is_relative_to(art):
            raise ValueError("ASTC 路径越界")
        data = f.read_bytes()
        if sha256(data).hexdigest() != row["sha256"]:
            raise ValueError("ASTC 原始摘要错误：" + path)
        if group == "glb":
            for suffix, image in albedos(data):
                yield Source(path, PREFIX + row["sha256"] + suffix, image, True)
        else:
            yield Source(
                path, PREFIX + path, data, group in ("precincts", "districts", "ground")
            )


def levels(size: tuple[int, int], mipmaps: bool):
    w, h = size
    while True:
        yield w, h
        if not mipmaps or max(w, h) == 1:
            break
        w, h = max(1, w // 2), max(1, h // 2)


def length(w: int, h: int, block: int) -> int:
    return ((w + block - 1) // block) * ((h + block - 1) // block) * 16


def header(size: tuple[int, int], block: int, mipmaps: bool) -> bytes:
    if block not in (4, 6, 8) or min(size) < 1 or max(size) > 8192:
        raise ValueError("ASTC 尺寸无效")
    return HEADER.pack(
        MAGIC, *size, block, max(size).bit_length() if mipmaps else 1, 1, 0
    )


def encode(
    image: Image.Image, block: int, mipmaps: bool, quality: int = QUALITY
) -> bytes:
    from astc_encoder import (
        ASTCConfig,
        ASTCContext,
        ASTCImage,
        ASTCProfile,
        ASTCSwizzle,
        ASTCType,
    )

    encoder = ASTCContext(
        ASTCConfig(ASTCProfile.LDR_SRGB, block, block, quality=quality), threads=1
    )
    result = bytearray(header(image.size, block, mipmaps))
    current = image.convert("RGBA")
    for size in levels(image.size, mipmaps):
        if current.size != size:
            current = current.resize(size, Image.Resampling.BOX)
        source = ASTCImage(ASTCType.U8, *size, data=current.tobytes())
        result.extend(encoder.compress(source, ASTCSwizzle()))
    return bytes(result)


def check(image: Image.Image, payload: bytes, block: int, mipmaps: bool) -> float:
    """按实际 sRGB 解码基级；透明铺装的覆盖度单独过同一门槛。"""
    from astc_encoder import (
        ASTCConfig,
        ASTCConfigFlags,
        ASTCContext,
        ASTCImage,
        ASTCProfile,
        ASTCSwizzle,
        ASTCType,
    )

    count = sum(length(*size, block) for size in levels(image.size, mipmaps))
    if payload[:16] != header(image.size, block, mipmaps) or len(payload) != 16 + count:
        raise ValueError("ASTC 文件头或长度不符")
    config = ASTCConfig(
        ASTCProfile.LDR_SRGB, block, block, flags=ASTCConfigFlags.DECOMPRESS_ONLY
    )
    output = ASTCImage(ASTCType.U8, *image.size)
    ASTCContext(config, threads=1).decompress(
        payload[16 : 16 + length(*image.size, block)], output, ASTCSwizzle()
    )
    decoded = Image.frombytes("RGBA", image.size, output.data)
    error = ImageStat.Stat(ImageChops.difference(image.convert("RGBA"), decoded))
    mse = max(sum(error.sum2[:3]) / 3, error.sum2[3]) / (image.width * image.height)
    return 10 * math.log10(65025 / max(mse, 1e-10))


def cache_key(data: bytes, block: int, mipmaps: bool, quality: int) -> str:
    return sha256(
        VERSION + bytes([block, mipmaps, quality]) + sha256(data).digest()
    ).hexdigest()


def cached(
    cache: Path, data: bytes, block: int, mipmaps: bool, quality: int = QUALITY
) -> dict:
    key = cache_key(data, block, mipmaps, quality)
    dest = cache / (key + ".astc")
    meta = cache / (key + ".json")
    if meta.is_file() and dest.is_file():
        try:
            info = json.loads(meta.read_bytes())
            if (
                info["key"] == key
                and info["block"] == block
                and info["mipmaps"] == mipmaps
                and math.isfinite(info["psnr"])
                and info["sha256"] == sha256(dest.read_bytes()).hexdigest()
            ):
                return dict(info, hit=True)
        except (KeyError, ValueError, TypeError):
            pass  # 中断或旧版元数据与损坏块一样重建。
    image = Image.open(BytesIO(data))
    payload = encode(image, block, mipmaps, quality)
    psnr = check(image, payload, block, mipmaps)
    info = dict(
        key=key,
        block=block,
        size=image.size,
        psnr=psnr,
        bytes=len(payload) - 16,
        sha256=sha256(payload).hexdigest(),
        mipmaps=mipmaps,
    )
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        for target, contents in ((dest, payload), (meta, json.dumps(info).encode())):
            stage = Path(tmp) / target.name
            stage.write_bytes(contents)
            stage.replace(target)
    return dict(info, hit=False)


def _init_encoder() -> None:
    # astc-encoder-py 0.1.12 NEON 的首个非纯色块会影响后续搜索结果。
    # 固定首块，避免任务排序、缓存命中或进程调度改变门槛附近图片的去留。
    pixels = bytes(i * 79 % 256 for i in range(24 * 24 * 3))
    encode(Image.frombytes("RGB", (24, 24), pixels), 8, False)


def _convert(job: tuple) -> dict:
    cache, data, mipmaps, blocks = job
    for block in blocks:
        info = cached(cache, data, block, mipmaps)
        if info["psnr"] >= (40 if mipmaps else 38):
            return dict(info, accepted=True)
    return dict(info, accepted=False)


def prepare(
    root: Path,
    rows: list[dict],
    cache: Path,
    painting_blocks: tuple[int, ...] | None = None,
) -> dict:
    """同源原图只交一份任务。引擎 4.7.2 的 Image 仅支持 4×4 / 8×8。"""
    start = time.monotonic()
    cache.mkdir(exist_ok=True, parents=True)
    jobs = {}
    refs = {}
    if painting_blocks is None:
        # 岸图仍从原图取行色，不能只替换 ArtResolver.resolve。离线比较仍可显式测各档。
        rows = [r for r in rows if category(r["path"]) != "coast"]
    for src in sources(root, rows):
        blocks = painting_blocks or (
            (8, 4) if category(src.path) == "facilities" else (8,)
        )
        if src.mipmaps:
            blocks = (4,)
        key = (sha256(src.data).digest(), src.mipmaps, blocks)
        jobs[key] = (cache, src.data, src.mipmaps, blocks)
        refs[src.key] = (key, src.path)
    results = {}
    with ProcessPoolExecutor(
        max_workers=min(6, os.cpu_count() or 1), initializer=_init_encoder
    ) as pool:
        for i, (key, info) in enumerate(
            zip(jobs, pool.map(_convert, jobs.values())), 1
        ):
            results[key] = info
            if i % 50 == 0:
                print(f"NK2_ASTC {i}/{len(jobs)}", flush=True)
    print(
        f"NK2_ASTC unique={len(jobs)} hits={sum(i['hit'] for i in results.values())} seconds={time.monotonic() - start:.3f}",
        flush=True,
    )
    return {name: dict(results[key], path=path) for name, (key, path) in refs.items()}


def select(result: dict) -> dict:
    """保留全部合格城内和设施图。低频画面只附 8×8，海战须从原图读取岸线像素。"""
    return {
        name: info
        for name, info in result.items()
        if info["accepted"]
        and (
            info["mipmaps"]
            or category(info["path"]) == "facilities"
            or (info["block"] == 8 and category(info["path"]) != "coast")
        )
    }


def verify(root: Path, rows: list[dict], blocks: dict[str, bytes]) -> None:
    """独立于编码缓存，按原清单复验包内块，拒绝未授权条目或画质不合格。"""
    remaining = set(blocks)
    checked = set()
    for src in sources(root, rows):
        if src.key not in remaining:
            continue
        remaining.remove(src.key)
        payload = blocks[src.key]
        pair = (sha256(src.data).digest(), sha256(payload).digest(), src.mipmaps)
        if pair in checked:
            continue
        checked.add(pair)
        if len(payload) < 16 or payload[12] not in ((4,) if src.mipmaps else (4, 8)):
            raise ValueError("ASTC 块尺寸不符：" + src.path)
        score = check(Image.open(BytesIO(src.data)), payload, payload[12], src.mipmaps)
        if score < (40 if src.mipmaps else 38):
            raise ValueError(f"ASTC 画质不合规：{src.path} {score:.3f} dB")
    if remaining:
        raise ValueError("ASTC 条目不在准入清单：" + min(remaining))
