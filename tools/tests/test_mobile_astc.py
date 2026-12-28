"""验收：无（Wave M3 移动包 ASTC 缓存、压缩块及原模型校验的工具自检）"""

from hashlib import sha256
from importlib.util import find_spec
from io import BytesIO
import json
from pathlib import Path
import struct
import tempfile
import unittest

from unittest.mock import patch

from PIL import Image

from tools.art import export_check
from tools.export import mobile_art, mobile_astc
from tools.pack import nkp


def model(jpeg: bytes, name: str, complex_material: bool = False) -> bytes:
    material = {
        "name": name,
        "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}},
    }
    if complex_material:
        material["normalTexture"] = {"index": 0}
    doc = {
        "asset": {"version": "2.0"},
        "materials": [material],
        "textures": [{"source": 0}],
        "images": [{"bufferView": 0, "mimeType": "image/jpeg"}],
        "bufferViews": [{"buffer": 0, "byteLength": len(jpeg)}],
        "buffers": [{"byteLength": len(jpeg)}],
    }
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    binary = jpeg + bytes(-len(jpeg) % 4)
    return (
        struct.pack(
            "<4sIII4s", b"glTF", 2, 28 + len(text) + len(binary), len(text), b"JSON"
        )
        + text
        + struct.pack("<I4s", len(binary), b"BIN\0")
        + binary
    )


