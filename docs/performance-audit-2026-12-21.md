# Rhino macOS audit · December 21, 2026

**The worst problems are in the text rules that run after recognition.** On default settings they delete correctly heard words and turn plain phrases into wrong numbers. Fix those first, then two recording bugs that can lose or stall a dictation.

**Update, same day:** findings 1, 2, 3, 5 and 8 are now fixed on this branch, with tests. The recording fixes (3 and 5) still need a hand test on a Mac. "Late Edo period" is covered too. The text below describes the original code.

## How this was checked

Reviewed at `c908635`, in a Linux container. Rhino could not be built or launched there, and no speech or cleanup model was run.

- **Reproduced:** the repo's own Swift source, compiled for Linux with Apple imports stubbed, produced the output shown.
- **Code review:** a path traced in the source, never triggered in the app.
- **Not measured:** real microphone use, hotkey-to-paste time, recognition accuracy, and how often any of this happens in daily dictation.

No app code changed.

## Ranked findings

| # | Finding | Type | Default settings? | Evidence |
|---:|---|---|---|---|
| 1 | Spoken punctuation deletes real words | Accuracy | Yes | Reproduced |
| 2 | "At one point two people" becomes "At 1.2 people" | Accuracy | Yes | Reproduced |
| 3 | A recording that stops by itself is thrown away | Bug | Yes | Code review |
| 4 | A file import blocks dictation until it finishes | Speed | Yes | Code review |
| 5 | A missed key release leaves the recording running | Bug | Yes | Code review |
| 6 | The cleanup safety check barely covers short messages | Accuracy | Yes, once the cleanup model is installed | Check reproduced; no bad model output observed |
| 7 | Large dictionaries slow every dictation | Speed | Only with many rules | Reproduced, Linux timings |
| 8 | Filler removal deletes "mm" and "ER" | Accuracy | No, opt-in | Reproduced |

## 1 · Spoken punctuation deletes real words

`Utils/SpokenPunctuation.swift`: `qualifies` (line 104), `endsInPeriodNounPhrase` (line 166).

| Heard | Rhino writes |
|---|---|
| We'll pay it back over the next two-year period. | We'll pay it back over the next two-year. |
| Growth held up over a twelve to eighteen month period. | Growth held up over a twelve to eighteen month. |
| Cancer of the stomach, colon, and liver. | Cancer of the stomach: and liver. |
| Use a semicolon, comma, or dash. | Use a semicolon, or dash. |
| The car came to full stop. | The car came to. |

"Period" stays a word only when a listed word precedes it, so any unlisted phrase loses it.

**Fix:** treat time units as part of the noun phrase, and keep a command word that sits between commas before "and" or "or". A prototype corrected every row above. "Late Edo period" still loses the word, because a list of names will never be complete.

## 2 · Smart numbers change the meaning

`Utils/NumberCompaction.swift`: `compactDecimals` (line 80).

| Heard | Rhino writes |
|---|---|
| At one point two people left the room. | At 1.2 people left the room. |
| At one point three customers asked for refunds. | At 1.3 customers asked for refunds. |
| Point one is price. Point two is quality. | 0.1 is price. 0.2 is quality. |
| from two million to three point five million | from 2,000,000 to three point five million |

**Fix:** after "at", convert "one point N" only when a unit such as percent or million follows. Leave "point one is" alone, and write "3.5 million". A prototype corrected all four.

The prototypes for 1 and 2 passed all 100 of the text-rule tests that can run on Linux. The full XCTest suite still needs a Mac.

Still open: "twenty one on one meetings" becomes "21 on 1 meetings". With "prefer digits" on, "Nine eleven was a tragedy" becomes "9:11 was a tragedy".

## 3 · A recording that stops by itself is thrown away

`AudioRecorder.swift`: lines 333, 348 and 547.

