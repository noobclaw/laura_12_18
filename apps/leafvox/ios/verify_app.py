"""Run on the compiled simulator .app or the unpacked, signed .app."""
import json
import plistlib
import subprocess
import sys
from pathlib import Path

def verify(app):
    info = plistlib.loads((app / "Info.plist").read_bytes())
    assert info["CFBundleIdentifier"] == "com.lauraco.leafvox"
    assert info["UIDeviceFamily"] == [1]
    assert info["CFBundleShortVersionString"] == "1.0"
    assert info["ITSAppUsesNonExemptEncryption"] is False
    assert info["UISupportedInterfaceOrientations"] == ["UIInterfaceOrientationPortrait"]
    assert "audio" in info["UIBackgroundModes"]
    manifest = plistlib.loads((app / "PrivacyInfo.xcprivacy").read_bytes())
    assert manifest["NSPrivacyTracking"] is False
    for name in ("inter500.ttf", "inter700.ttf"):
        assert name in info["UIAppFonts"] and (app / name).stat().st_size > 1024
    catalog = json.loads(subprocess.check_output(["xcrun", "assetutil", "--info", str(app / "Assets.car")]))
    names = [entry.get("Name", "") for entry in catalog]
    for asset in ("leafvox_brand", "AppIcon"):
        assert any(name.startswith(asset) for name in names), (asset, names)
    for filename in ("Localizable.strings", "InfoPlist.strings"):
        keys = None
        for lang in "en zh-Hant zh-Hans ja ko de fr es pt-BR it".split():
            path = app / f"{lang}.lproj" / filename
            values = plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(path)]))
            if keys is None:
                keys = set(values)
            assert keys and set(values) == keys and all(values.values()), path
    print(f"Verified {app} (phone, portrait, assets, privacy, fonts and 10 locales)")

if __name__ == "__main__":
    verify(Path(sys.argv[1]))
