"""在临时项目中准备移动纹理并导出 Android APK 或 iOS Xcode 工程。"""

import argparse
import json
import mmap
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build/mobile-out"
TEMPLATES = (
    Path.home() / "Library/Application Support/Godot/export_templates"
    if sys.platform == "darwin"
    else Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share"))
    / "godot/export_templates"
)
NAME = "NewKoukai2"

sys.path.insert(0, str(ROOT))
from tools.export_game import run_godot  # noqa: E402
from tools.art import export_check  # noqa: E402
from tools.export import mobile_art  # noqa: E402
from tools.pack import nkp  # noqa: E402
from tools.ci.smoke_export import smoke  # noqa: E402


def output_dir(value: Path) -> Path:
    out = value.expanduser().resolve()
    if (
        out == ROOT
        or ROOT.is_relative_to(out)
        or (out.is_relative_to(ROOT) and not out.is_relative_to(ROOT / "build"))
    ):
        raise ValueError("请将输出放在项目 build/ 下或独立目录，避免临时副本递归")
    return out


def prepare_environment(out: Path, preset: str) -> Path:
    if sys.platform != "darwin" and (
        preset == "iOS" or not sys.platform.startswith("linux")
    ):
        raise ValueError("请在 macOS 构建 iOS，在 macOS 或 Linux 构建 Android")
    for folder in ("tmp", "gradle", "android-home", "DerivedData"):
        (out / folder).mkdir(parents=True, exist_ok=True)
    (out / ".gdignore").touch()
    os.environ["TMPDIR"] = str(out / "tmp")
    if preset == "Android":
        os.environ.update(
            GRADLE_USER_HOME=str(out / "gradle"),
            ANDROID_USER_HOME=str(out / "android-home"),
        )
        if not os.environ.get("JAVA_HOME") and sys.platform == "darwin":
            os.environ["JAVA_HOME"] = subprocess.check_output(
                ["/usr/libexec/java_home", "-v", "17"], text=True
            ).strip()
        for key, tool in (
            ("ANDROID_HOME", "platform-tools/adb"),
            ("JAVA_HOME", "bin/java"),
        ):
            if not os.environ.get(key) or not (Path(os.environ[key]) / tool).is_file():
                raise ValueError(f"请设置 {key}，缺少 {tool}")
    exe = shutil.which(os.environ.get("GODOT", "godot"))
    if not exe:
        raise ValueError("请将 Godot 加入 PATH 或设置 GODOT 为可执行文件路径")
    godot = Path(exe).resolve()
    version = subprocess.check_output([godot, "--version"], text=True)
    if not version.startswith("4.7.2.stable.official."):
        raise ValueError("需要官方 Godot 4.7.2")
    return godot


def configure_ios(presets: Path) -> None:
    team = os.environ.get("APPLE_TEAM_ID", "")
    bundle = os.environ.get("APPLE_BUNDLE_ID", "")
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("请设置 APPLE_TEAM_ID")
    if not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle):
        raise ValueError("APPLE_BUNDLE_ID 格式无效")
    head, sep, ios = presets.read_text().partition("[preset.3.options]")
    if not sep or 'application/app_store_team_id=""' not in ios:
        raise ValueError("iOS 预设缺失或已写入签名团队")
    ios = ios.replace('app_store_team_id=""', f'app_store_team_id="{team}"')
    ios = re.sub(
        r'application/bundle_identifier="[^"]*"',
        f'application/bundle_identifier="{bundle}"',
        ios,
    )
    presets.write_text(head + sep + ios)


def stage_project(project: Path, preset: str) -> None:
    # 只复制导出需要的内容，不复制签名缓存和工作树历史。
    files = [
        "project.godot",
        "export_presets.cfg",
        "THIRD_PARTY_LICENSES.txt",
        "THIRD_PARTY_NOTICES.md",
        "addons",
        "content",
        "data",
        "game",
        "core",
        "tools",
    ]
    for name in files:
        source = ROOT / name
        if source.is_dir():
            shutil.copytree(source, project / name)
        else:
            shutil.copy2(source, project / name)
    cache = ROOT / ".godot/imported"
    if cache.is_dir():
        (project / ".godot").mkdir()
        shutil.copytree(cache, project / ".godot/imported")
    if preset == "iOS":
        configure_ios(project / "export_presets.cfg")
    else:
        # NKP 本身已分条压缩。禁止 APK 再压一次，否则随机读取会反复解压整个模型包。
        build = project / "android/build"
        build.mkdir(parents=True)
        template = TEMPLATES / "4.7.2.stable/android_source.zip"
        subprocess.run(["unzip", "-q", template, "-d", build], check=True)
        (build / ".gdignore").touch()
        (build.parent / ".build_version").write_text("4.7.2.stable\n")
        with (build / "build.gradle").open("a") as config:
            config.write('\nandroid { androidResources { noCompress += ["nkp"] } }\n')


