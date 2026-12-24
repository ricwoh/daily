#!/usr/bin/env python3
"""Aktualisiert die SideStore-/AltStore-Quelle (sidestore/source.json).

Liest Bundle-ID, Version und Berechtigungen direkt aus der gebauten App
(Info.plist), damit die Quelle immer exakt zur .ipa passt. SideStore
verweigert die Installation, wenn Version, Build oder Berechtigungen
nicht uebereinstimmen.

Aufruf:
  update_source.py --app Daily.app --ipa Daily.ipa --url <download-url> \
                   --source sidestore/source.json --icon <icon-url>
"""
import argparse
import datetime
import json
import os
import plistlib

MAX_VERSIONS = 10


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, help="Pfad zur .app")
    ap.add_argument("--ipa", required=True, help="Pfad zur .ipa")
    ap.add_argument("--url", required=True, help="oeffentliche Download-URL der .ipa")
    ap.add_argument("--source", required=True, help="Pfad zur source.json")
    ap.add_argument("--icon", required=True, help="URL des App-Icons")
    ap.add_argument("--notes", default="", help="Text fuer diese Version")
    args = ap.parse_args()

    with open(os.path.join(args.app, "Info.plist"), "rb") as f:
        info = plistlib.load(f)

    bundle_id = info["CFBundleIdentifier"]
    version = info["CFBundleShortVersionString"]
    build = info["CFBundleVersion"]
    privacy = {k: v for k, v in sorted(info.items())
               if k.startswith("NS") and k.endswith("UsageDescription")}

    entry = {
        "version": version,
        "buildVersion": build,
        "date": datetime.datetime.now(datetime.timezone.utc)
                .replace(microsecond=0).isoformat(),
        "localizedDescription": args.notes or f"Build {build}",
        "downloadURL": args.url,
        "size": os.path.getsize(args.ipa),
        "minOSVersion": info.get("MinimumOSVersion", "18.0"),
    }

    if os.path.exists(args.source):
        with open(args.source) as f:
            source = json.load(f)
    else:
        source = {}

    source.setdefault("name", "Daily")
    source.setdefault("subtitle", "Ricos Tagesplaner")
    source.setdefault("website", "https://github.com/ricwoh/daily")
    source.setdefault("tintColor", "#F28C28")
    source.setdefault("news", [])
    apps = source.setdefault("apps", [])

    app = next((a for a in apps if a.get("bundleIdentifier") == bundle_id), None)
    if app is None:
        app = {"bundleIdentifier": bundle_id, "versions": []}
        apps.insert(0, app)

    app.update({
        "name": info.get("CFBundleDisplayName") or info.get("CFBundleName", "Daily"),
        "developerName": "Rico",
        "subtitle": "Kalender, To-Dos, Notizen",
        "localizedDescription": "Kalender, To-Dos und Notizen in einer App, "
                                "per Sprache bedienbar.",
        "iconURL": args.icon,
        "tintColor": "#F28C28",
        "category": "productivity",
        "appPermissions": {"entitlements": [], "privacy": privacy},
    })
    versions = [v for v in app.get("versions", [])
                if not (v.get("version") == version
                        and v.get("buildVersion") == build)]
    app["versions"] = ([entry] + versions)[:MAX_VERSIONS]

    os.makedirs(os.path.dirname(args.source) or ".", exist_ok=True)
    with open(args.source, "w") as f:
        json.dump(source, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(json.dumps(entry, indent=2))


if __name__ == "__main__":
    main()
