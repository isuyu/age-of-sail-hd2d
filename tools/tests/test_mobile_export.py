"""移动导出路径、临时签名与校验顺序自测，无需真实开发者账号。"""

from pathlib import Path
import shutil
import pytest

from tools.export import mobile_export as mobile


def test_default_output_and_recursion_protection(tmp_path):
    assert mobile.OUT == mobile.ROOT / "build/mobile-out"
    assert mobile.output_dir(mobile.OUT) == mobile.OUT
    assert mobile.output_dir(tmp_path) == tmp_path.resolve()
    for invalid in (mobile.ROOT, mobile.ROOT.parent, mobile.ROOT / "content/out"):
        with pytest.raises(ValueError):
            mobile.output_dir(invalid)


def test_ios_only_injects_local_values_into_copy(tmp_path, monkeypatch):
    source = mobile.ROOT / "export_presets.cfg"
    cfg = tmp_path / source.name
    shutil.copyfile(source, cfg)
    monkeypatch.delenv("APPLE_TEAM_ID", raising=False)
    with pytest.raises(ValueError):
        mobile.configure_ios(cfg)
    team = "A" * 10
    monkeypatch.setenv("APPLE_TEAM_ID", team)
    monkeypatch.setenv("APPLE_BUNDLE_ID", "invalid")
    with pytest.raises(ValueError):
        mobile.configure_ios(cfg)
    monkeypatch.setenv("APPLE_BUNDLE_ID", "org.example.sail")
    mobile.configure_ios(cfg)
    assert f'app_store_team_id="{team}"' in cfg.read_text()
    assert 'bundle_identifier="org.example.sail"' in cfg.read_text()
    assert 'app_store_team_id=""' in source.read_text()
    assert 'bundle_identifier=""' in source.read_text()


def test_android_align_then_sign_and_verify(tmp_path, monkeypatch):
    tools = tmp_path / "build-tools/36.1.0"
    tools.mkdir(parents=True)
    monkeypatch.setenv("ANDROID_HOME", str(tmp_path))
    prefix = "GODOT_ANDROID_KEYSTORE_RELEASE_"
    store = tmp_path / "example.jks"
    store.touch()
    monkeypatch.setenv(prefix + "PATH", str(store))
    monkeypatch.setenv(prefix + "USER", "example")
    calls = []
    monkeypatch.setattr(
        mobile.subprocess, "run", lambda command, check: calls.append(command)
    )
    monkeypatch.setattr(
        mobile.subprocess,
        "check_output",
        lambda *a,
        **kw: "sdkVersion:'29'\nnative-code: 'arm64-v8a'\nuses-feature: name='android.hardware.vulkan.version' version='4198400'",
    )
    target = tmp_path / "game.apk"
    mobile.sign_android(tmp_path / "unsigned.apk", target)
    mobile.verify_apk(target)
    assert [Path(c[0]).name for c in calls] == [
        "zipalign",
        "apksigner",
        "zipalign",
        "apksigner",
    ]
    assert calls[0][1:5] == ["-f", "-P", "16", "4"]
    assert calls[1].count("env:" + prefix + "PASSWORD") == 2
    assert calls[2][1:5] == ["-c", "-P", "16", "4"]
    assert calls[3][1] == "verify"