def export(
    out: Path, preset: str, release: bool, lossless: bool, city_astc: bool = True
) -> Path:
    godot = prepare_environment(out, preset)
    mode = "release" if release else "debug"
    dest = out / preset.lower() / mode
    dest.mkdir(parents=True, exist_ok=True)
    target = dest / (NAME + (".zip" if preset == "iOS" else ".apk"))
    if preset == "Android" and release:
        for key in ("PATH", "USER", "PASSWORD"):
            if not os.environ.get("GODOT_ANDROID_KEYSTORE_RELEASE_" + key):
                raise ValueError("请通过环境变量提供 Android 发布签名")
    with tempfile.TemporaryDirectory(dir=out / "tmp", prefix="project-") as path:
        project = Path(path) / "project"
        project.mkdir()
        stage_project(project, preset)
        sign = preset == "Android" and release
        output = target
        if sign:
            cfg = project / "export_presets.cfg"
            text = cfg.read_text()
            if text.count("package/signed=true") != 1:
                raise ValueError("Android 签名预设不符合预期")
            cfg.write_text(text.replace("package/signed=true", "package/signed=false"))
            unsigned = project.parent / "unsigned"
            unsigned.mkdir()
            output = unsigned / "NewKoukai2.apk"
        cmd = [
            sys.executable,
            ROOT / "tools/export_game.py",
            "--project",
            project,
            "--godot",
            godot,
            "--preset",
            preset,
            "--output",
            output,
        ]
        if release:
            cmd.append("--release")
        cache = out / "webp"
        mobile_art.prepare(project, cache)
        env = os.environ | {"NK2_MOBILE_WEBP_DIR": str(cache), "NK2_MOBILE_MODELS": ""}
        env.pop("NK2_MOBILE_PAINTINGS", None)
        if not lossless:
            for grade in (90, 96):
                mobile_art.prepare(project, out / f"webp{grade}", grade)
            manifest = json.loads((project / export_check.ART_MANIFEST).read_bytes())
            paintings = project / ".mobile-paintings"
            paintings.write_text(
                "\n".join(
                    r["path"]
                    for r in manifest["files"]
                    if mobile_art.painting(r["path"])
                )
            )
            env["NK2_MOBILE_PAINTINGS"] = str(paintings)
        env["NK2_MOBILE_MODELS"] = str(
            mobile_art.pack_models(project, out / "models", city_astc and not lossless)
        )
        # 以临时副本实际文件重建导入映射。发布密钥与密码只交给 apksigner。
        env = {
            k: v
            for k, v in env.items()
            if not k.startswith("GODOT_ANDROID_KEYSTORE_RELEASE_")
        }
        run_godot(
            [str(godot), "--headless", "--path", str(project), "--editor", "--import"],
            env,
        )
        subprocess.run(cmd, check=True, env=env)
        if sign:
            sign_android(output, target)
            shutil.copytree(
                output.parent / "licenses", dest / "licenses", dirs_exist_ok=True
            )
    if preset == "iOS":
        pbx = target.with_suffix(".xcodeproj") / "project.pbxproj"
        team = os.environ["APPLE_TEAM_ID"]
        bundle = os.environ.get("APPLE_BUNDLE_ID", "")
        settings = pbx.read_text()
        for value in (
            f"DEVELOPMENT_TEAM = {team};",
            f"PRODUCT_BUNDLE_IDENTIFIER = {bundle};",
        ):
            if value not in settings:
                raise ValueError("Xcode 工程的签名或包标识不符")
        return target.with_suffix(".pck")
    return target


def android_tools() -> Path:
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools"
    return max(
        (d for d in tools.iterdir() if re.fullmatch(r"\d+\.\d+\.\d+", d.name)),
        key=lambda d: tuple(map(int, d.name.split("."))),
    )


