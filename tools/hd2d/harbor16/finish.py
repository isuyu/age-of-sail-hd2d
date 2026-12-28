"""在 Blender 中生成无缝材质，按面法向铺 UV，按栋合并并打包。"""

import struct
import sys
import json
import os
from pathlib import Path

import numpy as np

repo = Path(__file__).resolve().parents[3]


def _geometry(path):
    """读入库的主体及独立窗面 GLB（Godot 坐标），不经过 Blender、材质重建或二次导出。"""

    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20 : 20 + length])
    binary = memoryview(data)[28 + length :]

    def view(index):
        part = doc["bufferViews"][index]
        start = part.get("byteOffset", 0)
        return binary[start : start + part["byteLength"]]

    def array(index):
        info = doc["accessors"][index]
        dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[info["componentType"]]
        raw = view(info["bufferView"])
        return np.frombuffer(raw, dtype, offset=info.get("byteOffset", 0)).reshape(
            info["count"], -1
        )

    panes = []
    body = None
    for primitive in doc["meshes"][0]["primitives"]:
        attrs = primitive["attributes"]
        points, normals = (array(attrs[k]) for k in ("POSITION", "NORMAL"))
        idx = array(primitive["indices"]).reshape(-1, 3)
        material = doc["materials"][primitive.get("material", 0)]
        if "mat_window" in material.get("name", ""):
            faces = points[idx[normals[idx, 2].mean(1) > 0.97]]
            panes.extend(faces[np.ptp(faces[:, :, 0], axis=1) > 0.025])
        else:
            body = (points, normals, idx)
    return (*body, panes)


def _openings(triangles):
    # 同一窗的拱顶和下框共用玻璃面，按投影合并相接的三角形。
    holes = []
    for tri in triangles:
        x, y, _ = tri.min(0)
        u, v, _ = tri.max(0)
        for box in holes.copy():
            a, b, c, d = box
            if x <= c + 0.002 and a <= u + 0.002 and y <= d + 0.002 and b <= v + 0.002:
                holes.remove(box)
                x, y, u, v = min(a, x), min(b, y), max(c, u), max(d, v)
        holes.append((x, y, u, v))
    return sorted(holes)


def _door_half(name):
    # 门洞及门框外沿。数值来自 build.portal、estate.portal 和各区街屋生成器。
    if name in ("mudwall", "norman", "tudor"):
        return 0.92
    if name in ("corner_india", "caney", "guinea", "taino"):
        return 0.70
    if name in ("igreja", "belfry", "cami", "masjid", "sevilla_santa"):
        return 1.23
    if name.startswith(
        ("sakai_", "changan_", "melaka_", "sevilla_", "quanzhou_")
    ) or name in ("loja", "oficios", "mercado", "estalagem"):
        return 1.16
    return 1.0


def _relief(points, z):
    """沿街朝镜头投影，保留会压住牌面的梁、柱、腰线和挑檐外缘。"""
    # 按厘米向外取整。相同水平范围和出挑量的面只保留最低一条遮挡线。
    depth = points[:, :, 2] - z
    sill = (points[:, :, 1] - depth).min(1)
    x = points[:, :, 0]
    spans = np.stack(
        [np.floor(x.min(1) * 20), np.ceil(x.max(1) * 20), np.ceil(depth.max(1) * 50)],
        axis=1,
    )
    keep = (spans[:, 2] > 2) & (sill < 3.9) & (points[:, :, 1].max(1) > 0.92)
    bars = []
    for (a, right, out), bottom in sorted(
        zip(spans[keep].astype(int), sill[keep]), key=lambda pair: pair[1]
    ):
        if any(i <= a and j >= right and k >= out for i, j, k, _ in bars):
            continue
        bars.append((a, right, out, bottom))
    return [
        [round(float(x), 3) for x in (a / 20, b / 20, r / 50, y)] for a, b, r, y in bars
    ]


