"""检查 Godot 4.7 的 RSCC/Zstd 资源，清理海图区块内嵌的构建机自身路径。"""

from pathlib import Path
import re
import struct

CHUNKS = "content/art/hd2d/sea/chunks"
LOCAL = re.compile(rb"/(?:Volumes|Users|home)/|[A-Za-z]:[\\/]Users[\\/]")


def _codec():
    try:
        from compression import zstd
    except ImportError:
        import zstandard as zstd  # Python 3.11–3.13 的维护环境
    return zstd


def unpack(raw: bytes) -> tuple[list[bytes], list[bytes]]:
    magic, mode, block, length = struct.unpack_from("<4sIII", raw)
    if magic != b"RSCC" or mode != 2 or block != 4096 or raw[-4:] != magic:
        raise ValueError("海图资源格式不符，需检查路径后才能导出")
    count = length // block + 1
    sizes = struct.unpack_from(f"<{count}I", raw, 16)
    pos = 16 + count * 4
    compressed, decoded = [], []
    codec = _codec()
    for size in sizes:
        chunk = raw[pos : pos + size]
        compressed.append(chunk)
        decoded.append(codec.decompress(chunk))
        pos += size
    if pos != len(raw) - 4 or sum(map(len, decoded)) != length:
        raise ValueError("海图区块长度异常")
    return compressed, decoded


def clean(root: Path) -> int:
    changed = 0
    for path in sorted((root / CHUNKS).rglob("*.res")):
        raw = path.read_bytes()
        compressed, decoded = unpack(raw)
        data = b"".join(decoded)
        match = LOCAL.search(data)
        if not match:
            continue
        start = match.start()
        end = data.index(b"\0", start)
        rel = path.relative_to(root).as_posix().encode()
        length = struct.unpack_from("<I", data, start - 4)[0]
        if not data[start:end].endswith(b"/" + rel) or end - start + 1 != length:
            raise ValueError(f"区块内存在非自身路径，拒绝自动改写：{path.name}")
        # 字符串槽位以 NUL 结尾，用零填充剩余部分。所有偏移与网格字节保持原样。
        current = b"res://" + rel
        if len(current) >= length:
            raise ValueError("资源路径超出原槽位")
        data = data[:start] + current.ljust(length, b"\0") + data[end + 1 :]
        if LOCAL.search(data):
            raise ValueError(f"区块内另有本地路径：{path.name}")
        for i in range(start // 4096, end // 4096 + 1):
            compressed[i] = _codec().compress(data[i * 4096 : (i + 1) * 4096])
        sizes = struct.pack(f"<{len(compressed)}I", *map(len, compressed))
        result = raw[:16] + sizes + b"".join(compressed) + raw[-4:]
        if b"".join(unpack(result)[1]) != data:
            raise ValueError("区块压缩回读不一致")
        path.write_bytes(result)
        changed += 1
    return changed


def clean_ship_metadata(root: Path) -> int:
    """无损移除 Blender 写入船卡的 File 文本块，不重编码 PNG 图像。"""
    import hashlib

    count = 0
    cards = root / "content/art/shared/ship_cards"
    for path in cards.rglob("baochuan.png"):
        raw = path.read_bytes()
        chunks = [raw[:8]]
        pos = 8
        while pos < len(raw):
            size, kind = struct.unpack_from(">I4s", raw, pos)
            end = pos + size + 12
            if end > len(raw):
                raise ValueError(f"PNG 块截断：{path}")
            if kind != b"tEXt" or not raw[pos + 8 : end - 4].startswith(b"File\0"):
                chunks.append(raw[pos:end])
            pos = end
        clean = b"".join(chunks)
        if raw == clean:
            continue
        manifest = path.parent / "manifest.json"
        text = manifest.read_text(encoding="utf-8")
        previous = hashlib.sha256(raw).hexdigest()
        if text.count(previous) != 1:
            raise ValueError("船卡清单与源文件不匹配")
        manifest.write_text(
            text.replace(previous, hashlib.sha256(clean).hexdigest()), encoding="utf-8"
        )
        path.write_bytes(clean)
        count += 1
    return count