Stop reads `currentTime` to decide whether a take is under one second. `currentTime` only reports while recording. If macOS ends the recording first, for example after a device loss or a full disk, it reads zero, and the whole take is deleted as too short. When macOS reports a failed finish, the app forgets the file's location instead.

**Fix:** measure length from the saved file, and keep any file that holds usable audio.

## 4 · A file import blocks dictation

`TranscriptionService.swift`: lines 9, 176 and 282.

One permit covers the speech engine, and an import holds it for the whole file. A dictation started during an hour-long import waits for the rest of that import.

**Fix:** split imports into chunks and let a waiting dictation go between them. This is the largest change on the list, because chunk joins need care.

## 5 · A missed key release leaves the recording running

`ModifierKeyMonitor.swift`: `reenableTap` (line 310).

macOS can switch off the key listener when the app is slow. Rhino turns it back on but does not check whether the key is still down. If the release was missed, recording continues, the next press is ignored, and only its release stops the take.

**Fix:** when the listener returns, compare the real key state and send the missing release.

## 6 · The cleanup check barely covers short messages

`Utils/CleanupFidelityGuard.swift`: `minimumWords = 12` (line 14).

The word-level checks skip anything under 12 words. Given these invented rewrites, the check accepted all of them:

- "did you eat lunch yet" → "I already ate lunch, thanks for asking!"
- "can you approve the budget" → "I approve the budget"
- "cancel the order" → "confirm the order"

It also accepted "should I send" → "should you send" in longer text. These show what the check would allow, not what the model has been seen to do.

**Fix:** add a check designed for short text. Lowering the limit to 4 words is not enough: it broke an existing test that allows equivalent amounts and list markers.

## 7 · Large dictionaries slow every dictation

`Models/CustomDictionary.swift` (line 113), `DictationPipeline.swift` (line 223).

Every rule rebuilds its search pattern on each dictation, and the pass runs twice. The second pass runs on the main thread, so it can freeze the interface.

| Rules | 50 words | 300 words | 6,000 words |
|---:|---:|---:|---:|
| 20 | 5 ms | 25 ms | 498 ms |
| 100 | 25 ms | 114 ms | 2,290 ms |
| 500 | 139 ms | 636 ms | not run |

These are Linux timings for one pass. A Mac is much faster: the December 14 audit measured 25 ms for 500 rules. The growth is what matters.

**Fix:** cache the patterns and move the second pass off the main thread.

## 8 · Filler removal deletes real words

`Utils/AppPreferences.swift` (line 388). "5 mm wide" becomes "5 wide", "the ER now" becomes "the now", and "Uh huh, that works" becomes "huh, that works".

**Fix:** keep "mm" after a number, keep uppercase "ER", and match "uh huh" before "uh".

## Smaller items

- **Unneeded model warm-up.** `LLMPostProcessor.prewarm()` still loads the cleanup model (about 1.2 GB) for apps that never use cleanup. Open since December 14.
- **The benchmark can hide failures.** `CLI.swift` line 223 turns an engine error into empty text, so a broken file can look like silence.
- **Possible slowdown to check.** The Whisper tiny check rose from about 420–460 ms on December 10 to 559–614 ms on December 14–15. Another build may have been running. Repeat it on a quiet Mac before drawing a conclusion.
- **Microphone start failures.** [PR 118](https://github.com/noahdevkagan/rhino-app/pull/118) fixes the bubble saying "Recording" when the microphone never started. It has merge conflicts and has been idle since November 10.

## Where a stronger coding model helps

Rhino is local-only, so a cloud model cannot improve dictation from inside the app. It can help find and fix bugs like these, and generate harder test sentences. A newer small local model could improve cleanup, but none was compared here. That comparison needs a Mac with the models installed.

## Suggested order

1. Fix 1, 2 and 8 together, with every example above added as a test.
2. Fix 3 and 5, then test on a Mac by unplugging a microphone mid-recording.
3. Fix 6 and 7.
4. Plan 4 separately.