def _measure(path):
    p, n, idx, panes = _geometry(path)
    name = path.stem
    # 取朝街实体墙面，排除侧墙、背窗和屋顶。墙前有台阶，不能把包围盒南沿当成墙。
    front = idx[n[idx, 2].mean(1) > 0.97]
    front = front[p[front, 2].max(1) > p[:, 2].max() - 3.5]
    tri = p[front]
    lo, hi = tri.min(1), tri.max(1)
    body = (lo[:, 1] < 1) & (hi[:, 1] > 1.8) & (lo[:, 0] < 0) & (hi[:, 0] > 0)
    wall = np.argmax((hi[:, 0] - lo[:, 0]) * body)
    left, right, eave, z = lo[wall, 0], hi[wall, 0], hi[wall, 1], hi[wall, 2]
    if panes:
        # 取低层窗后主墙，避开二层挑窗和塔楼。切洞后的共面砌体合并量取。
        z = (
            min(panes, key=lambda t: (float(t[:, 1].min()), -float(t[:, 2].max())))[
                0, 2
            ]
            + 0.05
        )
        level = np.abs(tri[:, :, 2].mean(1) - z)
        wall_face = tri[(level < 0.0002) & (np.ptp(tri[:, :, 2], axis=1) < 0.0001)]
        if not len(wall_face) or np.ptp(wall_face[:, :, 0]) < 1:
            wall_face = tri[level < 0.12]
        if len(wall_face):
            left, right = wall_face[:, :, 0].min(), wall_face[:, :, 0].max()
            eave = wall_face[:, :, 1].max()
    # 偏置塔楼、联排矮宅的低窗不在主门墙面。
    if name in ("belfry", "igreja"):
        left, right, eave, z = -3.075, 3.075, 6.35, 4.5
    elif name == "masjid":
        left, right, eave, z = -4, 4, 3.32, 3
    elif name in ("quanzhou_bank", "quanzhou_inn", "quanzhou_wines"):
        right = p[:, 0].max() - 0.30
        left, z = -right, -0.537
    if name == "alpendre":
        left, right, eave, z = -2.8, 2.8, 2.44, -0.4
    if name in ("guinea", "taino"):
        left, right, eave, z = -1.92, 1.92, 2.46, 2.385
    # 各生成器中低于主屋檐的前廊、板庇、遮阳篷与梁底。
    if name.startswith("sakai_") and name != "sakai_compact":
        eave, z = 2.355, -0.88
    elif name.startswith("changan_"):
        # 天井后进也有纸窗，门柱和挑牌取临街前进的梁底与墙线。
        z = -0.86
        panes = [t for t in panes if t[:, 2].max() > z - 0.2]
        left, right = p[:, 0].min() + 0.21, p[:, 0].max() - 0.21
        eave -= 0.46
    elif name.startswith("quanzhou_") and name != "quanzhou_compact":
        eave = {"docks": 2.87, "guild": 2.64, "temple": 2.64}.get(name[9:], 2.31)
    elif name.startswith("melaka_"):
        eave = 2.86 if name[7:] in ("longhouse", "spice", "jetty") else eave - 0.23
    elif name in ("sun", "malabar", "factory"):
        eave = 2.48
    elif name in ("weigh", "loire", "catalan"):
        # market 的临街拱廊比主屋顶低，取 gallery 压顶底面。
        eave = 2.83 - 0.12
    elif name == "cami":
        eave = 3.36 - 0.12
    elif name == "ribeira":
        eave = 3.12 - 0.12
    elif name == "corner_india":
        eave = 3.06
    elif name in ("norman", "tudor"):
        eave = 5.095
    elif name == "harbor_se":
        eave = 3.415
    elif name == "cochin":
        eave = 2.68
    elif name in ("caney", "mudwall", "shed"):
        eave = 2.58
    elif name in (
        "sevilla_mercado",
        "sevilla_botica",
        "sevilla_posada",
        "sevilla_gremio",
    ):
        eave = 2.36
    elif name == "mercado":
        eave = 4.0
    windows = _openings(panes)
    if name in ("belfry", "igreja"):
        # church 的玫瑰窗是独立蓝色圆盘，不在玻璃图集块内。
        windows.append((-0.96, 4.28, 0.96, 6.2))
        windows.sort()
    return dict(
        width=round(float(np.ptp(p[:, 0])), 5),
        wall=[round(float(t), 4) for t in (left, right, z)],
        door_half=_door_half(name),
        relief=_relief(p[idx], z),
        **({"colonnade": True} if name == "corner_india" else {}),
        eave_h=round(float(eave), 4),
        windows=[[round(float(v), 4) for v in box] for box in windows],
    )


