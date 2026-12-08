#!/usr/bin/env bash
# Simulator helper for PhotoSwipe verification. See ../SKILL.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
RUN_DIR="${PHOTOSWIPE_VERIFY_DIR:-${RUN_DIR:-/tmp/photoswipe-verify-$$}}"
BUNDLE_ID="JZ.PhotoSwipe"
SCHEME="PhotoSwipe"
PROJECT="$ROOT/PhotoSwipe.xcodeproj"
EVIDENCE="$RUN_DIR/evidence"

usage() {
  cat <<EOF
Usage: photoswipe-sim.sh <doctor|prepare|build-run|test|screenshot|record-start|record-stop|teardown> [name]

Environment:
  RUN_DIR / PHOTOSWIPE_VERIFY_DIR   scratch dir (default $RUN_DIR)
  PHOTOSWIPE_SIM_UDID               reuse this simulator
EOF
  exit 2
}

need_macos() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    cat >&2 <<'EOF'
This host is not macOS. The iOS Simulator cannot run here.

Do not verify PhotoSwipe in a web page, HTML mock, or JavaScript stand-in.
Hand Jonathan the on-device checklist in .cursor/skills/verify-photoswipe/SKILL.md
and say plainly that pinch-to-zoom was not exercised in the real app.
EOF
    exit 2
  fi
}

udid_file() { echo "$RUN_DIR/udid"; }

read_udid() {
  if [[ -n "${PHOTOSWIPE_SIM_UDID:-}" ]]; then
    echo "$PHOTOSWIPE_SIM_UDID"
    return
  fi
  if [[ -f "$(udid_file)" ]]; then
    cat "$(udid_file)"
    return
  fi
  echo ""
}

write_udid() {
  mkdir -p "$RUN_DIR"
  echo "$1" > "$(udid_file)"
}

pick_simulator() {
  local existing
  existing="$(read_udid)"
  if [[ -n "$existing" ]]; then
    echo "$existing"
    return
  fi

  python3 - "$RUN_DIR" <<'PY'
import json, os, subprocess, sys

run_dir = sys.argv[1]
raw = subprocess.check_output(["xcrun", "simctl", "list", "-j"], text=True)
data = json.loads(raw)

booted = []
available = []
for runtime, devices in data.get("devices", {}).items():
    for d in devices:
        if not d.get("isAvailable"):
            continue
        name = d.get("name", "")
        if "iPhone" not in name:
            continue
        rec = {"udid": d["udid"], "name": name, "state": d.get("state"), "runtime": runtime}
        if d.get("state") == "Booted":
            booted.append(rec)
        available.append(rec)

if booted:
    chosen = booted[0]
elif available:
    available.sort(key=lambda r: ("Pro" not in r["name"], r["name"]))
    chosen = available[0]
else:
    types = [t for t in data.get("devicetypes", []) if "iPhone" in t.get("name", "")]
    types.sort(key=lambda t: ("Pro" not in t.get("name", ""), t.get("name", "")))
    runtimes = [
        r for r in data.get("runtimes", [])
        if r.get("isAvailable") and "iOS" in r.get("name", "")
    ]
    if not types or not runtimes:
        sys.stderr.write("No iPhone simulator runtime. Install one in Xcode > Settings > Platforms.\n")
        sys.exit(3)
    created = subprocess.check_output(
        ["xcrun", "simctl", "create", "PhotoSwipe Verify", types[0]["identifier"], runtimes[-1]["identifier"]],
        text=True,
    ).strip()
    open(os.path.join(run_dir, "created-simulator"), "w").write(created + "\n")
    chosen = {"udid": created, "name": "PhotoSwipe Verify"}

udid = chosen["udid"]
open(os.path.join(run_dir, "udid"), "w").write(udid + "\n")
open(os.path.join(run_dir, "simulator-name"), "w").write(chosen["name"] + "\n")
print(udid)
PY
}

boot_sim() {
  local udid="$1"
  local state
  state="$(xcrun simctl list devices | grep "$udid" | head -1 || true)"
  if echo "$state" | grep -q "Booted"; then
    return
  fi
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b
}

