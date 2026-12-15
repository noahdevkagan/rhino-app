#!/bin/bash
# Optional full-model regression. No downloads. Run with bash tests/asr/long-italian.sh
# after a dev build. The ordinary ASR gate uses only the bundled English tiny model.
set -euo pipefail
cd "$(dirname "$0")"
app="${APP:-../../Build/Build/Products/Debug/Rhino.app/Contents/MacOS/Rhino}"
model="${MODEL:-$HOME/Library/Application Support/com.noahkagan.rhino/whisper-models/ggml-large-v3-turbo.bin}"
if [[ ! -x "$app" || ! -f "$model" ]]; then
    echo "Set APP and MODEL to the local Rhino executable and Whisper Large v3 Turbo model." >&2
    exit 1
fi
export RHINO_PREFS_SUITE="com.noahkagan.rhino.long-it.$(uuidgen)"
suite=$RHINO_PREFS_SUITE
out=$(mktemp -d)
trap 'defaults delete "$suite" >/dev/null 2>&1 || true; rm -rf "$out"' EXIT
defaults write "$suite" selectedEngine whisper
defaults write "$suite" selectedWhisperModelPath "$model"
defaults write "$suite" aiPostProcessingEnabled -bool false
defaults write "$suite" customDictionaryEnabled -bool false
defaults write "$suite" numberFormattingStyle spoken
defaults write "$suite" whisperLanguage it
defaults write "$suite" saveTranscriptionHistory -bool false

# Same audio, two start positions. Moving the window by two sentences used
# to move the missing words from the printer and password to the train and journalist.
say -v Alice -r 162 -f cases/long-it.txt -o "$out/normal.aiff"
afconvert -f WAVE -d LEF32@16000 "$out/normal.aiff" "$out/normal.wav"
afconvert -f WAVE -d LEF32@16000 --offset 155040 "$out/normal.wav" "$out/later.wav"
for name in normal later; do
    "$app" transcribe "$out/$name.wav" > "$out/$name.txt" 2>"$out/$name.log" || {
        tail -20 "$out/$name.log" >&2
        exit 1
    }
    python3 - "$out/$name.txt" <<'PY'
import re, sys
from pathlib import Path
from score import wer

path = Path(sys.argv[1])
text = path.read_text().lower()
ref = Path("cases/long-it.txt").read_text().splitlines()
if path.stem == "later":
    ref = ref[2:]
for digit, word in (("5","cinque"), ("9","nove"), ("11","undici")):
    text = re.sub(r"\b" + digit + r"\b", word, text)
errors, count = wer(" ".join(ref), text)
print(f"{path.stem}: {errors} errors in {count} reference words")
for phrase in ("ricordati di chiamare", "il treno da bologna", "la password", "rispondi alla giornalista"):
    if text.count(phrase) != 1:
        sys.exit(f"Missing or repeated phrase: {phrase}\n{text}")
if errors / count > 0.05 or re.search(r"\d+:\d\d", text):
    sys.exit(f"Excessive word errors or visible timestamps:\n{text}")
PY
done