def extract():
    root = repo / "content/art/hd2d/city"
    assets = json.loads((root / "manifest.json").read_text())["assets"]
    lines = []
    for key, row in sorted(assets.items()):
        path = root / row["file"]
        if (
            path.suffix != ".glb"
            or path.stem.endswith("_street")
            or path.stem == "jardins"
        ):
            continue
        if row["region"] not in ("harbor16", "precincts", "lisbon"):
            continue
        lines.append(f'  "{key}": ' + json.dumps(_measure(path)))
    target = repo / "content/hd2d/city_model_metrics.json"
    text = "{\n" + ",\n".join(lines) + "\n}\n"
    if "--check" in sys.argv:
        if target.read_text(encoding="utf-8") != text:
            raise ValueError("街屋几何元数据已过期")
    else:
        target.write_text(text, encoding="utf-8")


# python tools/hd2d/harbor16/finish.py --metrics 只读已提交模型，绝不启动烘焙。
if "--metrics" in sys.argv:
    extract()
    sys.exit(0)

import bpy as b  # noqa: E402
from mathutils import Vector  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from wood_grain import grain  # noqa: E402

WOOD = {"oak", "timber", "cedar", "boards", "bamboo"}

_out = Path(os.environ.get("BAKE16_DIR", "build/bake16"))
root = _out if _out.is_absolute() else repo / _out
os.chdir(root)
b.ops.wm.read_factory_settings(use_empty=True)
scene = b.context.scene
pal = json.load(open("source/palette.json"))
N = 256
Y, X = np.mgrid[0:N, 0:N] / N
rng = np.random.default_rng(517)


