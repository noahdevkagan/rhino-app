# Rhino macOS audit · December 14, 2026

## Follow-up in the Bucharest workspace

The first four changes are implemented locally. The audit below describes the original 0.1.57 build at `be04333`. Its line numbers refer to that revision.

- **Cleanup.** Both amounts and the exclusion survived in 10/10 targeted comparisons in the Debug CLI, up from 2/10 in the installed release. The recognizer produced identical inputs in both runs. The three new cleanup cases passed with the layout gate on and off, including “The amount is $50.” The known Priya/Maya correction still stays as spoken.
- **Offline use.** The shared loader now checks the installation and calls `loadLocal`. Missing and partial temporary caches failed locally. Both installed Parakeet versions passed speech and silence tests. The dynamic socket check covers Whisper. A static check flags download-capable Parakeet calls outside setup and Settings.
- **Discard and submit.** Automated tests paused cleanup, discarded the active and queued takes, and verified that only the new take reached a private pasteboard. A cancelled engine waiter left the holder alone. The delayed Return requires the same process and focused field. Live microphone capture and insertion into a real application remain untested.
- **Number formatting.** In the optimized Swift probe from section 4, the final implementation produced identical output at all six sizes. A separate standalone probe of the extracted formatting function verified that the transform ran off the main queue and a main-actor task continued to run during formatting.

| Characters | Baseline median | Updated median |
|---:|---:|---:|
| 4,450 | 54 ms | 2 ms |
| 8,900 | 217 ms | 6 ms |
| 17,800 | 884 ms | 12 ms |
| 35,600 | 3,390 ms | 23 ms |

These are three paired trials per size on a number-heavy synthetic transcript. The timings exclude recognition, model cleanup and insertion.

## Original audit

**Keep Parakeet v2 as the English recommendation.** It took a median 69 ms on warm speech clips. The most consequential accuracy loss I reproduced happened after recognition. Cleanup removed a spoken exclusion from 8 of 10 targeted price comparisons. The largest measured UI risk was several seconds of synchronous number formatting on a long import.

## Scope and evidence

I reviewed master `be04333` and ran the installed 0.1.57 release CLI on an Apple M4 with macOS 15.8.3. Runs used fresh `RHINO_PREFS_SUITE` domains, English, local models, history disabled, and synthetic fixtures. I did not use personal recordings. No app code changed.

**Measured** means a release CLI run or an optimized Swift test of the named source. **Code review** means a reachable path I traced without triggering it in the GUI. I did not time a real microphone, Bluetooth connection, or hotkey-to-paste cycle. I ran the static hygiene checks, not a full Xcode build, XCTest suite or network capture.

## 1 · Protect short messages from meaning changes

**Measured with Parakeet v2 and the installed Qwen 2.5 1.5B model.** I rendered five deliberately similar comparisons in both Samantha and Daniel. All ten transcripts contained both values and “not” before cleanup. Eight lost the exclusion afterward. The two that kept it started with a misheard “Hijo sent”. This is a targeted failure case. It cannot estimate the rate across everyday dictation.

I confirmed these two with separate `Rhino transcribe` runs on identical audio, switching only AI cleanup. Smart formatting and the layout cue gate were on, spoken edits off.

| Cleanup off | Cleanup on |
|---|---|
| Hi Joe send $15.05 not $50.15 thanks. | Hi Joe, send $15.05, thanks. |
| Hey Sam can you send $15 not $50 thanks | Hey Sam, can you send $15, please? |

To reproduce the ten comparisons, render each line with both voices using `say -v VOICE -o clip.wav --data-format=LEI16@16000 "TEXT"`. Compare the `bench` text with the same text passed through `cleanup --stdin`.

| Spoken input | Voices losing the exclusion |
|---|---:|
| Hi Joe send fifteen dollars and five cents not fifty dollars and fifteen cents thanks | 1/2 |
| Hey Sam can you send fifteen dollars not fifty dollars thanks | 2/2 |
| Hi Joe send fifteen dollars not fifty dollars thanks | 1/2 |
| Hey Joe send fifteen not fifty thanks | 2/2 |
| Hey Sam send fifteen dollars not fifty thanks | 2/2 |