def sign_android(unsigned: Path, target: Path) -> None:
    sdk = android_tools()
    aligned = unsigned.with_name("aligned.apk")
    prefix = "GODOT_ANDROID_KEYSTORE_RELEASE_"
    keystore = Path(os.environ[prefix + "PATH"]).expanduser().resolve(strict=True)
    subprocess.run(
        [sdk / "zipalign", "-f", "-P", "16", "4", unsigned, aligned], check=True
    )
    subprocess.run(
        [
            sdk / "apksigner",
            "sign",
            "--ks",
            keystore,
            "--ks-key-alias",
            os.environ[prefix + "USER"],
            "--ks-pass",
            "env:" + prefix + "PASSWORD",
            "--key-pass",
            "env:" + prefix + "PASSWORD",
            "--out",
            target,
            aligned,
        ],
        check=True,
    )


def verify_apk(target: Path) -> None:
    sdk = android_tools()
    subprocess.run([sdk / "zipalign", "-c", "-P", "16", "4", target], check=True)
    subprocess.run([sdk / "apksigner", "verify", "--verbose", target], check=True)
    info = subprocess.check_output([sdk / "aapt", "dump", "badging", target], text=True)
    lines = {line.strip() for line in info.splitlines()}
    for field in (
        "sdkVersion:'29'",
        "native-code: 'arm64-v8a'",
        "uses-feature: name='android.hardware.vulkan.version' version='4198400'",
    ):
        if field not in lines:
            raise ValueError("Android 兼容要求未生效：" + field)
        print(field)


def verify_resources(
    target: Path, mode: str, work: Path, lossless: bool, city_astc: bool = True
) -> None:
    # 首先验索引中每条记录。iOS 用只读映射，避免常驻两份近 3 GiB 的包。
    if target.suffix == ".apk":
        entries = export_check.read_export(target)
        with zipfile.ZipFile(target) as apk:
            if any(
                r.compress_type != zipfile.ZIP_STORED
                for r in apk.infolist()
                if r.filename.endswith(".nkp")
            ):
                raise ValueError("NKP 被 APK 二次压缩")
            (work / "runner.pck").write_bytes(apk.read("assets/assets.sparsepck"))
        for name, data in entries.items():
            path = work / name
            if not path.resolve().is_relative_to(work) or name in (
                "runner",
                "runner.pck",
            ):
                raise ValueError("APK 资源路径无效：" + name)
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_bytes(data)
    else:
        if list(target.parent.glob("*.pck")) != [target]:
            raise ValueError("iOS 工程目录应只有一个主包")
        with (
            target.open("rb") as source,
            mmap.mmap(source.fileno(), 0, access=mmap.ACCESS_READ) as pack,
        ):
            entries = export_check.parse_pck(pack)
        (work / "runner.pck").symlink_to(target)

    if export_check.MOBILE_MODELS not in entries:
        raise ValueError("缺少移动端模型包")
    features = entries["project.binary"]
    if b"art_release" not in features or b"split_packs" in features:
        raise ValueError("移动包要求严格美术模式且不分包")
    if not entries["content/art/shared/title/opening.ogv"].startswith(b"OggS"):
        raise ValueError("片头视频头无效")
    table = json.loads(entries[export_check.ART_TRANSCODE])
    if table["omitted"] or not table["files"]:
        raise ValueError("移动包不允许删图或缺失转码记录")
    counts = {"webp_lossless": 0, "webp_lossy_q90": 0, "webp_lossy_q96": 0}
    for path, record in table["files"].items():
        codec = record["codec"]
        counts[codec] += 1
        if codec != "webp_lossless":
            minimum = 37 if codec == "webp_lossy_q90" else 36
            if lossless or not mobile_art.painting(path) or record["psnr"] < minimum:
                raise ValueError("美术压缩范围或质量不合规：" + path)
    expanded, errors = export_check.expand_data_packs(entries)
    manifest = (ROOT / export_check.ART_MANIFEST).read_bytes()
    errors.extend(export_check.check_export(expanded, manifest, mode))
    if errors:
        raise ValueError("\n".join(errors[:20]))
    models = nkp.Pack(export_check.MOBILE_MODELS, entries[export_check.MOBILE_MODELS])
    blocks = {
        key: models.read(key) for key in models.order if key.startswith("mobile_astc/")
    }
    if bool(blocks) != (city_astc and not lossless):
        raise ValueError("模型包的 ASTC 条目与导出选项不符")
    if blocks:
        from tools.export import mobile_astc

        mobile_astc.verify(ROOT, json.loads(manifest)["files"], blocks)
    # 数据类别已经由 expand_data_packs 展开，另核对人物、单挑等美术包的内部条目。
    packages = 0
    for name, data in entries.items():
        if name.startswith("content/art/") and name.endswith(".nkp"):
            if name == export_check.MOBILE_MODELS:
                continue
            package = nkp.Pack(name, data)
            for item in package.order:
                package.read(item)
            packages += 1
    print(
        "MOBILE_PACK_OK",
        mode,
        "art=",
        len(json.loads(manifest)["files"]),
        counts,
        "model_nkp=",
        int(export_check.MOBILE_MODELS in entries),
        "art_nkp=",
        packages,
        "data_nkp=",
        len(json.loads(entries["data/packs.json"])["packs"]),
    )


