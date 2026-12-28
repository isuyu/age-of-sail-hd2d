"""验收：无（Item 151，独立复算入库街屋的面、玻璃、屋角与预热引用）。"""

from collections import Counter
from functools import cache
import io
import os
import json
import struct
import subprocess
import sys

import numpy as np
import pytest
from PIL import Image

from tools.hd2d import build_desc_index

DESC = build_desc_index.ROOT
MODELS = DESC.parent / "art/hd2d/city/harbor16/model"
PREFIX = "hd2d:city:harbor16:model:"
# 主墙左右、向街深度、正面窗数。都铎挑窗有独立的第二条墙线。
WALLS = {
    "harbor_se": (-2.19, 2.19, [1.82], 2),
    "corner_india": (-0.88, 4.85, [2.08], 2),
    "mudwall": (-2.825, 2.825, [2.50], 2),
    "norman": (-2.725, 2.725, [2.79], 6),
    "tudor": (-2.725, 2.725, [2.79, 3.41], 8),
}
CITY = MODELS.parents[1]
METRICS = json.loads((DESC / "city_model_metrics.json").read_text())


@cache
def landmarks():
    # 从源模型量取门框、檐口、屋脊与墙面，与实际出库三角形逐一比对。
    tool = DESC.parents[1] / "tools/hd2d/harbor16/build.py"
    return json.loads(
        subprocess.check_output(
            [sys.executable, str(tool), "--measure"],
            env={**os.environ, "BAKE16_MODELS": ""},
        )
    )


def test_recompute_metrics_and_references():
    if (MODELS / "mudwall.glb").read_bytes().startswith(b"version https://git-lfs"):
        pytest.skip("需要已签出实物的城市 GLB")
    tool = DESC.parents[1] / "tools/hd2d/harbor16/finish.py"
    subprocess.run([sys.executable, str(tool), "--metrics", "--check"], check=True)
    assert build_desc_index.build() == json.loads(build_desc_index.INDEX.read_text())
    prewarm = json.loads((DESC / "city_prewarm.json").read_text())["models"]
    metrics = json.loads((DESC / "city_model_metrics.json").read_text())
    for group in json.loads((DESC / "city_frontages.json").read_text())[
        "regions"
    ].values():
        for key, spec in group.items():
            for entry in spec["models"]["entries"]:
                if entry["fit"] == "street":
                    ids = entry["model"]
                    for name in [ids] if isinstance(ids, str) else ids:
                        assert name in metrics
                        assert name.split(":")[2] in ("harbor16", "lisbon", "precincts")
                        # 预热清单按实景记录。候选数组中没抽到的备用件不一定出现。
                        if "cells" in entry:
                            assert name in prewarm[key]


def check_roof(tri, x, z, y, w, d, h, r):
    # 六个锚点必须构成同一闭合体，避免仅装饰斜脊接触屋角而坡面本身缺一块。
    points = [(x + i * w, y, z + j * d) for i in (-1, 1) for j in (-1, 1)]
    points.extend([(x - r, h, z), (x + r, h, z)])
    match = np.linalg.norm(tri[:, :, None, :] - np.array(points), axis=3) < 0.0001
    faces = match[match.any(2).all(1)].argmax(2)
    assert len(faces) == 8
    assert set(faces.flat) == set(range(6))
    edges = Counter(
        tuple(sorted(e)) for a, b, c in faces for e in ((a, b), (b, c), (c, a))
    )
    assert set(edges.values()) == {2}


def check_harbor(name, body, windows):
    spec = landmarks()[name]
    for roof in spec["roofs"]:
        check_roof(body, *roof)
    if name in ("caney", "guinea", "mudwall", "taino"):
        assert len(spec["doors"]) == 1
    for z, w in spec["doors"]:
        # 拼板前面须在门墙内 8 cm，左右门扇各五块，并覆盖门洞下半部。
        boards = body[np.max(abs(body[:, :, 2] - (z - 0.0805)), axis=1) < 0.0001]
        boards = boards[
            (np.ptp(boards[:, :, 1], axis=1) > 1.4)
            & (np.abs(boards[:, :, 0]).max(1) < w / 2)
        ]
        assert len(np.unique(boards[:, :, 0])) == 20
    assert len(spec["windows"]) == len(windows)
    for x, y, z, w, h, side in spec["windows"]:
        # 原生非对称轮廓也按每扇窗各自的局部墙面量取。
        if side:
            a, b = sorted((x - side * 0.05, x - side * 0.07))
            expected = [[a, y, z - w / 2], [b, y + h, z + w / 2]]
        else:
            expected = [[x - w / 2, y, z - 0.07], [x + w / 2, y + h, z - 0.05]]
            for left, r, bottom in spec["awnings"]:
                if y < bottom and x + w / 2 > left and x - w / 2 < r:
                    assert y + h + 0.08 <= bottom
        assert sum(np.allclose(box, expected, atol=0.0001) for box in windows) == 1, (
            expected
        )


