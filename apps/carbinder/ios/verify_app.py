import pathlib
import plistlib
import subprocess
import sys

app = pathlib.Path(sys.argv[1])
info = plistlib.loads((app / "Info.plist").read_bytes())
assert info["CFBundleIdentifier"] == "com.lauraco.carbinder"
assert info["UIDeviceFamily"] == [1]
assert info["CFBundleShortVersionString"] == "1.0"
assert info["ITSAppUsesNonExemptEncryption"] is False
if len(sys.argv) == 3:
    assert info["CFBundleVersion"] == sys.argv[2]
    assert info["UISupportedInterfaceOrientations"] == ["UIInterfaceOrientationPortrait"]
catalog = subprocess.check_output(["xcrun", "assetutil", "--info", str(app / "Assets.car")], text=True)
for asset in ("carbinder_brand", "AppIcon"):
    assert asset in catalog, asset
for language in "en zh-Hant zh-Hans ja ko de fr es pt-BR it".split():
    for name in ("Localizable.strings", "InfoPlist.strings"):
        assert (app / f"{language}.lproj" / name).is_file(), (language, name)
for name in ("inter500.ttf", "inter700.ttf", "PrivacyInfo.xcprivacy"):
    assert (app / name).is_file(), name
print("Verified iPhone bundle", app)
