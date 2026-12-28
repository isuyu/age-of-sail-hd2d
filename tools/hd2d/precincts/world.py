"""在样板之后运行。其余港口复用地区模组，按港口的实际门位重排。"""

from collections import defaultdict
import hashlib
import json
import sys
from layout import write_patches_file
from town import original, plan, REGIONS, PATCH_FILE, WORLD, ROOT

sys.path.insert(0, str(ROOT / "tools/hd2d/lisbon"))
import mesh
from landscape import distribute, paint

ART = mesh.ART
mesh.DEST = ART / "districts/model"
FRONT = ROOT / "content/hd2d/city_frontages.json"
INDEX = ART / "manifest.json"
HARBOR = "hd2d:city:harbor16:model:"
PILOT = "hd2d:city:precincts:model:"
PREFIX = "hd2d:city:districts:"
HEIGHT = {}


def facade(region, n, k, idx):
    if region in ("south_europe", "north_europe") and k == 3:
        return HARBOR + ("harbor_se" if region == "south_europe" else "harbor_ne")
    if region == "india" and n == 85 and k == 6:
        return HARBOR + "corner_india"
    choices = REGIONS[region][str(n)]
    if region == "china":
        return (
            PILOT
            + "quanzhou_"
            + {
                3: "docks",
                7: "guild",
                10: "temple",
                6: "guild",
                4: "market",
                2: "yard",
            }.get(k, "salon" if idx % 2 else "lacquer")
        )
    if region == "japan":
        return (
            PILOT
            + "sakai_"
            + {
                3: "wharf",
                7: "yashiki",
                10: "za",
                6: "za",
                4: "ichiba",
                1: "sake",
                0: "yado",
                2: "boat",
            }.get(k, "mise" if idx % 2 else "work")
        )
    if region.startswith("sea_"):
        return (
            PILOT
            + "melaka_"
            + {
                3: "jetty",
                7: "longhouse",
                10: "hall",
                6: "hall",
                4: "spice",
                1: "kopi",
                2: "slip",
            }.get(k, "hut" if idx % 2 else "longhouse")
        )
    if k == 10:
        monument = {
            "north_europe": "belfry",
            "south_europe": "igreja",
            "islamic": "masjid",
            "ottoman": "cami",
            "swahili": "masjid",
            "sahel": "sahel_hall",
            "americas_native": "caney",
            "africa_colonial": "igreja",
            "americas_colonial": "igreja",
        }
        if region in monument:
            return HARBOR + monument[region]
    if k == 7 and region == "south_europe":
        return PILOT + "sevilla_casa"
    if not choices:
        assert region == "islamic", region
        choices = (
            ["maghreb", "sun", "courtyard"]
            if n <= 22
            else ["cairo", "courtyard", "sun"]
        )
    if k == 7:
        return HARBOR + choices[0]
    return HARBOR + choices[(idx + n) % len(choices)]


def select_lot(region, kind, model, left, right, depth, sight, assets):
    """按实测街面选型。先保留设施身份，再量短侧、进深和门前视线。"""
    import math

    short = min(left, right)
    name = model.split(":")[-1]
    if short == 1:
        key = {
            "india": "india",
            "north_europe": "north_europe",
            "china": "china",
            "sea_native": "sea",
            "americas_outpost": "americas",
            "americas_native": "americas",
        }[region]
        return (
            PILOT if key in ("sea", "china") else HARBOR
        ) + "corner_" + key, right < left
    if kind == 3 and region in ("south_europe", "north_europe"):
        return HARBOR + (
            "harbor_se" if region == "south_europe" else "harbor_ne"
        ), False
    if name in ("mercado", "sevilla_posada"):
        return model, False

    def bounds(key):
        with (ART / assets[key]["file"]).open("rb") as f:
            f.seek(12)
            size = int.from_bytes(f.read(4), "little")
            f.read(4)
            return json.loads(f.read(size))["accessors"][0]

    box = bounds(model)
    x, y, z = box["min"]
    u, v, w = box["max"]
    slope = math.tan(math.radians(44))
    scale = min(
        (left - 0.025) / -x,
        (right - 0.025) / u,
        (depth - 0.04) / (w - z),
        (sight + (depth - 0.04) * slope) / (v - y + (w - z) * slope),
    )
    if short > 2 and scale >= 0.72 or name.startswith("changan_"):
        return model, False
    if name in ("belfry", "igreja", "chapel_compact"):
        key = "chapel"
    elif name in ("masjid", "cami", "masjid_compact"):
        key = "masjid"
    elif region.startswith("sea_"):
        key = "melaka"
    elif region.startswith("americas"):
        key = "caney" if name in ("caney", "taino", "caney_compact") else "factory"
    elif region in ("africa_native", "sahel"):
        key = "mudwall"
    else:
        key = {
            "north_europe": "north",
            "south_europe": "med",
            "china": "quanzhou",
            "japan": "sakai",
            "swahili": "swahili",
            "ottoman": "islamic",
            "islamic": "islamic",
            "india": "india",
            "africa_outpost": "factory",
            "africa_colonial": "factory",
        }[region]
    return (
        PILOT if key in ("melaka", "quanzhou", "sakai") else HARBOR
    ) + key + "_compact", False


