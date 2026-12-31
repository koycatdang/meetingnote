#!/bin/bash
# Downloads the five model files (about 111 MB) from tinyasr, at the version this app uses, and checks them.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p models
for f in vi.tzf en-ru-uk.tzf en-es-it-pt.tzf tinylid.bin silero_vad.onnx; do
  [ -f "models/$f" ] && continue
  echo "$f"; curl -fL --progress-bar "https://raw.githubusercontent.com/dkaraush/tinyasr/c2e03f26442ab2e4b9e14c3919a85eede2f86d84/models/$f.gz" | gunzip > "models/$f.part"
  mv "models/$f.part" "models/$f"
done
shasum -a 256 -c models.sha256