def check_wood(doc, view, region):
    # 直接量成品 JPEG。板缝的列位置应整高稳定，板内不应有强烈横向拍频。
    surface = doc["meshes"][0]["primitives"][0]
    mat = doc["materials"][surface["material"]]
    tex = mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]
    image = doc["textures"][tex]["source"]
    atlas = np.asarray(
        Image.open(io.BytesIO(view(doc["images"][image]["bufferView"]))).convert("L"),
        dtype=float,
    )
    if region == "harbor16":
        # Blender 图集从底行起排，JPEG 解码从顶行起排。
        tiles = [(i % 4, 3 - i // 4) for i in mat["extras"]["wood_tiles"]]
    else:
        tiles = [(0, 1), (1, 1)]  # timber、oak
    assert tiles
    for col, row in tiles:
        tile = atlas[row * 256 : (row + 1) * 256, col * 256 : (col + 1) * 256]
        blocks = tile.reshape(16, 16, 8, 32).mean(1)
        reference = blocks[:, :, 4:-4].mean(2)
        seams = blocks[:, :, [0, 31]].mean(2)
        assert np.mean(seams < reference * 0.90) > 0.95
        # 去掉真实板缝与各板常数色差，量板内横向高频能量和竖向跳变。
        inner = tile.reshape(256, 8, 32)[:, :, 3:-3]
        assert np.diff(inner, axis=2).std() < 0.055 * tile.mean()
        assert np.diff(inner, axis=0).std() < 0.035 * tile.mean()


@pytest.mark.parametrize("key", sorted(METRICS))
def test_street_geometry(key):
    _, _, region, _, name = key.split(":")
    data = (CITY / region / "model" / f"{name}.glb").read_bytes()
    if data.startswith(b"version https://git-lfs"):
        pytest.skip("需要已签出实物的城市 GLB")
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20 : 20 + length])

    def view(index):
        v = doc["bufferViews"][index]
        start = length + 28 + v.get("byteOffset", 0)
        return memoryview(data)[start : start + v["byteLength"]]

    def array(index):
        a = doc["accessors"][index]
        dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
        return np.frombuffer(
            view(a["bufferView"]), dtype, offset=a.get("byteOffset", 0)
        ).reshape(a["count"], -1)

    surfaces = doc["meshes"][0]["primitives"]
    for surface in surfaces:
        idx = array(surface["indices"]).reshape(-1, 3)
        tri = array(surface["attributes"]["POSITION"])[idx].astype(float)
        normal = array(surface["attributes"]["NORMAL"])[idx].mean(1)
        cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        assert ((normal * cross).sum(1) > 0).all()
    if name == "alpendre":
        assert len(surfaces) == 1  # 四面敞开的棚架
        return
    check_wood(doc, view, region)
    body, glass = surfaces
    mat = doc["materials"][glass["material"]]
    assert mat["name"] == "mat_window"
    assert not any(mat.get("emissiveFactor", []))
    pbr = mat["pbrMetallicRoughness"]
    assert pbr["roughnessFactor"] <= 0.28
    image = doc["textures"][pbr["baseColorTexture"]["index"]]["source"]
    rgb = np.asarray(
        Image.open(io.BytesIO(view(doc["images"][image]["bufferView"]))).convert("RGB")
    )
    assert rgb.std() > 10 and rgb[:, :, 2].mean() > rgb[:, :, 0].mean() * 0.45
    ids = array(glass["attributes"]["TEXCOORD_1"])[:, 0]
    assert np.all(np.ptp(ids[idx], axis=1) == 0)
    assert np.array_equal(np.unique(ids), np.arange(1, ids.max() + 1))
    points = array(glass["attributes"]["POSITION"])
    masonry = array(body["attributes"]["POSITION"])
    windows = []
    for i in np.unique(ids):
        pane = points[ids == i]
        low, high = pane.min(0), pane.max(0)
        windows.append([low, high])
        if region != "harbor16":
            # 洞壁两侧框木内边比玻璃前出 0.067 + 0.05 m。
            for x in (low[0] + 0.001, high[0] - 0.001):
                assert np.any(
                    np.all(
                        np.isclose(masonry, [x, low[1], high[2] + 0.117], atol=0.0001),
                        axis=1,
                    )
                )
            if name in ("melaka_longhouse", "melaka_spice", "melaka_jetty"):
                assert high[0] <= -1.10 or low[0] >= 1.10
    if name.startswith("corner_"):
        # 量实际墙面，排除出檐。窄侧门框和墙角之间须看得到独立墙垛。
        wall = METRICS[key]["wall"]
        front = masonry[np.isclose(masonry[:, 2], wall[2], atol=0.001)]
        assert front[:, 0].min() <= -0.875
    if region == "harbor16":
        triangles = masonry[array(body["indices"]).reshape(-1, 3)]
        check_harbor(name, triangles, windows)
        if name == "sahel":
            # 扶壁不能穿过门楣遮住门板中缝。避开两侧拉手和脚下石阶。
            piers = triangles[
                (triangles[:, :, 2].min(1) > 3.33)
                & (triangles[:, :, 1].min(1) < 2.3)
                & (triangles[:, :, 1].max(1) > 0.4)
            ]
            assert not np.any((piers[:, :, 0].min(1) < 0) & (piers[:, :, 0].max(1) > 0))
    if name in WALLS:
        left, right, fronts, count = WALLS[name]
        assert METRICS[key]["wall"] == [left, right, fronts[0]]
        assert len(METRICS[key]["windows"]) == count
        assert points[:, 0].min() == pytest.approx(left + 0.05, abs=0.0001)
        assert points[:, 0].max() == pytest.approx(right - 0.05, abs=0.0001)
        front = tri[(normal[:, 2] > 0.99) & (np.ptp(tri[:, :, 0], axis=1) > 0.025)]
        assert set(np.round(front[:, :, 2].flatten() + 0.05, 4)) == set(fronts)