def noise(x, y):
    return np.repeat(np.repeat(rng.normal(size=(y, x)), N // y, 0), N // x, 1)


def frac(x):
    return x % 1


def field(m):
    f = (
        noise(256, 256) * 0.035
        + noise(64, 64) * 0.021
        + noise(16, 16) * 0.025
        + noise(8, 8) * 0.023
        + noise(4, 4) * 0.018
    )
    if m in ["brick", "red", "ashlar", "sand", "rock"]:
        brick = m in ["brick", "red"]
        n = 16 if brick else 8
        y = Y * n
        x = X * (6 if brick else 4) + np.floor(y) * 0.5
        f += rng.normal(size=(n, 8))[np.int32(y), np.int32(x) % 8] * 0.09
        f += np.where(
            (frac(y) < 0.083) | (frac(x) < 0.035), 0.39 if brick else -0.21, 0
        ) + np.where((frac(y) > 0.91) | (frac(x) > 0.963), -0.12, 0)
    elif m in ["tile", "rouge", "terra", "slate", "lead", "copper"]:
        clay = m in ["tile", "rouge", "terra"]
        n = 12 if clay else 9
        y = Y * n
        x = X * (16 if clay else 12) + (0 if clay else np.floor(y) * 0.5)
        f += rng.normal(size=(n, 16))[np.int32(y), np.int32(x) % 16] * 0.079
        f += np.where(frac(y) < 0.10, -0.32, np.where(frac(y) < 0.20, 0.17, 0))
        f += (
            0.178 * np.cos(x * 2 * np.pi) + 0.07 * np.sin(x * 4 * np.pi)
            if clay
            else np.where(frac(x) < 0.067, -0.22, 0)
        )
    elif m in WOOD:
        f = grain()
    elif m == "straw":
        f += noise(128, 4) * 0.074 + noise(64, 1) * 0.055
        f -= 0.24 * np.exp(-frac(Y * 6) * 7)
    elif m in ["light", "pane", "flag", "iron", "gold"]:
        f *= 0.34
    else:
        f += noise(32, 32) * 0.018 + noise(2, 2) * 0.02
    c = np.array(list(bytes.fromhex(pal[m]))) / 255
    rgb = np.clip(c[None, None, :] * (1 + f[:, :, None]), 0, 1)
    return rgb


fields = {k: field(k) for k in pal}


def atlas(k, materials):
    # 每种材质占一块，边缘留采样带。长墙和大屋面在块内重复铺设。
    pixels = np.empty((1024, 1024, 4), np.float32)
    pixels[:] = [0.54, 0.46, 0.37, 1]
    for j, m in enumerate(materials):
        u, v = (j % 4) * 256, (j // 4) * 256
        field = fields[m]
        if m not in WOOD:
            field = np.tile(field.reshape(128, 2, 128, 2, 3).mean((1, 3)), (2, 2, 1))
        pixels[v : v + 256, u : u + 256, :3] = field
    mat = mapped(k, pixels, 0.84)
    mat["wood_tiles"] = [i for i, name in enumerate(materials) if name in WOOD]
    return mat


def glass_texture():
    # 玻璃上端映天光，中间可见两道斜向倒影，室内暗部由暖褐渐入深青。
    sky = np.clip((Y - 0.29) * 1.54, 0, 1)[:, :, None]
    interior = (1 - Y[:, :, None]) * [0.39, 0.246, 0.156] + Y[:, :, None] * [
        0.04,
        0.27,
        0.32,
    ]
    rgb = interior * (1 - sky) + sky * [0.48, 0.67, 0.81]
    diagonal = Y - X * 0.39 + 0.009 * np.sin(X * 14)
    glint = 0.20 * np.exp(-(((diagonal - 0.45) / 0.072) ** 2)) + 0.095 * np.exp(
        -(((diagonal - 0.33) / 0.017) ** 2)
    )
    rgb += glint[:, :, None] * [0.76, 0.92, 1.0]
    # 下方室内物件的暗影和靠窗一侧的木色反光。
    objects = np.clip(
        0.5 + (0.19 + 0.07 * np.sin(13 * X) + 0.04 * np.cos(23 * X) - Y) * 9, 0, 1
    )
    rgb *= 1.0 - 0.24 * objects[:, :, None]
    rgb += (0.09 * np.exp(-(((X - 0.18) / 0.065) ** 2)) * (1 - Y))[:, :, None] * [
        1.0,
        0.65,
        0.32,
    ]
    edge = np.minimum.reduce([X, 1 - X, Y, 1 - Y])
    ao = (1 - 0.67 * np.exp(-edge * 17)) * (1 - 0.38 * np.exp((Y - 1) * 9))
    pixels = np.ones((N, N, 4), np.float32)
    pixels[:, :, :3] = np.clip(rgb * ao[:, :, None], 0, 1)
    return mapped("mat_window", pixels, 0.24)


def mapped(k, pixels, roughness):
    im = b.data.images.new(k, pixels.shape[1], pixels.shape[0], alpha=False)
    im.pixels.foreach_set(pixels.ravel())
    im.update()
    im.filepath_raw = str(root / "work" / ("map_" + k + ".png"))
    im.file_format = "PNG"
    im.save()
    im.pack()
    mat = b.data.materials.new(k if k == "mat_window" else "port_" + k)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = im
    node.location = (-460, 250)
    bs = mat.node_tree.nodes.get("Principled BSDF")
    mat.node_tree.links.new(node.outputs[0], bs.inputs[0])
    bs.inputs["Roughness"].default_value = roughness
    return mat


window = glass_texture()
stats = {}
for i, k in enumerate(json.load(open("source/catalog.json"))):
    b.ops.object.select_all(action="DESELECT")
    b.ops.import_scene.gltf(filepath=str(root / "work" / (k + ".glb")))
    objs = [o for o in b.context.selected_objects if o.type == "MESH"]

    # 临街最低一排优先编号。整块玻璃（含拱顶、背面和边缘）共享一个 UV2.x。
    def order(o):
        xyz = np.array([o.matrix_world @ v.co for v in o.data.vertices])
        return (
            np.ptp(xyz[:, 1]) > np.ptp(xyz[:, 0]),
            round(float(xyz[:, 2].min()), 2),
            float(xyz[:, 0].mean()),
            float(xyz[:, 1].mean()),
        )

    lights = sorted(
        (o for o in objs if o.active_material.name.split(".")[0] == "glass"), key=order
    )
    for o in objs:
        if o.data.users > 1:
            o.data = o.data.copy()
        # 合批前逐窗展开 UV，避免每个三角形各自重复整扇倒影。
        if o.active_material.name.split(".")[0] == "glass":
            uv = o.data.uv_layers.new(name="UVMap")
            xyz = np.array([o.matrix_world @ v.co for v in o.data.vertices])
            points = xyz[:, [int(np.ptp(xyz[:, 1]) > np.ptp(xyz[:, 0])), 2]]
            coords = (points - points.min(0)) / np.ptp(points, axis=0)
            ids = o.data.uv_layers.new(name="WindowID")
            for loop in o.data.loops:
                ids.data[loop.index].uv = (lights.index(o) + 1, 0)
                uv.data[loop.index].uv = coords[loop.vertex_index]

    b.context.view_layer.objects.active = objs[0]
    b.ops.object.join()
    obj = b.context.object
    obj.name = k
    b.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh = obj.data
    materials = [m.name.split(".")[0] for m in mesh.materials]
    tiles = [m for m in materials if m != "glass"]
    assert len(tiles) <= 16, (k, tiles)
    mat = atlas(k, tiles)
    uv = mesh.uv_layers.get("UVMap") or mesh.uv_layers.new(name="UVMap")
    panes = []
    pos = [v.co for v in mesh.vertices]
    for p in mesh.polygons:
        if materials[p.material_index] == "glass":
            panes.append(p.index)
            continue
        n = p.normal
        if abs(n.z) > 0.998:
            u, v = Vector((1, 0, 0)), Vector((0, 1, 0))
        else:
            u = Vector((0, 0, 1)).cross(n).normalized()
            v = n.cross(u)
        j = tiles.index(materials[p.material_index])
        pts = np.array(
            [
                (
                    pos[mesh.loops[li].vertex_index].dot(u),
                    pos[mesh.loops[li].vertex_index].dot(v),
                )
                for li in p.loop_indices
            ]
        )
        # 共面的三角形以投影矩形为基准，前后两个三角形的贴图连续。
        low = pts.min(axis=0)
        high = pts.max(axis=0)
        center = (low + high) * 0.5
        offset = np.clip(
            (center / 3.4 + 0.5) % 1 - 0.5,
            -np.maximum(0, 0.92 - (high - low) / 6.8),
            np.maximum(0, 0.92 - (high - low) / 6.8),
        )
        uvcoords = (
            (pts - center) / np.maximum(3.4, (high - low) / 1.84) + offset + 1
        ) / 8 + np.array([j % 4, j // 4]) / 4
        for li, coords in zip(p.loop_indices, uvcoords):
            uv.data[li].uv = coords
    mesh.materials.clear()
    mesh.materials.append(mat)
    for p in mesh.polygons:
        p.material_index = 0
    if panes:
        mesh.materials.append(window)
        for index in panes:
            mesh.polygons[index].material_index = 1
    stats[k] = [
        sum(len(p.vertices) - 2 for p in mesh.polygons),
        len(mesh.materials),
        [round(a, 2) for a in obj.dimensions],
    ]
    b.ops.export_scene.gltf(
        filepath=str(root / "models" / (k + ".glb")),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_extras=True,
        export_image_format="JPEG",
        export_jpeg_quality=86,
    )
    obj.location = ((i % 6) * 28, -(i // 6) * 26, 0)
    for ma in list(b.data.materials):
        if ma.users == 0 and ma != window and not ma.name.startswith("port_"):
            b.data.materials.remove(ma)
    print("MODEL", k, stats[k], flush=True)
json.dump(stats, open("source/stats.json", "w"))
b.ops.wm.save_as_mainfile(filepath=str(root / "ports.blend"), compress=True)
