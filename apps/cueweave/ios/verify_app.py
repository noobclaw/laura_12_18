"""Check the installed simulator product or an unzipped signed IPA on macOS."""
import json
import plistlib
from pathlib import Path
import subprocess
import sys

app = Path(sys.argv[1])
info = plistlib.loads((app/'Info.plist').read_bytes())
assert info['CFBundleIdentifier'] == 'com.lauraco.cueweave'
assert info['UIDeviceFamily'] == [1]
assert info['ITSAppUsesNonExemptEncryption'] is False
assert info['CFBundleShortVersionString'] == '1.0'
assert info['UISupportedInterfaceOrientations'] == ['UIInterfaceOrientationPortrait']
assets = json.loads(subprocess.check_output(['xcrun', 'assetutil', '--info', app/'Assets.car']))
for key in ('AppIcon','cueweave_brand'):
    assert any(key in str(record.get('Name','')) or key in str(record.get('RenditionName',''))
               for record in assets), key
for name in ['inter500.ttf','inter700.ttf']:
    assert name in info['UIAppFonts'] and (app/name).stat().st_size > 1000, name
manifest = plistlib.loads((app/'PrivacyInfo.xcprivacy').read_bytes())
assert manifest['NSPrivacyTracking'] is False
for name in ['demo.mp4','alpine.jpg','sample_captions_fixture.json']:
    assert (app/name).stat().st_size > 0, name
for table in ['Localizable.strings','InfoPlist.strings']:
    expected = None
    for code in 'en zh-Hant zh-Hans ja ko de fr es pt-BR it'.split():
        path = app / (code+'.lproj') / table
        values = plistlib.loads(subprocess.check_output(['plutil','-convert','xml1','-o','-',path]))
        if expected is None:
            expected = set(values)
        assert expected and expected == set(values) and all(values.values()), path
print('Verified CueWeave app bundle',app)
