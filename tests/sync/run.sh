#!/bin/bash
# Sync gate: sealing and the recovery-key envelope are byte-for-byte the
# format MeetMouse and the Worker's web app use (same vectors as MeetMouse's
# tests/sync and web-share/test/sync.test.mjs), recovery keys round trip,
# the upload queue backs off and dedupes, deletes queue while Sync is off,
# retention never deletes from the server, and the restore cursor only moves
# past items that were handled.
set -euo pipefail
cd "$(dirname "$0")/../.."

OUT=tests/sync/.build
mkdir -p "$OUT"
swiftc -parse-as-library -O -o "$OUT/synccheck" \
  tests/sync/main.swift \
  OpenSuperWhisper/Sync/SyncCore.swift
"$OUT/synccheck"
