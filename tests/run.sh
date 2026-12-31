#!/bin/bash
# All checks, about a minute. Needs two recordings of the same length: tests/run.sh <mic.wav> <system.wav>
# A long meeting, faster than real time: <program> record <folder> <mic.wav> <system.wav> 10800 fast
set -euo pipefail
cd "$(dirname "$0")/.."
MIC=$1 SYS=$2 T=$(mktemp -d) P=$(mktemp -d)/check
tests/strings.py
tests/build.sh "$P" 2>&1 | grep -E "error" || true
trap 'hdiutil detach "$T/disk" -quiet 2>/dev/null || true; echo "files: $T"' EXIT
mkdir -p "$T/unit" "$T/full" "$T/kill" "$T/disk" "$T/translate"

killed() { # recording killed outright, then opened again
  "$P" record "$T/kill" "$MIC" "$SYS" 300 live > /dev/null & local pid=$!
  sleep 25; kill -9 $pid; wait $pid 2>/dev/null || true
  "$P" recover "$T/kill"
  [ -z "$(find "$T/kill" -name '.dang-ghi.json' -o -name '*.aac')" ] || { echo "  FAIL left over after recovery"; return 1; }
}
full() { # the disk fills up while recording
  hdiutil create -size 6m -fs HFS+ -volname MeetingNoteTest "$T/disk.dmg" -quiet
  hdiutil attach "$T/disk.dmg" -mountpoint "$T/disk" -nobrowse -quiet
  dd if=/dev/zero of="$T/disk/fill" bs=1k count=$(($(df -k "$T/disk" | awk 'END{print $4}') - 100)) 2>/dev/null
  "$P" record "$T/disk" "$MIC" "$SYS" 30 live "$T/disk/fill"
}
"$P" unit "$T/unit" > "$T/1.log" 2>&1 & a=$!
"$P" record "$T/full" "$MIC" "$SYS" 30 live > "$T/2.log" 2>&1 & b=$!
killed > "$T/3.log" 2>&1 & c=$!
full > "$T/4.log" 2>&1 & d=$!
"$P" translate "$T/translate" "$MIC" "$SYS" > "$T/5.log" 2>&1 & e=$!
bad=0
for x in "$a 1 unit" "$b 2 recording" "$c 3 killed" "$d 4 disk-full" "$e 5 translation"; do
  set -- $x; wait $1 && r=passed || { r=FAILED; bad=1; }
  echo "== $3: $r"; cat "$T/$2.log"
done
exit $bad