def refit(rows):
    """读取 city_lots.gd 的实景清单。只换立面，保留地图补丁和地面配置。"""
    doc = json.loads(FRONT.read_text())
    assets = json.loads(INDEX.read_text())["assets"]
    groups = defaultdict(dict)
    for culture, n, x, z, u, v, axis, kind, model, sight in rows:
        if n == 100:
            region = {
                "americas": "americas_outpost",
                "africa": "africa_native",
                "southeast_asia": "sea_native",
            }.get(culture, culture)
        else:
            region = next(r for r, ports in doc["regions"].items() if str(n) in ports)
        selected = select_lot(
            region, kind, model, axis - x, u - axis, v - z, sight, assets
        )
        groups[region, str(n)][x, z, u, v] = selected
    for (region, port), lots in groups.items():
        cfg = doc["regions"][region][port]["models"]
        overrides = defaultdict(list)
        entries = []
        for e in cfg["entries"]:
            if e["fit"] != "street":
                entries.append(e)
                continue
            if "cells" not in e:
                entries.append(e)
                continue
            cells = defaultdict(list)
            for cell in e["cells"]:
                a, b = map(int, cell.split(","))
                chosen = next(
                    (
                        lots[rect]
                        for rect in lots
                        if rect[0] <= a < rect[2] and rect[1] <= b < rect[3]
                    ),
                    None,
                )
                if chosen is not None:
                    cells[chosen].append(cell)
            for (aid, mirrored), values in cells.items():
                row = dict(e, model=aid, cells=values)
                if aid != e["model"]:
                    row.pop("height", None)
                if mirrored:
                    row["mirror_x"] = True
                entries.append(row)
        for (x, z, u, v), choice in lots.items():
            if not any(
                x <= int(c.split(",")[0]) < u and z <= int(c.split(",")[1]) < v
                for e in entries
                for c in e.get("cells", [])
            ):
                overrides[choice].append(f"{x},{z}")
        extra = [
            dict(
                model=k,
                fit="street",
                cells=cells,
                kinds=["house"],
                ambient=0.82,
                **({"mirror_x": True} if mirror else {}),
            )
            for (k, mirror), cells in overrides.items()
        ]
        cfg["entries"] = extra + entries
        deps = [k for k in cfg["requires"] if ":model:" not in k]
        for row in cfg["entries"]:
            value = row["model"]
            deps.extend(value if isinstance(value, list) else [value])
        cfg["requires"] = list(dict.fromkeys(deps))
    FRONT.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")


def fill_rows(base, t):
    changed = t != base
    rows = []
    ends = {}
    for y in range(96):
        x = 0
        while x < 96:
            if not changed[y, x]:
                x += 1
                continue
            k = int(t[y, x])
            u = x + 1
            while u < 96 and changed[y, u] and t[y, u] == k:
                u += 1
            prev = ends.get((x, u, k))
            if prev and prev[1] + prev[3] == y:
                prev[3] += 1
            else:
                row = [x, y, u - x, 1, k]
                rows.append(row)
                ends[x, u, k] = row
            x = u
    return rows


def register(art, path, tag, **opts):
    key = PREFIX + tag
    art[key] = dict(
        id=key,
        file=path.relative_to(ART).as_posix(),
        sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
        region="districts",
        source=dict(file="tools/hd2d/precincts/world.py"),
        **opts,
    )
    return key