def verify(
    target: Path, mode: str, out: Path, lossless: bool, city_astc: bool = True
) -> None:
    if target.suffix == ".apk":
        verify_apk(target)
    else:
        pbx = target.with_suffix(".xcodeproj") / "project.pbxproj"
        if NAME + ".pck in Resources" not in pbx.read_text():
            raise ValueError("Xcode 工程没有把主包加入应用资源")
    with tempfile.TemporaryDirectory(dir=out / "tmp", prefix="smoke-") as path:
        work = Path(path)
        verify_resources(target, mode, work, lossless, city_astc)
        # macOS 导出模板禁止 --main-pack，以同名 runner.pck 在无源码目录启动。
        runner = work / "runner"
        templates = TEMPLATES / "4.7.2.stable"
        if sys.platform == "darwin":
            with zipfile.ZipFile(templates / "macos.zip") as mac:
                runner.write_bytes(
                    mac.read(
                        "macos_template.app/Contents/MacOS/godot_macos_debug.universal"
                    )
                )
        else:
            machine = {"aarch64": "arm64", "x86_64": "x86_64"}[os.uname().machine]
            shutil.copyfile(templates / f"linux_debug.{machine}", runner)
        runner.chmod(0o700)
        print(smoke(runner), end="")


def resource_size(target: Path) -> int:
    if target.suffix == ".pck":
        return target.stat().st_size
    with zipfile.ZipFile(target) as apk:
        return sum(
            row.compress_size
            for row in apk.infolist()
            if row.filename.startswith("assets/")
        )


def report_size(out: Path, target: Path, require_quarter: bool) -> None:
    current = resource_size(target)
    baseline = out / "baseline" / target.relative_to(out)
    print(f"NK2_RESOURCE_BYTES current={current} package={target.stat().st_size}")
    if not baseline.is_file():
        if require_quarter:
            raise SystemExit(f"缺少同平台、同构建模式的原始基线 {baseline}")
        return
    original = resource_size(baseline)
    if original <= 0:
        raise ValueError("基线资源为空")
    passed = current * 4 < original
    print(
        f"NK2_RESOURCE_BUDGET original={original} remaining={current / original:.2%} "
        f"below_quarter={passed}"
    )
    if require_quarter and not passed:
        raise SystemExit("资源仍达到或超过基线的 1/4")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preset", choices=("iOS", "Android"), required=True)
    parser.add_argument("--out", type=Path, default=os.getenv("NK2_MOBILE_OUT") or OUT)
    parser.add_argument("--release", action="store_true")
    quality = parser.add_mutually_exclusive_group()
    quality.add_argument(
        "--city-astc",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="移动包默认附带通过画质门槛的硬件纹理，--no-city-astc 可作对照",
    )
    quality.add_argument("--lossless", action="store_true", help="只接受逐像素无损压缩")
    parser.add_argument("--check-only", action="store_true", help="只复核已有产物")
    parser.add_argument(
        "--require-quarter",
        action="store_true",
        help="要求资源小于 baseline 下对应包的 1/4",
    )
    args = parser.parse_args()
    out = output_dir(args.out)
    mode = "release" if args.release else "debug"
    if args.check_only:
        prepare_environment(out, args.preset)
        target = (
            out
            / args.preset.lower()
            / mode
            / (NAME + (".pck" if args.preset == "iOS" else ".apk"))
        )
    else:
        target = export(out, args.preset, args.release, args.lossless, args.city_astc)
    verify(target, mode, out, args.lossless, args.city_astc)
    report_size(out, target, args.require_quarter)
    print(target.with_suffix(".xcodeproj") if args.preset == "iOS" else target)


if __name__ == "__main__":
    main()
