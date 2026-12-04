#!/usr/bin/env python3
"""Localizable.xcstrings ve InfoPlist.xcstrings dosyalarını üretir (kaynak dil: Türkçe).

Kullanım:
    python3 ios/scripts/build_strings.py [DerivedData/.../Objects-normal/arm64]

İsteğe bağlı argüman verilirse derleyicinin çıkardığı .stringsdata dosyalarındaki
anahtarlar translations_en.json ile karşılaştırılır; eksik çeviri varsa hata verir.
"""

import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RESOURCES = os.path.join(HERE, "..", "Passby", "Resources")
SPECIFIER = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|%)")

translations = json.load(open(os.path.join(HERE, "translations_en.json"), encoding="utf-8"))


def specifiers(text):
    return sorted(re.sub(r"\d+\$", "", s) for s in SPECIFIER.findall(text))


errors = []
for key, value in translations.items():
    if specifiers(key) != specifiers(value):
        errors.append(f"Biçim belirteci uyuşmuyor: {key!r} → {value!r}")

if len(sys.argv) > 1:
    extracted = set()
    for path in glob.glob(os.path.join(sys.argv[1], "*.stringsdata")):
        data = json.load(open(path, encoding="utf-8"))
        for entries in data.get("tables", {}).values():
            extracted.update(entry["key"] for entry in entries)
    for key in sorted(extracted - translations.keys()):
        errors.append(f"Çevirisi yok: {key!r}")
    unused = sorted(translations.keys() - extracted)
    if unused:
        print(f"Not: kodda artık kullanılmayan {len(unused)} çeviri var: {unused}")

if errors:
    print("\n".join(errors))
    sys.exit(1)

catalog = {
    "sourceLanguage": "tr",
    "strings": {
        key: {"localizations": {"en": {"stringUnit": {"state": "translated", "value": value}}}}
        for key, value in sorted(translations.items())
    },
    "version": "1.0",
}
with open(os.path.join(RESOURCES, "Localizable.xcstrings"), "w", encoding="utf-8") as f:
    json.dump(catalog, f, ensure_ascii=False, indent=2)

info_plist = {
    "CFBundleDisplayName": ("Passby", "Passby"),
    "NSBluetoothAlwaysUsageDescription": (
        "Passby, önünden geçtiğin akıllı vitrinlerin yayınını duymak için Bluetooth kullanır. Telefonun hiçbir şey yayınlamaz, kimliğin paylaşılmaz.",
        "Passby uses Bluetooth to hear the broadcast of smart store windows you walk past. Your phone broadcasts nothing and your identity is never shared.",
    ),
    "NSCameraUsageDescription": (
        "Passby, vitrin ekranındaki QR kodu okuyup o vitrine bağlanmak için kamerayı kullanır. Görüntü kaydedilmez.",
        "Passby uses the camera to read the QR code on a store window screen and connect to it. No images are stored.",
    ),
    "NSLocalNetworkUsageDescription": (
        "Passby, mağaza vitrin ekranlarını Wi‑Fi ağında bulmak ve sana özel içeriği ekrana göndermek için yerel ağı kullanır.",
        "Passby uses the local network to find store window displays on Wi‑Fi and send your personalised content to the screen.",
    ),
}
info_catalog = {
    "sourceLanguage": "tr",
    "strings": {
        key: {
            "extractionState": "manual",
            "localizations": {
                "tr": {"stringUnit": {"state": "translated", "value": tr}},
                "en": {"stringUnit": {"state": "translated", "value": en}},
            },
        }
        for key, (tr, en) in info_plist.items()
    },
    "version": "1.0",
}
with open(os.path.join(RESOURCES, "InfoPlist.xcstrings"), "w", encoding="utf-8") as f:
    json.dump(info_catalog, f, ensure_ascii=False, indent=2)

print(f"✓ {len(translations)} çeviri yazıldı, {len(info_plist)} Info.plist metni yazıldı")