write_seed_png() {
  local path="$1"
  local r="$2" g="$3" b="$4"
  python3 - "$path" "$r" "$g" "$b" <<'PY'
import struct, zlib, sys, os
path, r, g, b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
width, height = 240, 320

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

rows = []
for y in range(height):
    row = [0]
    for x in range(width):
        cell = ((x // 24) + (y // 24)) % 2
        if cell:
            row.extend((r, g, b))
        else:
            row.extend((255 - r, 255 - g, 255 - b))
    rows.append(bytes(row))
raw = b"".join(rows)
ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, "wb") as f:
    f.write(png)
os.utime(path, None)
PY
}

seed_media() {
  local udid="$1"
  mkdir -p "$RUN_DIR/seed"
  write_seed_png "$RUN_DIR/seed/today-a.png" 30 90 200
  write_seed_png "$RUN_DIR/seed/today-b.png" 200 80 40
  xcrun simctl addmedia "$udid" "$RUN_DIR/seed/today-a.png" "$RUN_DIR/seed/today-b.png"
}

grant_photos() {
  local udid="$1"
  xcrun simctl privacy "$udid" grant photos "$BUNDLE_ID" || true
  xcrun simctl privacy "$udid" grant photos-add "$BUNDLE_ID" || true
}

cmd_doctor() {
  need_macos
  echo "host: Darwin"
  xcodebuild -version
  [[ -f "$PROJECT/xcshareddata/xcschemes/PhotoSwipe.xcscheme" ]] || {
    echo "missing shared scheme PhotoSwipe.xcscheme" >&2
    exit 1
  }
  echo "scheme: PhotoSwipe (shared)"
  local udid
  udid="$(read_udid)"
  if [[ -z "$udid" ]]; then
    echo "simulator: none selected (run prepare)"
    exit 1
  fi
  echo "udid: $udid"
  if ! xcrun simctl list devices | grep -q "$udid"; then
    echo "simulator UDID not found" >&2
    exit 1
  fi
  if ! xcrun simctl list devices | grep "$udid" | grep -q Booted; then
    echo "simulator: not booted" >&2
    exit 1
  fi
  if ! xcrun simctl get_app_container "$udid" "$BUNDLE_ID" data >/dev/null 2>&1; then
    echo "app: $BUNDLE_ID not installed" >&2
    exit 1
  fi
  echo "app: $BUNDLE_ID installed"
  echo "doctor: ok"
}

cmd_prepare() {
  need_macos
  mkdir -p "$EVIDENCE" "$RUN_DIR/seed"
  local udid
  udid="$(pick_simulator)"
  echo "using simulator $udid"
  boot_sim "$udid"
  grant_photos "$udid"
  seed_media "$udid"
  echo "prepare: booted, Photos granted, two seed images added"
}

app_path() {
  local direct="$RUN_DIR/DerivedData/Build/Products/Debug-iphonesimulator/PhotoSwipe.app"
  if [[ -d "$direct" ]]; then
    echo "$direct"
    return
  fi
  find "$RUN_DIR/DerivedData" -name "PhotoSwipe.app" -path "*/Build/Products/Debug-iphonesimulator/*" 2>/dev/null | head -1
}

cmd_build_run() {
  need_macos
  mkdir -p "$EVIDENCE" "$RUN_DIR/DerivedData"
  local udid
  udid="$(read_udid)"
  [[ -n "$udid" ]] || { echo "run prepare first" >&2; exit 1; }
  boot_sim "$udid"

  local dest="id=$udid"
  set +e
  xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug \
    -destination "$dest" -derivedDataPath "$RUN_DIR/DerivedData" \
    build
  local status=$?
  set -e
  if [[ $status -ne 0 ]]; then
    echo "retrying simulator build with code signing disabled" >&2
    xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug \
      -destination "$dest" -derivedDataPath "$RUN_DIR/DerivedData" \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=- \
      build
  fi

  local app
  app="$(app_path)"
  [[ -n "$app" && -d "$app" ]] || { echo "PhotoSwipe.app not found under $RUN_DIR/DerivedData" >&2; exit 1; }
  xcrun simctl install "$udid" "$app"
  grant_photos "$udid"
  xcrun simctl launch "$udid" "$BUNDLE_ID"
  echo "launched $BUNDLE_ID"
}

cmd_test() {
  need_macos
  mkdir -p "$EVIDENCE" "$RUN_DIR/DerivedData"
  local udid
  udid="$(read_udid)"
  [[ -n "$udid" ]] || { echo "run prepare first" >&2; exit 1; }
  boot_sim "$udid"
  grant_photos "$udid"
  xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug \
    -destination "id=$udid" -derivedDataPath "$RUN_DIR/DerivedData" \
    -resultBundlePath "$EVIDENCE/PinchToZoom.xcresult" \
    -only-testing:PhotoSwipeUITests/PinchToZoomUITests/testPinchZoomBlocksSwipe \
    test
}

cmd_screenshot() {
  need_macos
  local name="${1:-screenshot}"
  mkdir -p "$EVIDENCE"
  local udid
  udid="$(read_udid)"
  [[ -n "$udid" ]] || { echo "run prepare first" >&2; exit 1; }
  xcrun simctl io "$udid" screenshot "$EVIDENCE/${name}.png"
  echo "wrote $EVIDENCE/${name}.png"
}

cmd_record_start() {
  need_macos
  local name="${1:-pinch-to-zoom}"
  mkdir -p "$EVIDENCE"
  local udid
  udid="$(read_udid)"
  [[ -n "$udid" ]] || { echo "run prepare first" >&2; exit 1; }
  if [[ -f "$RUN_DIR/record.pid" ]]; then
    echo "already recording pid $(cat "$RUN_DIR/record.pid")" >&2
    exit 1
  fi
  xcrun simctl io "$udid" recordVideo --codec=h264 "$EVIDENCE/${name}.mp4" &
  echo $! > "$RUN_DIR/record.pid"
  echo "recording pid $(cat "$RUN_DIR/record.pid") -> $EVIDENCE/${name}.mp4"
}

cmd_record_stop() {
  need_macos
  if [[ ! -f "$RUN_DIR/record.pid" ]]; then
    echo "no record.pid" >&2
    exit 1
  fi
  local rpid
  rpid="$(cat "$RUN_DIR/record.pid")"
  if [[ -n "$rpid" ]] && kill -0 "$rpid" 2>/dev/null; then
    kill -INT "$rpid"
    wait "$rpid" 2>/dev/null || true
  fi
  rm -f "$RUN_DIR/record.pid"
  echo "recording stopped; evidence kept under $EVIDENCE"
}

cmd_teardown() {
  need_macos
  local udid
  udid="$(read_udid)"
  if [[ -f "$RUN_DIR/record.pid" ]]; then
    local rpid
    rpid="$(cat "$RUN_DIR/record.pid")"
    if [[ -n "$rpid" ]] && kill -0 "$rpid" 2>/dev/null; then
      kill -INT "$rpid" || true
    fi
    rm -f "$RUN_DIR/record.pid"
  fi
  if [[ -n "$udid" ]]; then
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
    xcrun simctl uninstall "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
    if [[ -f "$RUN_DIR/created-simulator" ]]; then
      xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    fi
  fi
  rm -rf "$RUN_DIR/DerivedData" "$RUN_DIR/seed"
  echo "teardown: uninstalled app; evidence kept at $EVIDENCE"
}

cmd="${1:-}"
shift || true
case "$cmd" in
  doctor) cmd_doctor ;;
  prepare) cmd_prepare ;;
  build-run) cmd_build_run ;;
  test) cmd_test ;;
  screenshot) cmd_screenshot "${1:-screenshot}" ;;
  record-start) cmd_record_start "${1:-pinch-to-zoom}" ;;
  record-stop) cmd_record_stop ;;
  teardown) cmd_teardown ;;
  -h|--help|help|"") usage ;;
  *) echo "unknown command: $cmd" >&2; usage ;;
esac
