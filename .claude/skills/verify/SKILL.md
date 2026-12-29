---
name: verify
description: Build, launch and check Rhino (macOS dictation app) end to end before saying a change is done or opening a PR. Use after any code, prompt, model or website change in this repo.
---

# Verify a Rhino change

Run every step that applies. Report what you ran and what you could not run. Never say a step passed if it did not run.

The owner approves every PR and every release. Do not tag, bump a version or write a numbered CHANGELOG section unless he asks.

## 1. Build

```bash
./run.sh build      # Debug, unsigned: Build/Build/Products/Debug/Rhino.app
```

Trust `xcodebuild` output only. The first build is slow (cmake, cargo, SwiftPM).

## 2. The push gate

```bash
./Scripts/push-gate.sh        # build, then every tests/*/run.sh suite
FAST=1 ./Scripts/push-gate.sh # skips the slow cases and unit tests
```

Suites: `hygiene` (privacy), `asr` and `parakeet` (word error rate), `cleanup` (LLM cleanup fidelity), `latency`, `release`, `smoke`, plus the unit tests in `OpenSuperWhisperTests/`.

No Mac (a cloud or phone session): the gate cannot run on Linux. Push to a `claude/**` branch so CI runs Build Check, and say in the PR that CI is the gate. If CI did not start, say so and name the manual trigger (Actions, Build Check, Run workflow).

## 3. Privacy (every change)

Rhino is all-local with zero cloud. The only allowed network calls are Sparkle update checks to our own appcast and model downloads the user starts.

```bash
./tests/hygiene/run.sh
git diff main --stat && git diff main | grep -nE "https?://|URLSession|URLRequest" || true
```

Any new endpoint is a bug unless the owner said yes to it. Name every new URL in the PR.

## 4. Use it (any change a person can feel)

```bash
./run.sh            # launches Rhino Dev (com.noahkagan.rhino.dev) with logs
```

Rhino Dev has its own permissions, settings and history. Hold the hotkey, speak a sentence, release, and check the text lands in the focused app. Follow `tests/insertion-manual.md` when the change touches insertion. Quit Dev from the menu bar; never `pkill OpenSuperWhisper` during a dictation. Leave the installed app in /Applications alone.

## 5. Accuracy, cleanup or latency changes

These are judged by the scorecard, not by one good dictation.

1. Before the change, note the last row of `bench/history.jsonl`.
2. After the change, run the `asr`, `parakeet`, `cleanup` and `latency` suites and compare.
3. Put both rows in the PR. A worse number needs a reason the owner can accept. `known_gap` cases stay labelled; do not delete a failing case to go green.

## 6. Website changes (`website/`)

```bash
cd website && npm test
```

Follow `SITE-PLAYBOOK.md` for voice, facts and cross-links. Open the changed page locally and check it at phone width.

## 7. Principles

Read `PRODUCT.md`. If the change adds a setting, a screen or a menu item, say which rule it serves and what it removed or simplified.

## 8. Report

End the PR body with:

| Check | Result |
|---|---|
| Build | passed, or the error |
| Push gate | suites run and results, or "CI is the gate" with the run link |
| Privacy | hygiene result and any new URL |
| Used it | what you dictated and where, or not run and why |
| Scorecard | before and after rows, or not applicable |
| Principles | which rule, or none |

Log any non-obvious choice in `decisions.md`.