class MobileAstcTest(unittest.TestCase):
    def test_rejects_other_texture_slots(self) -> None:
        self.assertEqual(list(mobile_astc.albedos(model(b"test", "complex", True))), [])

    def test_unmatched_entry_rejected(self) -> None:
        with self.assertRaises(ValueError):
            mobile_astc.verify(Path("."), [], {"mobile_astc/unknown": b""})

    def test_allowlist(self) -> None:
        for path in (
            "shared/ui_hd2d/icons/a.png",
            "shared/ship_cards/lineart/a.png",
            "shared/fonts/a.png",
            "shared/duel/a.png",
            "hd2d/city/lisbon/port.png",
            "shared/story/../icon.png",
            "hd2d/sea/port/a.glb",
        ):
            self.assertFalse(mobile_astc.category(path))
        for name in ("hmap", "coast", "biome", "depth", "pg_0", "pw_0"):
            self.assertFalse(mobile_astc.category(f"hd2d/sea/{name}.png"))
        self.assertEqual(mobile_astc.category("hd2d/battle/coast/arid/a.png"), "coast")
        self.assertEqual(mobile_astc.category("hd2d/city/precincts/a.png"), "precincts")

    @unittest.skipUnless(find_spec("astc_encoder"), "需安装移动 ASTC 可选依赖")
    def test_cold_build_order_does_not_change_blocks(self) -> None:
        from concurrent.futures import ProcessPoolExecutor

        buf = BytesIO()
        pixels = bytes(i * 71 % 256 for i in range(128 * 128 * 3))
        Image.frombytes("RGB", (128, 128), pixels).save(buf, "PNG")
        raw = buf.getvalue()
        results = []
        with tempfile.TemporaryDirectory() as tmp:
            for first in (4, 8):
                cache = Path(tmp) / str(first)
                cache.mkdir()
                with ProcessPoolExecutor(
                    max_workers=1, initializer=mobile_astc._init_encoder
                ) as worker:
                    worker.submit(mobile_astc.cached, cache, raw, first, True).result()
                    results.append(
                        worker.submit(
                            mobile_astc.cached, cache, raw, 8, False
                        ).result()["sha256"]
                    )
        self.assertEqual(results[0], results[1])

    @unittest.skipUnless(find_spec("astc_encoder"), "需安装移动 ASTC 可选依赖")
    def test_npot_chain_header_and_colour(self) -> None:
        image = Image.new("RGB", (257, 255), (18, 78, 213))
        for block, mipmaps in ((4, True), (6, False), (8, False)):
            payload = mobile_astc.encode(image, block, mipmaps)
            self.assertEqual(payload[12:16], bytes([block, 9 if mipmaps else 1, 1, 0]))
            if mipmaps:
                self.assertEqual(len(payload), 88432 + 16)
            self.assertGreater(mobile_astc.check(image, payload, block, mipmaps), 40)
            for bad in (
                payload[:-1],
                b"!" + payload[1:],
                payload[:14] + bytes(2) + payload[16:],
            ):
                with self.assertRaises(ValueError):
                    mobile_astc.check(image, bad, block, mipmaps)
        self.assertEqual(mobile_astc.length(1920, 1080, 6), 921600)

    @unittest.skipUnless(find_spec("astc_encoder"), "需安装移动 ASTC 可选依赖")
    def test_key_integrity_and_quality_gate(self) -> None:
        buf = BytesIO()
        Image.new("RGB", (257, 257), (245, 40, 110)).save(buf, "PNG")
        raw = buf.getvalue()
        keys = {
            mobile_astc.cache_key(data, block, mip, quality)
            for data in (raw, raw + b"!")
            for block in (4, 6)
            for mip in (False, True)
            for quality in (60, 98)
        }
        self.assertEqual(len(keys), 16)
        with tempfile.TemporaryDirectory() as tmp:
            cache = Path(tmp)
            args = (cache, raw, 4, True)
            first = mobile_astc.cached(*args)
            self.assertFalse(first["hit"])
            with patch.object(mobile_astc, "encode", side_effect=AssertionError):
                self.assertTrue(mobile_astc.cached(*args)["hit"])
            (cache / (first["key"] + ".json")).write_bytes(b"broken")
            self.assertFalse(mobile_astc.cached(*args)["hit"])
            (cache / (first["key"] + ".astc")).write_bytes(b"broken")
            self.assertFalse(mobile_astc.cached(*args)["hit"])
        with patch.object(mobile_astc, "cached", return_value={"psnr": 37.99}):
            self.assertFalse(
                mobile_astc._convert((cache, raw, False, (8, 4)))["accepted"]
            )
        with patch.object(mobile_astc, "cached", return_value={"psnr": 39.99}):
            self.assertFalse(mobile_astc._convert((cache, raw, True, (4,)))["accepted"])

    @unittest.skipUnless(find_spec("astc_encoder"), "需安装移动 ASTC 可选依赖")
    def test_cache_roundtrip_and_integrity(self) -> None:
        source = BytesIO()
        Image.new("RGB", (1024, 1024), (35, 97, 165)).save(source, "JPEG")
        jpeg = source.getvalue()
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            art = root / "content/art"
            (art / "hd2d/city").mkdir(parents=True)
            (art / "hd2d/sea").mkdir(parents=True)
            rows = []
            for name in ["city/a.glb", "city/b.glb", "sea/c.glb"]:
                data = model(jpeg, name)
                (art / "hd2d" / name).write_bytes(data)
                rows.append(
                    {"path": "hd2d/" + name, "sha256": sha256(data).hexdigest()}
                )
            (art / "shared/facilities").mkdir(parents=True)
            extra = "shared/facilities/bank.png"
            Image.new("RGB", (288, 256), (52, 182, 225)).save(art / extra)
            png = (art / extra).read_bytes()
            rows.append({"path": extra, "sha256": sha256(png).hexdigest()})
            (art / "export_manifest.json").write_text(json.dumps({"files": rows}))

            cache = root / "models"
            plain = mobile_art.pack_models(root, cache, False)
            pilot = mobile_art.pack_models(root, cache)
            self.assertNotEqual(plain, pilot)
            self.assertEqual(pilot, mobile_art.pack_models(root, cache, True))
            self.assertFalse(
                any(k.startswith(mobile_astc.PREFIX) for k in nkp.Pack(plain).order)
            )
            pack = nkp.Pack(pilot)
            blocks = {
                k: pack.read(k) for k in pack.order if k.startswith(mobile_astc.PREFIX)
            }
            self.assertEqual(len(blocks), 3)
            self.assertEqual(blocks[mobile_astc.PREFIX + extra][12:14], bytes([8, 1]))
            self.assertEqual(len({pack.entries[k][2] for k in blocks}), 2)
            expanded, errors = export_check.expand_data_packs(
                {
                    export_check.MOBILE_MODELS: pack.data,
                    "content/art/" + extra: png,
                    export_check.DATA_PACKS: b'{"packs":[]}',
                }
            )
            self.assertEqual(errors, [])
            for row in rows:
                self.assertEqual(
                    expanded["content/art/" + row["path"]],
                    (art / row["path"]).read_bytes(),
                )
            mobile_astc.verify(root, rows, blocks)
            key = next(k for k in blocks if not k.endswith(".png"))
            blocks[key] = mobile_astc.encode(
                Image.new("RGB", (1024, 1024), "red"), 4, True
            )
            with self.assertRaises(ValueError):
                mobile_astc.verify(root, rows, blocks)