[CleanupFidelityGuard.swift](../OpenSuperWhisper/Utils/CleanupFidelityGuard.swift#L36) accepts inputs below 12 words without checking word changes. Longer inputs discount numbers and can lose a single word. [LLMPostProcessor.swift](../OpenSuperWhisper/Utils/LLMPostProcessor.swift#L193) checks number representation only for “Keep as spoken”. A greeting triggers cleanup even for a tiny message. Adding commas around “not $50.15” happened to preserve it, so include both punctuation variants in tests.

**Fix** — Compare the accepted text immediately after spoken edits with the proposed general cleanup. Require negation and the ordered values, signs, currencies and percentages to survive at every length. Allow equivalent formatting and new list markers. Fall back to the pre-cleanup text when uncertain. A narrow offline check for dropped numeric literals and “not” flagged all eight losses. The current 12 cleanup fixtures produced no flags. Checking before spoken edits would also block legitimate corrections such as “9, no wait, 10:30”.

**Regression coverage** — Add the two rows above to the cleanup suite with the cue gate on and off. Run the existing cases both ways too. Both settings passed 11 of 12 cases here. The known “Invite Priya, I mean Maya” gap stayed unedited. With optional spoken edits on, “The amount is $15, actually make that $50.” became just “$50.” in three fresh processes. Check that the surrounding clause survives as well as the new value.

## 2 · Keep runtime Parakeet loading offline

**Code review, high priority under Rhino's local-only rule.** [Launch](../OpenSuperWhisper/RhinoApp.swift#L230) calls [preloadEngine](../OpenSuperWhisper/TranscriptionService.swift#L222) after onboarding. If a selected Parakeet cache is missing or incomplete, the [shared cache](../OpenSuperWhisper/Engines/ParakeetModelCache.swift#L35) calls `AsrModels.downloadAndLoad`. Dictation and live preview use this cache too. Recording prewarm has a separate installation check that does not cover launch or transcription.

I inspected the pinned FluidAudio 0.18.6 source locally. In `AsrModels.swift` lines 716–793 and 835–862, a cache miss enters the download path. In `ModelHub.swift` lines 350–375, an incomplete bundle causes a download unless offline mode is set. `HFClient.swift` defaults that flag to false. This can request model files without a Download click. I found no indication of audio or text upload. I left installed caches intact.

**Fix** — Validate bundle completeness, then use FluidAudio's local-only `AsrModels.loadLocal(from:version:)` off the main thread. Verify v2/v3 vocabulary compatibility and compute placement. Surface a repair action for missing files. Keep download-capable calls in explicit setup and Settings flows. Test launch, preview and transcription against missing and partial temporary caches with downloads trapped. The [dynamic hygiene test](../tests/hygiene/run.sh#L96) currently selects only Whisper.

## 3 · Make discard and submit reliable

**Code review.** The optional [trash button](../OpenSuperWhisper/Indicator/IndicatorElementView.swift#L71) remains active during decoding. [DictationPipeline](../OpenSuperWhisper/DictationPipeline.swift#L168) checks discard after recognition, then awaits cleanup at line 227 and proceeds directly toward insertion. Discard during that wait can still paste, submit and save. The error path can also save a cancelled clip as a failure. The shared discard flag stays set until the queue empties, so a fresh take enqueued meanwhile can disappear.

- Cancel by job ID or generation. Recheck after each suspension before clipboard writes, insertion, Return, failure handling or history. Test with cleanup paused, discard A, enqueue B, resume A. Only B should appear, exactly once.
- Scope engine cancellation to the owner. [File imports](../OpenSuperWhisper/TranscriptionQueue.swift#L52) and [dictations](../OpenSuperWhisper/DictationPipeline.swift#L70) both cancel the shared service, even when the other job holds its permit. Test cancelling a waiting import during active dictation and vice versa.
- [Auto-submit](../OpenSuperWhisper/DictationPipeline.swift#L269) posts Return 120 ms after dispatching paste. [Insertion](../OpenSuperWhisper/Utils/TranscriptInserter.swift#L82) reports dispatch, without confirming receipt. Recheck the process and focused field before Return and suppress it on focus change or cancellation. Keep ordinary paste behavior separate. Test a focus switch during the delay with a fake event sink.

## 4 · Cut time spent formatting imports on the main thread

**Measured in isolation.** [TranscriptionService](../OpenSuperWhisper/TranscriptionService.swift#L356) runs number formatting synchronously on the main actor after the engine returns. [NumberCompaction.isProtected](../OpenSuperWhisper/Utils/NumberCompaction.swift#L308) scans the entire transcript for idioms for each candidate. Other checks repeatedly copy and search growing prefixes and suffixes. The engine's inference timing excludes this work.

| Input characters | Number phrases | Current median | Compute idiom matches once |
|---:|---:|---:|---:|
| 890 | 10 | 4 ms | 2 ms |
| 4,450 | 50 | 94 ms | 68 ms |
| 8,900 | 100 | 347 ms | 179 ms |
| 17,800 | 200 | 973 ms | 486 ms |
| 35,600 | 400 | 3,995 ms | 2,085 ms |

I compiled the current source and a temporary variant with `swiftc -O`. Each row is the median of three paired runs of Smart formatting on the sentence “The team will handle seven items during the next review and email the summary by Friday. ” repeated as shown, including the trailing space. The variant reused the idiom match list within the spelled-number pass. Outputs matched on every run. This stress case shows scaling on number-heavy imports. The prototype still scales poorly.

**Fix** — Move pure formatting off main with a snapshot of the preferences. Compute protected spans once per unchanged input, walk them in order, restrict lookaround to relevant neighboring tokens, and build the output in one pass. Measure main-thread responsiveness as well as elapsed time. Preserve Unicode, identifiers and idioms. Also test the [meridiem regex](../OpenSuperWhisper/Utils/NumberCompaction.swift#L46). It turned “We meet at 4 p.m. Then we can talk.” into “We meet at 4pm Then we can talk.” Keep the sentence boundary while retaining “10:30am sharp”.

## 5 · Avoid unnecessary model work

**Code review.** [Recording start](../OpenSuperWhisper/Indicator/IndicatorWindow.swift#L179) warms Qwen on every ordinary take with cleanup enabled and installed. [Processing](../OpenSuperWhisper/Utils/LLMPostProcessor.swift#L85) later skips it entirely for verbatim targets such as Conductor, ChatGPT and Terminal. Every prewarm resets the [five-minute idle timer](../OpenSuperWhisper/Utils/LLMCleanup/BuiltInLlamaBackend.swift#L57). Pass the captured bundle ID into prewarm and share the verbatim predicate. Preserve Command Mode and unknown targets. Verify a terminal-only session never loads the model or extends its lifetime. This should save memory and work. I did not measure a paste-time gain.

[Engine selection](../OpenSuperWhisper/TranscriptionService.swift#L79) also validates Cohere and both Parakeet installations on main before checking the warm engine, even for Whisper. Limit fallback probes to Cohere and keep full validation before a real load. Preserve retry after repair. Record the actual engine in history. At line 350 a Cohere fallback still takes the selected Nano label from preferences.

## 6 · Use the dictionary for names and measure its cost

**Measured.** I rendered “Please share the NAME report with our team before Friday.” with Samantha and Daniel for AppSumo, TidyCal, SendFox, GrowthBook, Klaviyo, Calendly, PostHog, GitHub, Airtable and HubSpot. Scoring required exact casing and spacing. On Parakeet v2, **4/20** matched with an empty dictionary and **17/20** with just the ten canonical names as both trigger and replacement, sound-alikes on. No mishearing aliases were supplied. Klaviyo missed twice and Airtable once. These are selected names and synthetic pronunciations.

Make it easy to teach or import names before the first mistake. Keep the real-word protection for “irritable” versus Airtable. Median engine postprocessing was 0, 1, 4 and 25 ms at 0, 10, 100 and 500 rules respectively, padding with unique ExampleBrand identifiers. The GUI [runs the dictionary again](../OpenSuperWhisper/DictationPipeline.swift#L230). Cache compiled [trigger regexes](../OpenSuperWhisper/Models/CustomDictionary.swift#L99), reapplication eligibility and [phonetic keys](../OpenSuperWhisper/Models/SoundAlike.swift#L227) per dictionary revision. Check ordered rule behavior and ambiguous matches before changing it.

## Benchmark details and a test blind spot

I used `tests/asr/gen_audio.sh`, 16 kHz mono WAV conversion and `Rhino bench`. Each configuration processed six rounds of four speech clips (4.4–10.7 s) plus digital silence in one process. Warm figures exclude the first round and silence, leaving 20 observations per configuration. P90 uses nearest rank. First-file times are individual observations of the same message on two separate process launches. Device caches were left intact.

| Engine | Warm median | Warm p90 | First file | Relaunch first file |
|---|---:|---:|---:|---:|
| Parakeet v2 | 69 ms | 87 ms | 653 ms | 590 ms |
| Parakeet v3 | 82.5 ms | 108 ms | 16,333 ms | 627 ms |
| Cohere Nano | 467.5 ms | 588 ms | 12,320 ms | 4,882 ms |
| Whisper tiny.en | 161 ms | 190 ms | 8,668 ms | 396 ms |

All four made one normalized error in 122 unique reference words, “lunch” → “launch”, and returned no spoken words for valid silence. These four sentences cannot rank general accuracy. The CLI includes engine loading on the first file and excludes cleanup, recording stop and insertion. Large first-run differences warrant tracking first use separately from warm inference. For the GUI, record local elapsed times from release through recorder stop, engine wait, recognition, formatting, cleanup and paste dispatch. [Recorder stop](../OpenSuperWhisper/AudioRecorder.swift#L318) still waits synchronously on the recorder queue.

**Reproduced false pass.** In a temporary copy of the five fixtures I replaced `silence.wav` with the four bytes `bad\n`. The [bench CLI](../OpenSuperWhisper/CLI.swift#L221) swallowed the read error and returned empty text carrying the preceding clip's 4.4 s duration and 73 ms inference. The [Parakeet scorer](../tests/parakeet/score.py#L56) passed it as silence. Clear timings per run, return an explicit per-file error and fail scoring on errors or missing required stages. Keep valid digital silence as a positive control.