def make(region, n, assets, front):
    snap = plan(n)
    base, ds, raw, t, _, wet, lots, route = snap
    lane, taken, done, bounds = distribute(n, snap, region)
    name = region + "_" + str(n)
    size = mesh.export(name)
    resource = register(
        assets,
        mesh.DEST / (name + ".glb"),
        "model:" + name,
        kind="model",
        view="3d",
        footprint_m=[size[0], size[2]],
        door_x=0,
        processing="按树冠、棚顶、门前和道路净空逐件定位，分区域烘焙。",
    )
    path = ART / ("districts/" + name + ".png")
    paint(n, region, wet, lane, taken, done, path)
    tex = register(
        assets,
        path,
        "plan:" + name,
        kind="material",
        size=[1152, 1152],
        pixels_per_meter=12,
        seamless=False,
        processing="门与码头间按通行格连路，分离水岸和基座。",
    )
    old = front.setdefault(region, {}).get(str(n), {})
    spec = {
        k: v for k, v in old.items() if k in ("camera_zones", "castle", "north_margin")
    }
    entries = [
        q for q in old.get("models", {}).get("entries", []) if q["fit"] == "palace"
    ]
    spec.update(
        whole_plot=True,
        all=True,
        max_depth=24,
        min_width=3,
        street_split=False,
        keep=False,
        open_buildings=[],
        stilt_ports=[],
        planned_props=True,
        planted_site=bounds,
        pavement=dict(texture=tex, width=96, depth=96),
    )
    selected = defaultdict(list)
    for idx, (x, y, w, d, key) in enumerate(lots):
        aid = facade(region, n, key, idx)
        assert aid in assets, aid
        col, row = ds[key] if key >= 0 else (x, y)
        selected[aid].append(f"{col},{row}")
    if n == 100:
        # 同一底图的边屋分段会随地区样式不同，按实际落点覆盖剩余短户。
        for i, cell in enumerate(["36,41", "56,41", "58,55"]):
            selected[facade(region, n, -1, i)].append(cell)
    for aid, cells in selected.items():
        entry = dict(
            model=aid, fit="street", cells=cells, kinds=["house"], ambient=0.82
        )
        if aid in HEIGHT:
            entry["height"] = HEIGHT[aid]
        entries.append(entry)
    entries.append(
        dict(
            model=resource,
            fit="site",
            height=size[1],
            kinds=["site"],
            ambient=0.76,
            grade=[0.95, 1.06, 1.04],
        )
    )
    spec["models"] = dict(
        enabled=True, requires=[r["model"] for r in entries] + [tex], entries=entries
    )
    front[region][str(n)] = spec
    if n != 100:
        source = original(n)[1]
        return dict(
            decision=WORLD,
            note=name,
            map_id=n,
            tileset_id=raw["tileset_id"],
            fill=fill_rows(base, t),
            blocks=[],
            doors=[
                dict(building_id=k, **{"from": source[k]}, to=p) for k, p in ds.items()
            ],
        )


def _replace_world_patches(patch_file, patches):
    doc = json.loads(patch_file.read_text())
    kept = [p for p in doc["patches"] if p.get("decision") != WORLD]
    doc["patches"] = kept + patches
    assert [p for p in doc["patches"] if p.get("decision") != WORLD] == kept
    assert len([p for p in doc["patches"] if p.get("decision") == WORLD]) == len(
        patches
    )
    write_patches_file(patch_file, doc)


def build():
    missing = [p for p in (FRONT, INDEX, PATCH_FILE) if not p.is_file()]
    if missing:
        joined = ", ".join(str(p.relative_to(ROOT)) for p in missing)
        raise FileNotFoundError(
            f"缺少配套内容基线文件（需先合入 RC-457 定稿包）：{joined}"
        )
    front = json.loads(FRONT.read_text())
    art = json.loads(INDEX.read_text())
    for r in front["regions"].values():
        for spec in r.values():
            for e in spec.get("models", {}).get("entries", []):
                if (
                    e.get("fit") == "street"
                    and str(e["model"]).startswith(PILOT)
                    and "height" in e
                ):
                    HEIGHT[e["model"]] = e["height"]
    # 先校验底图和外立面素材键，再写出任何模型、贴图与补丁文件。
    for region, ids in REGIONS.items():
        for ident in ids:
            n = int(ident)
            _, _, _, _, _, _, lots, _ = plan(n)
            for idx, (_, _, _, _, key) in enumerate(lots):
                aid = facade(region, n, key, idx)
                if aid not in art["assets"]:
                    raise KeyError(f"城市清单缺少外立面素材 {aid}（{region}/{n}）")
    patches = []
    for region, ids in REGIONS.items():
        for ident in ids:
            patch = make(region, int(ident), art["assets"], front["regions"])
            if patch:
                patches.append(patch)
    _replace_world_patches(PATCH_FILE, patches)
    for path, body in [(FRONT, front), (INDEX, art)]:
        path.write_text(json.dumps(body, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--refit":
        with open(sys.argv[2], encoding="utf-8") as stream:
            refit(json.load(stream))
    else:
        build()
