#!/bin/bash
# Baut A31 und installiert es auf allen gekoppelten, erreichbaren iPhones.
# Installiert immer über die vorhandene App, damit die Daten bleiben. Löscht nie etwas
# und lädt nichts zu TestFlight oder in den App Store hoch.
set -euo pipefail
cd "$(dirname "$0")/.."

bundle="app.a31.pilot"
derived="$HOME/Library/Developer/Xcode/DerivedData/A31-install"
app="$derived/Build/Products/Release-iphoneos/A31.app"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if ! grep -q '^DEVELOPMENT_TEAM' Config/Local.xcconfig 2>/dev/null; then
  echo "Es fehlt Config/Local.xcconfig mit der Zeile: DEVELOPMENT_TEAM = DEINE_TEAM_ID (siehe README)." >&2
  exit 1
fi

echo "Suche iPhones …"
xcrun devicectl list devices --quiet --json-output "$tmp/devices.json" >/dev/null
# Nur echte, gekoppelte iPhones, die gerade nicht als „unavailable“ gelten
/usr/bin/python3 -I - "$tmp/devices.json" >"$tmp/phones" <<'PY'
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    hw, link = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    if hw.get("deviceType") != "iPhone" or hw.get("reality", "physical") != "physical":
        continue
    if link.get("pairingState") != "paired" or link.get("tunnelState") == "unavailable":
        continue
    print(hw["udid"], d.get("deviceProperties", {}).get("name") or hw.get("marketingName", "iPhone"), sep="\t")
PY
if [ ! -s "$tmp/phones" ]; then
  echo "Kein iPhone erreichbar. Entsperren, ins gleiche WLAN bringen oder per Kabel anschließen." >&2
  exit 1
fi

echo "Baue A31 …"
if ! xcodebuild -project A31.xcodeproj -scheme A31 -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$derived" \
  -allowProvisioningUpdates build >"$tmp/build.log" 2>&1; then
  grep -E "error:" "$tmp/build.log" | sort -u >&2 || tail -30 "$tmp/build.log" >&2
  exit 1
fi

failed=0
while IFS=$'\t' read -r id name <&3; do
  printf 'Installiere auf „%s“ …\n' "$name"
  if ! xcrun devicectl device install app --device "$id" "$app" >"$tmp/log" 2>&1; then
    echo "  Fehlgeschlagen. Die vorhandene App bleibt, bitte NICHT löschen:" >&2
    grep -iE "error|reason" "$tmp/log" >&2 || cat "$tmp/log" >&2
    failed=1
    continue
  fi
  if xcrun devicectl device process launch --device "$id" --terminate-existing "$bundle" >"$tmp/log" 2>&1; then
    echo "  Fertig und gestartet."
  else
    echo "  Installiert, aber nicht gestartet (iPhone gesperrt?). Einfach selbst öffnen."
  fi
done 3<"$tmp/phones"
exit $failed
