#!/usr/bin/env python3
"""Structural checks for the native Daily Light Bible project."""
import json
import pathlib
import plistlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT / "DailyLightBible"
passed = failed = 0
failures = []

def check(name, ok):
    global passed, failed
    if ok:
        passed += 1
    else:
        failed += 1
        failures.append(name)

swift_files = sorted(APP.glob("*.swift"))
check("swift files exist (>=15)", len(swift_files) >= 15)
pbx = (ROOT / "DailyLightBible.xcodeproj/project.pbxproj").read_text()

all_swift = ""
for f in swift_files:
    text = f.read_text()
    all_swift += text + "\n"
    check(f"{f.name} referenced in pbxproj", f.name in pbx)
    check(f"{f.name} braces balanced", text.count("{") == text.count("}"))
    check(f"{f.name} parens balanced", text.count("(") == text.count(")"))

# No type named AppStore (collides with StoreKit.AppStore)
check("no AppStore type collision",
      not re.search(r"\b(class|struct|enum|actor)\s+AppStore\b", all_swift))
# No duplicate top-level type names
types = re.findall(r"^(?:final\s+)?(?:class|struct|enum|actor|protocol)\s+(\w+)", all_swift, re.M)
check("no duplicate type names", len(types) == len(set(types)))

# Bible data integrity
bible = json.loads((APP / "bible.json").read_text())
books = bible["books"]
check("66 books", len(books) == 66)
check("1189 chapters", sum(len(b["chapters"]) for b in books) == 1189)
check("31103 verses", sum(len(c) for b in books for c in b["chapters"]) == 31103)
check("bible.json in resources", "bible.json in Resources" in pbx)

# Content counts
content = (APP / "Content.swift").read_text()
check("32 devotionals", content.count("Devotional(id:") == 32)
check("20 sessions", content.count("PrayerSession(id:") == 20)
check("3 playlists", content.count("Playlist(id:") == 3)
check("4 courses", content.count("Course(id:") == 4)

# Bundle / products / entitlements
check("bundle id", "com.abdulrahman.dailylightbible" in pbx)
check("deployment target 17", "IPHONEOS_DEPLOYMENT_TARGET = 17.0" in pbx)
check("device family iphone+ipad", 'TARGETED_DEVICE_FAMILY = "1,2"' in pbx)
check("monthly product id", "com.abdulrahman.dailylightbible.pro.monthly" in all_swift)
check("yearly product id", "com.abdulrahman.dailylightbible.pro.yearly" in all_swift)
check("restore purchases", "AppStore.sync" in all_swift)
check("support tip product id", "com.abdulrahman.dailylightbible.support.blessing" in all_swift)
check("monthly fallback price 5.99", "$5.99" in all_swift)
check("no stale monthly price in swift", ("6" + ".99") not in all_swift)
check("bless the developer UI", "Bless the Developer" in all_swift)
storekit = json.loads((ROOT / "DailyLightBible.storekit").read_text())
sk_products = {p["productID"]: p for p in storekit.get("products", [])}
check("storekit support consumable 9.99",
      sk_products.get("com.abdulrahman.dailylightbible.support.blessing", {}).get("type") == "Consumable"
      and sk_products["com.abdulrahman.dailylightbible.support.blessing"]["displayPrice"] == "9.99")
sk_monthly = [sub for g in storekit["subscriptionGroups"] for sub in g["subscriptions"]
              if sub["productID"].endswith("pro.monthly")][0]
check("storekit monthly 5.99", sk_monthly["displayPrice"] == "5.99")
check("human audio host", "ebible.org/eng-web/audio" in all_swift)
check("human audio narrator credit", "Winfred W. Henson" in all_swift)
check("human audio manifest 66 books", all_swift.count("HumanAudioBook(") == 66)
check("dev pro behind DEBUG", "#if DEBUG" in all_swift)
ent = plistlib.loads((APP / "DailyLightBible.entitlements").read_bytes())
check("sign in with apple entitlement", "com.apple.developer.applesignin" in ent)
check("no push entitlement (local notifications only)", "aps-environment" not in ent)
info = plistlib.loads((APP / "Info.plist").read_bytes())
check("display name", info.get("CFBundleDisplayName") == "Daily Light Bible")
check("encryption exempt", info.get("ITSAppUsesNonExemptEncryption") is False)
check("background audio", "audio" in info.get("UIBackgroundModes", []))
check("privacy manifest in resources", "PrivacyInfo.xcprivacy in Resources" in pbx)
check("icon exists", (APP / "Assets.xcassets/AppIcon.appiconset/icon-1024.png").exists())

# CI
yaml = (ROOT / "codemagic.yaml").read_text()
check("codemagic simulator workflow", "ios-simulator-check" in yaml)
check("codemagic testflight workflow", "ios-testflight" in yaml)
check("codemagic manual only", not any(l.strip().startswith("triggering:") for l in yaml.splitlines()))
check("codemagic cert", "cube_sprinkle_distribution" in yaml)
check("codemagic profile placeholder", "daily_light_bible_app_store" in yaml)
check("github workflow manual", "workflow_dispatch" in
      (ROOT / ".github/workflows/ios-check.yml").read_text())
check("storekit file", (ROOT / "DailyLightBible.storekit").exists())
for doc in ["README.md", "DESIGN_NOTES.md", "STORE_LISTING.md", "PUBLISHING.md",
            "docs/privacy-policy.md", "docs/terms.md"]:
    check(f"doc {doc}", (ROOT / doc).exists())

print(f"Daily Light Bible (native) structural checks: {passed} passed, {failed} failed")
for name in failures:
    print("  FAIL:", name)
sys.exit(1 if failed else 0)
