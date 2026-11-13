#!/usr/bin/env python3
"""Check the built iOS manifest, including Xcode's plist-generation effects."""
import plistlib
import sys
from pathlib import Path

if len(sys.argv) != 2:
    raise SystemExit('Usage: check-carplay-manifest.py PATH_TO_IOS_APP')
info = plistlib.loads((Path(sys.argv[1]) / 'Info.plist').read_bytes())
scenes = info.get('UIApplicationSceneManifest', {}).get('UISceneConfigurations', {})
car_scenes = scenes.get('CPTemplateApplicationSceneSessionRoleApplication', [])
assert len(car_scenes) == 1, 'Built app is missing its unique CarPlay scene registration'
scene = car_scenes[0]
assert scene.get('UISceneClassName') == 'CPTemplateApplicationScene', 'CarPlay scene class is incorrect'
assert scene.get('UISceneDelegateClassName', '').endswith('.MercuryCarPlaySceneDelegate'), 'CarPlay delegate is missing'
assert '$(' not in scene['UISceneDelegateClassName'], 'CarPlay delegate build settings were not expanded'
assert 'audio' in info.get('UIBackgroundModes', []), 'Background audio is missing'
assert info.get('UIDeviceFamily') == [1, 2], 'Manifest check expects the iPhone/iPad app'
print('Built iOS CarPlay scene, delegate, device family, and background audio verified')
