# HANDOFF — session seed

Auto-injected into every Claude session in this repo (SessionStart hook in
`.claude/settings.json`). Rewritten by `/handoff` at the end of a session.
Keep it short: current state, outstanding work, and the prompt to start from.
The durable "why" behind choices goes in `decisions.md`, not here.

## Current state (2026-09-11, taipei workspace: customer-feedback triage → fixes)

### Mouse+Rhino Sync in Rhino (2026-12-11, branch sync-rhino, draft PR, bet #155, PR 4 of the stack)

Settings → Sync: code sign-in, Stripe Checkout + /api/me poll, recovery-key unlock or setup, upload of completed
dictations (text + date/app/words/model, never audio) sealed in MeetMouse's format with app "rhino", backfill,
retry queue with persisted backoff, explicit deletes propagate (queued even while off), restore on a new Mac.
Code: `OpenSuperWhisper/Sync/` (SyncCore = MeetMouse crypto verbatim + ledger/cursor/restore; SyncService; SyncManager;
SyncSettingsView). Why: decisions.md 2026-12-11. Gates: build, tests/sync (MeetMouse vectors byte for byte), hygiene
(SyncService allowlisted; Sync checked meetmouse.com-only, not on by default, no audio).
Review fixes in (decisions.md 2026-12-11 "Sync review fixes"): delete during in-flight upload, envelope 404 waits
(`.resetElsewhere`, "Set up again" is the only way to make an envelope), user-initiated deletes only, restore respects
history-off + retention, expired session in setup → sign-in step, play/regenerate hidden on restored rows, modelUsed in
the signature, stronger hygiene default-on check. Homepage copy qualified (title, hero, FAQ, about, "no account needed").
Untested: the UI was never clicked (including the new reset section); no run against a local Worker
(`RHINO_SYNC_API_BASE_URL=http://127.0.0.1:8787`). MeetMouse sync-web has the same envelope-404 race (not fixed there).
Still to do:
- Hand test against a local Worker from the meetmouse sync-web stack: sign in, trial, set key, upload, delete, restore on a clean profile.
- Worker: no change made. MAX_LIVE_ITEMS (50,000) counts across apps; a per-app cap is a small follow-up PR (`sync-rhino-worker` on sync-web).
- Web app: no Dictations tab yet (items with app "rhino" are ignored by the web view); follow-up.
- Website copy: homepage qualified (title, hero, FAQ, about); still absolute: page.tsx h1 "nothing leaves your Mac" and :321, layout.tsx:46/:61, download/page.tsx:26, best/page.tsx:90, vs/wispr-flow:48, best/offline:39/43, lawyers:40/151,
  doctors:50/124, competitors.ts:35, superwhisper:20/91. `npm test` in website not run (node_modules not installed in this worktree).
- Open: pairing from MeetMouse (its pairing seals the items key, not the account key) — v1 is recovery key only.

### 2026-12-21 — Audit and text-rule fixes (branch claude/dazzling-wozniak-40nxck)

[Audit](docs/performance-audit-2026-12-21.md): findings 1, 2 and 8 are fixed with tests (decisions.md 2026-12-21).
Written on Linux; Build Check builds and unit-tests it but skips the asr and latency suites, so run `./Scripts/push-gate.sh` on a Mac before release. No PR, no release.
Findings 3 and 5 are coded too: a take macOS ended early is measured from its file, and a trigger released while the
event tap was off is noticed when it returns. Hand-test in Rhino Dev: unplug a USB mic mid-take, then stop (the words
before it should land); then ordinary Fn holds, taps and double-tap lock.
Known gap: the bubble still says Recording after macOS ends a take, so words after that point are lost.
Outstanding, in order: short-text cleanup check (6), dictionary caching (7), imports blocking dictation (4).

### 2026-12-15 — Long dictations and Italian output (dubai)

Whisper now uses internal timestamps across 30-second windows. The standalone
`bash tests/asr/long-italian.sh` check recovered every missing phrase at both
offsets with Large v3 Turbo. One substitution remains in each (mappa → matta).
Settings → Output → Text cleanup now offers Verbatim, Format only and Clean up
with AI. Existing AI opt-outs stay verbatim. Format only supports English and
Italian. Italian Settings, search and punctuation practice are localized.

Verified five native Settings panels in Italian and all seven gate suites.
XCTest reported 932 passed, 8 skipped and no failures.
Latency was 814 ms median during another build, then 656 ms in isolation.
Still to hand-test with real speech in Claude and WhatsApp. No release cut.

### 2026-12-14 — Implement four audit fixes (bucharest)

Implemented the first four recommendations from the [0.1.57 audit](docs/performance-audit-2026-12-14.md).
Cleanup checks ordered numbers and negation after spoken edits. Runtime Parakeet loads
are local-only. Cancellation belongs to the active job, and delayed Return requires the
same process and focused field. Formatting runs off main with bounded context scans.

The Debug build passed 924 unit tests with 8 skips and all seven gate suites.
On synthetic clips, 10/10 price comparisons retained the exclusion (previously 2/10).
The 35,600-character formatting probe took 23 ms (previously 3,390 ms).
The known Priya/Maya correction remains. Still to hand-test in Rhino Dev with a real
microphone and target app — discard during cleanup, change focus during auto-submit,
then verify the next recording pastes once.
Review fixes: auto-submit compares only the app when its focused field is unreadable
(Messages, Electron), and a discard after the paste skips only Return, not history or the word count.

### "3-4 s before the bubble pops up" report (2026-12-09, branch claude/new-session-rstcw8)

Scott Rivers (ex Wispr Flow, version and mic unknown): holds Fn, waits 3-4 s for the bubble. By design the mic starts
on the press and the bubble shows ~0.2 s later, so the likely cause is main blocked at take start (decisions.md
2026-12-09). Done: level-meter AVAudioEngine setup moved off main (`MeterTap` in SpectrumAnalyzer.swift); press-to-bubble
delay tallied in every build (`BubbleDelays`) and appended to the feedback email; bubble/chime settle 200 → 150 ms. Not built or run on a Mac (CI only).
Still to do: ask Scott for version, Mac model, microphone (AirPods/Bluetooth?) and whether it is every take or the
first after a pause; hand-test the meter bars, a quick tap and Fn+↑ (no bubble flash at 150 ms) in Rhino Dev; after he updates, read the delay line in
his feedback email. Not touched: live-preview engine start and media pause still run on main.
Code review fixes in (decisions.md 2026-12-10); Build Check green on fb25dbc. "Stage 0.1.57" is on this branch with a PR to
master: MERGING THE PR CUTS THE RELEASE (auto-release). Do the Rhino Dev hand test first.

### Cohere Nano opt-in engine (2026-12-08, branch cohere-nano-model, draft PR, bet #154)

FluidAudio 0.18.6 plus a third engine `cohere` (CohereEngine.swift). It is offered in Settings → Models
(engine card, download about 530 MB) and in the menu-bar picker once installed. It runs in verbatim
mode on CPU+GPU. See decisions.md 2026-12-08.

Done:
- Parakeet gate passes on 0.18.6.
- Accent and synthetic bench numbers are in the PR.
- Review fixes (2026-12-09): strict ready-to-load check, Parakeet fallback + notice, idle release,
  progress to 100%, no throwaway load, download cancel race. Long-clip latency is in the PR.

Not done:
- GUI by hand: the download row, the engine card, selecting Nano, and a real mic dictation.
- Next: once FluidAudio ships #1243, bump it and switch Nano to the ANE.

### Rhino Wrapped card (2026-11-20, branch rhino-wrapped, draft PR)

Home card at the bottom of the header, directly above History: 8 fun stats from local history + Share
(PNG with invite link, share menu with Copy Image). Under 10 dictations it shows locked: "N of 10" +
progress bar, a "Try one now: hold <key> and say ..." row, greyed "?" tiles, no Share. Code:
RhinoWrapped.swift (stats + locked helpers, unit-tested), RhinoWrappedCard.swift (cache, card, locked card,
share). See decisions.md 2026-11-20. Unit tests pass; card and locked card rendered in light and dark.
Rhino Dev relaunched on this build (6 dictations, so locked at 6 of 10). Not done: a click on Share →
Messages/Copy Image by hand.

### Fn "on, then off" report (2026-11-18, branch claude/wonderful-ride-ngw9x9)

Sylvain (0.1.51): Fn capture flashes on then off, must press again. Likely a chord discard (decisions.md 2026-11-18).
Done: chord window 1 s → 0.3 s timed from the physical key; discards logged + counted in release; count appended to the
feedback email. Not built or run on a Mac (CI only). Still to do: ask Sylvain whether he holds or taps and what keyboard
tools he runs; after he updates, read the count in his next feedback email; hand-test Fn+↑ and a slow Fn+↑ in Rhino Dev.

### AppSumo code entry (2026-11-17, branch appsumo-redeem-fixes, draft PR)

Buyers redeem on /appsumo but never type the code into Rhino. Done: /appsumo Unlock is quiet until
Download is clicked; the paywall puts the code field first, with a placeholder for both formats; there is a one-time
"Bought Rhino on AppSumo?" prompt at launch (usage.codePromptShown); and the menu bar has "Enter AppSumo code…" /
"Rhino Unlimited ✓". Unit tests and snapshots pass. Still to check: the real prompt after onboarding on a fresh install,
that a background launch does not steal keystrokes, and focus landing in the field from the menu item. See decisions.md 2026-11-17.

### Accuracy gate suites (2026-11-11, branch gate/accuracy-suites)

Why: the push gate only tested whisper tiny on synthetic speech, so a broken
Parakeet or a cleanup regression could ship (top recommendation from the
2026-11-11 audit; docs/performance-audit-2026-10-05.md §5).

Done:
- `tests/parakeet/` (run.sh + score.py): reuses tests/asr's synthetic clips,
  runs `Rhino bench` with Parakeet v2 and v3 (whichever are on disk; never
  downloads; fails if neither is). Bars allow one miss per case; budget is on
  engine inference time (stages.infer_ms ≤ 1000 ms), not wall time, because
  the first clip pays a one-time Core ML warm-up (~15 s on a fresh build).
  `"No speech detected in the audio"` is the engine's no-speech sentinel
  (AppPreferences.noSpeech), not a hallucination. **Passes on M4**: WER 0% on
  three cases, 5.9% on `short` ("lunch"→"launch", same as tiny), ~90–140 ms.
- `tests/cleanup/` run.sh + cases.json (11 cases: the audit-3 harmful
  rewrites, instruction/question bait, lists, spoken edit, "million", brand
  names). Runs `cleanup --stdin` with cleanupOnlyWhenNeeded OFF so the model
  runs every time; symlinks the installed app's Qwen gguf into Rhino Dev's
  llm-models (dev folder was empty). Checks fidelity AND effect, because the
  guards turn a broken model into "unchanged text" that a harm-only test passes.

- `tests/cleanup/score.py`: phrase/layout checks + content-word diff (fail
  at 2 dropped or 2 invented), guard rejections attributed per case. Outputs
  are deterministic. 8/11 pass; 3 are `known_gap` (print every run, don't
  block): draft-prompt and invented-words (the audit-3 rewrites still reach
  users: CleanupFidelityGuard's floors of 4 dropped / 3 invented are too loose
  for short dictations) and spoken-edit (correction not applied). Mutation
  checks pass for both suites (incl. "model returns input unchanged" → fails).
  Docs: tests/README.md, AGENTS.md map, decisions.md 2026-11-11.

PR #124 open (gate/accuracy-suites).

Guard fix (branch guard/short-dictations, on top of #124): under 40 words,
reject on 1 unexplained invented or 2 unexplained dropped content words
(joins, word forms, completed fragments explained). Replayed on 116 real
history clips (Parakeet v2 → cleanup, model on every one): only 1 output
changed, a rewording now rejected. Both audit-3 gate cases now enforced.
Replay data lived in the session scratchpad, NOT in the repo: `.context/` is
not gitignored in ~/rhino-app (it was in the Conductor workspaces), so never
put transcripts there. Remaining known gap: spoken-edit.

Agreed follow-ups from the same audit (Noah wants both):
- **Idle unload without the 5-min cliff.** The unload exists to free RAM. The
  weights are mmap'd (LlamaContext.swift:138 use_mmap = true), so they are
  clean file-backed pages macOS can drop on its own; the dirty memory is the
  context/KV cache. Measure footprint of each, then: keep the model mapped,
  free only the context on idle (cheap to rebuild), and unload the model only
  on a DispatchSource memory-pressure warning. 56% of Noah's dictations were cold.
- **Auto-teach the dictionary (Noah loves this; "too lazy to go into the app").**
  After a paste, watch the focused field via Accessibility for ~30 s (Rhino
  already reads text around the cursor). If the user retypes a word Rhino just
  typed (Apsumo → AppSumo), add a dictionary rule automatically with a small
  "Learned AppSumo · Undo" toast. Also seed from Contacts names and capitalized
  words visible near the cursor. All local.

### One-click model setup + first-dictation practice (2026-11-10, branch crxnamja/ux-bugs-security-audit)

Plan: model step's footer button becomes "Download <model> and finish" while no model is on disk
(click-only download, progress above the button, then the normal Finish verify); a new fourth
onboarding step ("Try it") has a focused text box for a real dictation with Skip always visible and
Done after text lands; Home empty state teaches "Hold {trigger} in any app, speak, release".
State: implemented, unit tests in OnboardingOneClickSetupTests. ShortcutManager is armed at app
init, so the hotkey is already live in onboarding (no hotkey/pipeline change). Outstanding: a real
dictation into the practice box (not tried: no mic), PR review, merge. Parakeet size not shown
(catalog has no size for it).

### Benjamin: ⌘V after a dictation pastes the dictation again (2026-11-10, branch claude/dreamy-sagan-bfolm7)

Benjamin copies something, dictates a comment, then ⌘Vs the copy after it; inside 0.1.45's 5 s
restore window that pasted the dictation twice, so he went back to Wispr Flow. Fix:
`UserPasteWatcher` (event tap, on only while the clipboard is borrowed) sees his ⌘V and
`ClipboardUtil.restoreBeforeUserPaste` puts his clipboard back before the app gets the key. See
decisions.md. Unit tests written, not run (Linux session): CI Build Check is the gate. Not done:
try it in Rhino Dev (copy a link, dictate into a GitHub comment in Chrome, ⌘V right away; then
check dictation still lands on claude.ai), release, reply to Benjamin.

### Long messages stay one block (2026-11-05, branch crxnamja/dxwa1)

The cleanup model stops laying out messages past about 500 characters. Plan: `MessageLayout` adds
greeting line, paragraphs and sign-off block in code after the model passes; such messages skip the
model unless they carry a list cue. See decisions.md. Unit tests pass and it was replayed through
the dev build with and without the model. Uncommitted. Not done: a real dictation pasted into Slack
(including inside a bullet), commit, PR, release.

### Jacek: 2 GB while idle (2026-11-04, branch crxnamja/screenshot-fix-status)

Whisper now leaves memory after 5 idle minutes and reloads at recording start; the cleanup model no
longer loads at launch; engine loads are deduped. Parakeet stays loaded (no measurable gain). See
decisions.md for numbers. Push gate passed; PR open from this branch. Not done: real hotkey
dictations in Rhino Dev (feel the ~2.7 s reload after idle), merge, release, correct Noah's reply on
AppSumo (https://appsumo.com/products/rhino/questions/high-memory-usage-1562602/; it said "defaults
to not on", which was wrong; ask whether Jacek still sees 2 GB after 5 idle minutes).

### Deepak: dictation into claude.ai pastes the old clipboard (2026-10-29, branch claude/gallant-knuth-rz292w)

Since 0.1.41 "Copy to clipboard" defaults off, so every paste borrows the clipboard and the
fixed 1.0 s restore beat Chrome's late ⌘V on claude.ai: the old clipboard got pasted, history
had the text. Deepak confirmed both: ⌘V after a failure gives his old clip, and Copy to
clipboard on works. Fix: `ClipboardUtil.borrowForPaste` serves the text lazily and restores
0.25 s after the first read (never before 1.0 s), 5 s if nothing reads. Unit tests written,
not run (Linux session): CI Build Check is the gate. Not done: try it in Rhino Dev on
claude.ai in Chrome, release, tell Deepak he can turn Copy to clipboard back off.
Superseded 2026-11-05 (#111): text is written up front and restored on a fixed 5 s timer; see decisions.md.

### Steve: Sentence case switch + "Hi Steve" comma (2026-10-28, branch claude/nice-ptolemy-ggiqsu)

0.1.41's caret-context fix never runs in Gmail-in-a-browser (AX hides the text), so Steve saw
no change. Added Settings → Output → Capitals → Sentence case (default on; off =
lowercase phrase, no closing period when context is unknown). See decisions.md 2026-10-28. Unit tests written, not run locally
(Linux session): CI Build Check is the gate. Not done: try it in Rhino Dev in Gmail/Chrome,
release, reply to Steve. Brit mode: Settings → Output → Language → Brit mode = British spelling
(`BritishSpelling`) + "Hi Steve" no comma (`GreetingComma`); default on for GB/IE/AU/NZ/ZA.

### Simpler Cleanup + AI cleanup on by default (2026-10-19, istanbul — PR #98 open)

Cleanup settings cut to three rows (Smart formatting folded into AI cleanup).
Plan: `aiPostProcessingEnabled` defaults on; onboarding drops the 1 GB add-on
card; a Home banner offers the one-click model download after 5 dictations or
the first list/email dictation (`CleanupOffer`). Download stays click-only.

### Double-tap bubble flicker (2026-10-19, kampala — implemented locally)

Double-tapping the trigger popped the bubble up, hid it, then showed it again.
Now any press on a take shorter than 1s (too short to keep) locks hands-free
instead of stopping. A hold released before 1s waits 0.35s for the second tap,
then discards the take (review fix: a plain stop after the wait could cross 1s
and transcribe it).
See decisions.md. Validation: app build plus 16 focused unit tests
(.context/doubletap.xcresult). Not yet done: trying it by hand in Rhino Dev,
full push gate, commit, PR.

### Imported-file timestamps (2026-10-14, honiara — implemented locally)

Settings → Output → Imported files → Include timestamps (default off) adds
[HH:MM:SS.mmm → HH:MM:SS.mmm] ranges to imported audio/video transcripts and
file reruns. Whisper keeps original audio time; Parakeet groups timed tokens
without splitting words. Dictation and its reruns stay plain. Formatting never
edits the time range. Imports keep their identity when the original is missing
and retained audio is used. Existing transcripts need a rerun to add times.

Validation: app build, 13 focused tests (including real Whisper tiny audio and
Parakeet v2 on a 42-second file with five seconds of leading silence), native
settings render, static privacy hygiene and diff check passed. Parakeet plain
and timed text match exactly; later chunks keep absolute times. No full push
gate, GUI file-drop walkthrough, install, release, commit or push. Evidence:
.context/timestamps.xcresult, .context/parakeet-timestamps.xcresult,
.context/timestamp-settings.png, .context/timestamps-hygiene.log.

Review follow-up (2026-10-15): Whisper timestamp mode now runs the same
trailing-hallucination trim as plain text (it skips VAD, so a file ending in
silence could gain a timed "Thank you."). 21 focused tests pass
(.context/timestamps-trim.xcresult). Deferred: timestamp prefixes count as
~3 words per line in the row word count and Home stats; cosmetic, imports only.

### Prefer digits widens (2026-10-13, helsinki — PR #91 open)

Steve Swindon email: "Prefer digits" still types numbers as words. Formatter
from #67 ships in 0.1.31+ and works for plain counts; what stays words are
years ("twenty twenty five"), clock times ("ten thirty"), digit runs (phone
numbers), "a hundred people", "fifteen hundred", and ordinals. Plan: treat
Prefer digits as the explicit opt-in and widen only that mode, Smart unchanged:
1. parser accepts 10–99 before "hundred" (digits only);
2. fallback when the phrase is not one number: time (first 1–12, rest 10–59
   → 10:30), year (first 10–29, rest 10–99 → 2025), digit run (all single
   digits → 5551212);
3. "a/an + magnitude" converts when followed by a plural noun/of/percent
   ("a hundred people" → 100 people); "a million dollar idea", "thanks a
   million", "a hundred times better" stay;
4. ordinals: compound always ("twenty first" → 21st), lone only beside a
   month name ("October third", "third of October").
Done: 22 NumberCompaction tests pass (3 new), full push gate passed, PR #91 against
master. Not installed or released; reply to Steve pending his version and an example.

### Live caption clipping (2026-10-12, dakar — PR from crxnamja/parakeet-v3-black-box-fix)

Reproduced the customer's rectangular crop on macOS 15.7.9: live captions stayed
inside the initial 87×34pt panel. Replaced geometry preferences with direct
onGeometryChange observation; measure ideal height outside the flexible frames;
let captions share available width so scaled controls remain visible (300pt cap
when the bubble hugs its content). Preserves manual/non-animated window sizing
and the macOS 26 recursion guard.

Validation: app builds; all 22 indicator tests pass (layout, lifecycle, recursion,
new caption expansion/growth/shrink and scaled-controls/notch cases). Original
source fails the new expansion/growth check. Rendered snapshots checked visually;
static privacy hygiene passes (dynamic egress skipped). Evidence: `.context/`
`caption-baseline.xcresult`, `caption-final.xcresult`, `caption-final-images/`.
No real microphone/model run, macOS 26 live check, install or release. Existing
Dev app from stuttgart remains running.

### Media playback default + browsers (2026-10-12, stuttgart — PR from crxnamja/music-playing-fix)

Live-test plan (latest user request): test Chrome YouTube using signed dev app,
verify native pause/resume and already-paused behavior, record evidence.
Oct 12 14:32 follow-up: user said try now; live public Chrome YouTube still
failed to pause (playing 231.79s before, 236.81s/239.74s during recording).
Cancelled recording with Esc and closed test tab 1464413995 (browser 1).
Chrome replied error 12 on every execute command even after native menu click.
Chromium error_applescript.h confirms 12 = kJavaScriptUnsupported (disabled).
Cannot claim Chrome live verification passed. Safari passed; 47 native and 18
browser regression tests passed. Dev app remains open, idle. No release/push.

User requested pause while dictating, resume afterward, default on, including
browser audio. Music/Spotify use addressed Apple Events and fresh track/position
checks. Chrome/Safari use local JavaScript against exact HTML media elements;
per-recording UUIDs stay inside tabs, so moves/reordering cannot resume unrelated
media. Changed source, navigation, seeking or manual playback invalidates restore.
Existing stored off choices survive. Stop/cancel, capture failure and normal quit
restore; late starts after quit are rejected. No private MediaRemote or app network.

Requires per-app Automation permission; Chrome/Safari additionally need Allow
JavaScript from Apple Events. Settings explains setup. Until granted, leave media
alone. Firefox, cross-origin embeds, Web Audio-only players, closed shadow trees
and sites refusing play are unsupported. Native code never receives page URLs,
titles, contents or media metadata. See decisions.md for rationale and limits.

Validation: app build, 46 focused native Xcode tests, 18 real HTML-media tests in
isolated offline Chrome, static privacy hygiene and plist checks passed. Browser
suite: tests/browser-media/run.sh (Swift + Node + Chrome; no user's profile).
Logs: `.context/browser-native-tests.log`, `.context/browser-dom-tests7.log`,
`.context/browser-build.log`, `.context/browser-hygiene.log`. Embedded WKWebView
fixtures and Chrome virtual-time tests had media-process hangs; final suite uses
real-time CDP pipes and fake OS audio output. No test windows or TCP server.

Live verification on Oct 12: signed Rhino Dev GUI recordings exposed native browser
Apple Event error -1700. Fixed all-elements selector from `enum` to `abso`.
Safari now verified with local audio fixture: recording pauses playing media,
normal stop and Esc cancellation resume it, already-paused control never starts.
Observed four pause/resume cycles (18:15:55–18:22:28 UTC); local fixture closed.
47 focused native tests now pass, including the Apple Event selector regression.
Logs: `.context/live-media/native-tests.log`, `.context/live-media/playback.log`.
Chrome live check remains incomplete: initially JavaScript denied (error 12),
menu setup attempted, then native Chrome events timed out (-1712) while its menus
were active/changing. Public YouTube test tab closed. Browser tool rejected local
file navigation, so no workaround used; public YouTube was the safer alternative.
User approved microphone, Accessibility, Automation and browser JS settings.
Safari JS setting verified enabled; Automation settings show Chrome/Safari on.
Dev mic works; dev Accessibility still stale despite adding this workspace app.
Dev quit normally after testing. No release, install, commit or push.

### Dictionary split-name corrections (2026-10-12, tallinn-v1 — PR)

Adzviser screenshot: SoundAlike now permits near-miss pairs when a component
is not a real word, with the existing phonetic/distance/ambiguity guards.
Explicit aliases tolerate joining/splitting and horizontal spacing. Real-word
pairs and distant errors still need teaching; all seven screenshot variants
work as explicit rules. No model or network change. Not installed or released.

Validation: 42 isolated XCTest cases pass; original source fails eight new
assertions. Initialized the pinned submodules and resolved Swift packages;
full push gate passed (app build, unit tests, ASR, latency, static/dynamic
privacy, release and smoke). Gate benchmark recorded. Evidence:
`.context/dictionary-check/` (tests.log, baseline.log, push.log).
Reviewed and pushed on crxnamja/cleanshot-help; opening PR against master.
No live customer-audio verification; broader real-text evaluation remains
useful before release.

Review fix (0764c1f, pushed; gate passed): fuzzy pairs no longer swallow a
following "a"/"I", and a joined taught alias ("ad visor") no longer rewrites
the real word "advisor". 44 isolated tests pass; the two new tests fail 6
assertions on the pre-fix source (`.context/dictionary-check/tests-review-fix.log`).
Merged master (bulk dictionary import, #88) into the branch afterwards.

### Bulk dictionary (2026-10-12, mumbai — implemented locally, Dev open)

Follow-up: Noah asked to see the actual flow in Rhino Dev. Implementation plan:
add a bulk-paste sheet to the shared dictionary editor; parse one/two tab-separated
columns; review correct spellings and optional mishearings with validation;
merge into existing rules without losing IDs/alternates; add focused import
tests; build and launch this workspace's Debug app and open the paste flow.
Keep preview/sample input unsaved so the real dictionary stays under user control.

Implemented in `DictionaryBulkImport.swift` and `DictionaryBulkImportView.swift`,
opened from the shared badge editor. Build and 25 focused dictionary tests pass;
static hygiene passes (dynamic egress skipped). Live native paste → review → Back
verified. Rhino Dev is running from this workspace, with Klaviyo/SendFox/Ilona
entered in the paste sheet but NOT saved. Screenshots: `.context/bulk-dictionary-dev-paste.png`
and `.context/bulk-dictionary-dev-review.png`. Native changes are uncommitted;
PR #88 still contains only the earlier design proposal. No full push gate or release.

Plan: export the latest interactive mockup into `docs/mockups/`, include a
preview and concise review notes, verify the paste/review flow, and commit/push
a design-only PR against master so Noah can review on another computer.
Export and review notes are ready in `docs/mockups/bulk-dictionary/` with a
standalone offline `index.html`, editable `source.html`, and `preview.png`.
Browser checks passed for mixed-column paste, short-name validation, empty
input, simulated save, 360px overflow, and no HTTP requests/runtime errors.
The original PR contains no Swift changes. The proposal
supports one-column word lists and an optional second column for exact
mishearings; short words and phrases need explicit corrections. Plain terms
use the existing conservative sound-alike matching, not model training.

### Invalid caret bubble placement (2026-10-07, tunis — implemented)

Cursor placement now rejects zero-height, negative-size, nonfinite and offscreen
AX bounds before replacing the mouse fallback. Zero-width insertion carets and
secondary displays remain supported. Installed 0.1.36 logs confirmed repeated
frames at (0,20); the exact incoming AX rectangle was not captured.

PR #87: full push gate passed (build, unit tests incl. new caret + panel tests,
ASR, latency, hygiene). In a fresh workspace, SwiftPM checkout fails inside the
pre-push hook; run `xcodebuild -resolvePackageDependencies` first. Review gap:
a nonzero-height caret whose top sits on a display's bottom edge (entirely
offscreen) is still accepted and matches the logged (0,20) frame. No install or
live check yet. Evidence: `.context/caret-check/`, `.context/push-gate.log`.

### Separate dev identity (2026-10-07, zagreb — implemented)

PR: changes committed and full push gate passed; creating PR against master.

Minimal change: Debug bundle ID com.noahkagan.rhino.dev, display name Rhino Dev,
keep existing build paths and stable signing. Preserve one active GUI across both
IDs, disable release updater for Debug, validate configuration and focused guard
logic. Release identity stays unchanged. No model/data migration or icon changes.
Validated: full push gate passed (build, Xcode unit tests, ASR, latency,
privacy hygiene, release and smoke). Fresh dependency resolution initially
failed to check out four package revisions; retry succeeded without changing
pins. Built Debug plist confirms com.noahkagan.rhino.dev and display name
Rhino Dev. Gate benchmark record committed. Evidence: .context/pr-push.log.
No new app installed or launched for use. First Rhino Dev launch requires its
own permissions/setup. Older installed releases still require manually quitting
Dev before opening them.

### Fn troubleshooting (2026-10-07, zagreb)

Plan: inspect running binary, shortcut and TCC logs; restart the installed app
with captured startup output; verify global keyboard listener permissions and
report any user action needed. Running copy is /Applications/Rhino.app (0.1.36),
Fn configured, microphone allowed, Accessibility toggled on at 12:42.
Confirmed after clean menu quit/relaunch (PID 48174): TCC rejects ListenEvent
because its stored code requirement expects Apple Development, while running
/Applications copy uses distribution signing. Microphone and Accessibility
both allowed. Evidence: .context/fn-check/tcc.log at 12:43:49.679.
Needs Input Monitoring entry re-added for /Applications/Rhino.app and relaunch;
no permission reset or code changes made.

### Dictation bubble entrance (2026-10-06, bissau — implemented)

Follow-up: Noah saw the overlay only inside Rhino after permissions were granted.
Deferred reveal now uses `orderFrontRegardless()` so another app can keep focus;
diagnostic marker records reveal visibility/geometry. All 26 focused tests pass,
including inactive-app visibility and no activation/key-window takeover. Re-signed,
quit via app menu and relaunched dev copy (PID 24435). Permission banner is gone
after reopening microphone permission setup. Awaiting Noah's live Fn-in-Slack
check; tests alone do not distinguish window ordering from the pre-restart event
listener's cached permission state. Logs: `.context/launch-check/background-*`.

Latest: Noah confirmed NO response to Fn outside Rhino. TCC was rejecting the
dev signature for `kTCCServiceListenEvent`: the stored grant trusted the release.
On his explicit approval, reset only Rhino's ListenEvent grant with `tccutil`,
re-added this workspace's exact dev app through System Settings, and restarted
it. Adding over the existing entry had preserved the stale grant; Settings'
Quit & Reopen also reopened /Applications, so quit that copy and relaunch the
dev path explicitly. Dev PID 35869 now has VERIFIED TCC grants for microphone,
Input Monitoring and Accessibility (`input-monitoring-fixed.log`). No event-tap
code workaround or extra testing/rebuild needed. Ready for his live Fn check.
Evidence: `.context/launch-check/tcc-listener.log`, `fn-listener.log`,
`input-monitoring-fixed.log`. Unsigned XCTest hosts temporarily replace the
microphone code requirement; avoid another test-host run during his live check.

Noah's MP4 shows hotkey invocation: the bubble flashes wide/grey, then shrinks.
The host now starts in the intended state, with the current app icon, and is
created/measured offscreen immediately before reveal. Cursor mode waits at most
100 ms for the background caret lookup (mic startup never waits); late replies
keep the mouse fallback instead of moving a visible bubble. Pending presentation,
resize callbacks and hide work are guarded against cancel/replacement. Empty
hosting sizing options and manual non-animated window sizing remain intact.

Validation: app builds; all 25 focused Xcode tests pass, including eight real
panel lifecycle cases and the existing layout/recursion guards. Normal and
scaled-with-controls render snapshots visually checked. Static privacy hygiene
passes (dynamic egress not run). Tests caught hidden-host missing geometry
callbacks and cached pre-change sizes; explicit fitting measurement and deferring
host creation until reveal fix both. Evidence: `.context/launch-check/`.
Dev app re-signed and launched on Noah's request; verified this workspace's
Rhino process is running. Initial Fn check was blocked by TCC's Accessibility
denial despite an enabled Rhino entry; Noah granted it and the app's logs confirm
the grant at 13:40. See cross-app follow-up above. No install, release, commit or
push performed.

### Speed + accuracy audit #3 and fixes (2026-10-05, reykjavik workspace)

Audit: `docs/performance-audit-2026-10-05.md`. 85 real history clips replayed through
the CLI with Noah's settings. Speed is fine and unregressed (release→paste p50 234 ms,
p90 661 ms; LLM cleanup is 66% of it).

Implemented on Noah's go-ahead, uncommitted: (1) bare "million/thousand/hundred" stays a
word; (2) Parakeet always uses the offline path, boost toggle shown only for Whisper;
(3) `CleanupFidelityGuard` keeps the transcript when cleanup drops or invents words;
(4) Conductor is a verbatim target. Why: decisions.md 2026-10-05.

Validation: app build passes; full unit suite 520 tests, 514 pass, 6 skipped, 0 fail.
Replay on the real clips with the rebuilt app: the guard rejects exactly the 3 bad
rewrites and leaves the other 81 outputs byte-identical; ASR text changes only in the 4
"million" spots; boost pref ON now takes the offline path. Push gate suites, install and
release not run. Not eyeballed in the GUI (Settings → Output with Whisper vs Parakeet).

(5) Cue gate, on Noah's "yes": cleanup runs only when the dictation has a greeting/sign-off,
list cue or "new line/paragraph" (`LLMPostProcessor.containsLayoutCue`, pref
`cleanupOnlyWhenNeeded`, default on, toggle under Smart formatting; English + smart
formatting only). Replay: 64 of 84 real dictations skip the model, cleanup time 40.1 s →
11.9 s; unit suite 523 tests, 517 pass, 6 skipped. No length exception was built: on the
data, dictations over 100 words came back unchanged or with one word changed. AppSumo
(hears-as Hapsumo), SendFox and Ilona were added to Noah's real dictionary (backup in
`.context/audit3/dict-before-2026-10-05.json`).

Open: Noah to record `bench/corpus`; stop→paste
Diag marks and the watchdog log-spam fix. Harness and raw results in `.context/audit3/`
(contains transcripts; never commit).

### Master sync (2026-10-05, hong-kong workspace)

Merged origin/master (733bdaf) into the punctuation-fix branch. Resolved
changelog, handoff, decisions and benchmark-history conflicts by retaining
both sides; conflicting benchmark entries are in date order. App code merged
cleanly. Merge commit 6c00d6c is pushed. Full gate passed: 509 unit tests
passed, 6 skipped, 0 failed; ASR, latency, privacy, release and smoke checks
passed. No install or release.

### MP4 import (2026-10-05, las-vegas — implemented)
MP4/.m4v drops extract the first audio track locally to a temporary 16 kHz mono
WAV with AVFoundation, then use the existing transcription queue. History
retains only audio and keeps the original filename; reruns prefer retained
audio even if the original video moves. Cancellation/error removes temp files.
Imported recording filenames use UUIDs to prevent same-second collisions.

Validation: full app build and six focused Xcode extraction tests pass
(stereo resampling, no audio, corruption, cancellation, remote URL rejection,
video type detection).
Static privacy hygiene passes; dynamic egress skipped. Logs: `.context/mp4-check/`.
No live drag/drop or real-model MP4 transcription check; no install or release. Dependencies initialized in this previously fresh workspace.

### Imported-audio crash loop (2026-10-05, bogota workspace)

Implemented: Parakeet reads local audio via ExtAudioFile/OSStatus instead of
FluidAudio's exception-raising AVAudioFile.framePosition path. At store startup,
interrupted converting/transcribing rows become failed with a retry explanation;
source paths and transcripts survive, and untouched pending jobs still run.
Queue commits its converting marker before decoding, stops if that write fails,
and selects only pending jobs. Interrupted jobs now require a manual retry,
including after quitting normally during transcription (see decisions.md).

Validation: app build passes; seven focused Xcode tests pass (WAV sample parity,
stereo resampling, generated AAC/M4A including a renamed history copy,
malformed/empty/missing files, remote URL rejection, cancellation, persisted
restart recovery). Static privacy hygiene passes; dynamic egress not run.
Logs: `.context/import-build.log`, `.context/import-tests.log`,
`.context/import-hygiene.log`. Customer's exact failing M4A wasn't attached;
that specific file remains unverified. No install or release.

PR plan (user requested): review and commit this change, push through the
repository gate, review the full diff against origin/master, and open a PR
from crxnamja/cleanshot targeting master.

### Free tier shipped — v0.1.32–0.1.34 (2026-10-04/05)

Rhino is free: unlimited first 7 days, then 2,000 words/week (resets Monday);
$20 once unlocks. Installs onboarded before 0.1.32 are grandfathered. Code:
`Utils/UsageGate.swift` (local, honor-based), `UnlockRhino.swift` (panel +
`rhinovoice://unlock?code=` handler), gate in `ShortcutManager.handleKeyDown`,
word count in `DictationPipeline`. Purchase code `RHINO-33MY-Q56S` (hash in
UsageGate; shown on /thanks); AppSumo hashes bundled as `appsumo-hashes.json`.
Site: Download free buttons → `/get` (302 to DMG; Cloudflare count of /get =
new website downloads, Sparkle doesn't use it); `/download` page; /thanks and
/appsumo show ① Download ② Unlock Rhino (one-click link). DMG URL lives once in
`site-chrome.tsx` (release scripts check it). Why: decisions.md 2026-10-04.
Baseline for before/after is in Noah's Claude memory (rhino-free-tier-baseline).

Verified on screen 2026-10-05 (isolated RHINO_PREFS_SUITE): link unlock shows
"Rhino is unlimited"; out-of-words paywall appears over other apps; bad code
doesn't unlock; real AppSumo + purchase codes unlock the published 0.1.33.
Gotchas fixed: SwiftUI routed URLs to the Feedback `Window` (now
`handlesExternalEvents(matching: [])`); NSPanel `hidesOnDeactivate` and
grey `.borderedProminent` in a non-activating panel (custom PrimaryPillStyle).
Not verified: typing into the panel's code field (no synthetic-input permission
here). Dev-build tests trigger a mic TCC prompt for the dev identity; leave it.

### Spoken punctuation fix (2026-10-04, hong-kong workspace)

PR #74 (branch crxnamja/cleanshot-screenshot); not released. Matt's
`period .` report reproduces on installed 0.1.31 with Smart formatting on:
no-pause synthetic speech → `See you there period.` → `See you there.\n.`;
`Thanks for reporting this period.` keeps the word. Paused versions work.

`SpokenPunctuation` now accepts clear unpaused English sentence endings and
consumes spaced/repeated marks once. Positive ending rules preserve unfamiliar
noun phrases, unlike the rejected blanket relaxation that deleted "billing
period". This is intentionally conservative, not universal command recognition.
Existing cleanup/Smart formatting gates and prompts unchanged. Changelog and
regression tests added; rationale in decisions.md.

Validation: original source fails 14 assertions; fixed standalone XCTest suite
passes all 12 cases. Full app build and 41 focused Xcode punctuation/pipeline/
cleanup tests pass (0 skips/failures). Built-app raw-input cleanup matches all
66 verified cases, including 12 captured synthetic ASR clips and the 24-entry
parity corpus. Static privacy hygiene passes; dynamic egress not run. Test
preferences were isolated and removed. No live microphone test or old-release
comparison, so a newly introduced release regression is not established.
Evidence: `.context/punctuation-investigation/` (report, JSON, logs, harnesses).
Review follow-up: narrowed the this/that rule to thanks/requests and made
`?`/`!` after "period" keep the word (fixed "did we fix this period?",
"reporting this period.", "Is it period?"); 12/12 SpokenPunctuationTests pass.
Open low-severity nit: break commands keep doubled marks ("First. . new line"
→ "First..\n").
Push gate passed. Next: merge PR #74 and ship in the next release when asked.

### Smart numbers (2026-10-01, dalat workspace)

Implemented, not installed/released: Output → Numbers offers Smart (default),
Prefer digits, and Keep as spoken. Local English formatter handles standalone
numbers, clear quantities and decimals, preserving fractional zeros/precision,
common idioms and ambiguous runs. Customer screenshot regressions now convert:
"zero point seven two five" → 0.725; "point six seven four" → 0.674.
Cleanup was already on in his screenshot. Its length guard rejects 25 chars →
5 chars; formatting before cleanup fixes that without relaxing the guard.
Streaming fallback also formats numbers. Cleanup now asks to preserve number
formatting, reapplies the formatter afterward, and rejects number-token changes
when Keep as spoken is selected. Other default changes are outside this pass.

Validation: app build passed after initializing the pinned submodules; focused
Xcode number/preference/pipeline and cleanup-prompt tests pass. Static privacy
hygiene passes (dynamic check not run). Logs: `.context/number-*.log`.
No live microphone/UI or real-model cleanup validation, commit, push, install,
or release performed. New setting is English-focused; unknown quantity contexts
remain words under Smart. Decisions and Unreleased changelog updated.

### Dictionary overhaul (2026-09-25, port-au-prince workspace)

Trigger: Steven Wagner email ("Klaviyo" → "Clavio"; the rule popover was
clipped). In PR #61 (master merged in), not released: inline rule editor
(correct spelling first, "hears it as" optional, spacing only for punctuation,
blank rules pruned), sound-alike matching (`Models/SoundAlike.swift`, toggle
"Fix sound-alikes" in Settings → Output, default on), dictionary re-run after
LLM cleanup, Dictionary tab copy fixed, History row "Fix a word" sheet
(`FixSpellingSheet.swift`). Why: decisions.md 2026-09-25. Build and full
unit suite pass (449, 0 failures). Not yet eyeballed in the running app: the
dev build shares the installed app's bundle ID and would quit it. Next: run it,
click through Settings → Output → Dictionary, History → Fix a word; review
follow-ups ("Git Hub" pair not joined, English-only real-word guard,
possessives in Fix a word); changelog entry, reply to Steven.

### Paused-media restart regression (2026-09-24, minnetonka workspace)

Implemented on user request after confirming .26 and .28 both arm resume for
paused browser output / Music before its first announcement / paused Music plus
silent browser output. Removed CoreAudio guesses and stale MediaRemote polling.
Pause remains unconditional; resume requires one known-playing Music/Spotify
player to announce Paused during the recording. Failed commands, state changes,
termination, repeated stops and disabling the setting cannot reuse a resume.
Browser media now requires manual resume; settings help states this trade-off.
User was offered the trade-off asynchronously; no response received, so proceeded
with the stated conservative default. See decisions.md for rationale/limits.

Validation: original decision code fails nine assertions across three regression
cases; updated controller passes 19 isolated XCTest cases. Full app build passes;
normal Xcode media/recording selection passes 28 tests, zero failures. Static
privacy hygiene passes (dynamic check skipped). Logs: `.context/media-recheck/`.
No live YouTube/Music playback test, install, release, commit or push performed.

### Master merge (2026-09-24, halifax workspace)

Merged origin/master (e7e9e84) into local/test-speed-plus-media. Resolved
HANDOFF.md by preserving the optimization/recovery notes and master's shipped
0.1.27 status; retained both sides of bench/history.jsonl in date order.
App code merged without conflicts. Next: full push gate and push to PR #59.

### Warm-up failure recovery (2026-09-24, halifax workspace)

Implemented: clear uncertain KV state if either warm-up decode or rewind fails;
mark decode shapes warm only after all required steps succeed. Real-model
failure/retry regression added. Build and seven speculative/cache tests pass
(zero skips); 48/48 benchmark outputs byte-identical to the pre-fix branch.
Timing is observational: sum of warm input medians 6.17 s before / 6.50 s after
in separate runs. Model, prompts, draft policy and truncation behavior intact.
Committed and pushed in PR #59; full push gate passed. Not installed or
released. Logs: `.context/speed-audit/warmup-fix*`.

### Release→paste speed audit #2 (2026-09-23, halifax workspace)

Audit only, no production change: `docs/performance-audit-2026-09-23.md`. On v0.1.26
with Noah's settings, LLM generation is 70–90% of the wait (ASR 62–82 ms, paste ~1 ms).
(1) Prompt-lookup speculative decoding prototype: 249 words 4.3 s→0.76 s, 77 words
1.4 s→0.44 s, lists break-even, 195/195 outputs byte-identical. (2) First generate on
a fresh context costs +400 ms; a 2-token throwaway in prewarm removes it. 56% of Noah's
dictations follow the 5-min idle unload. Next: implement #2 (tiny), then #1 with
parity harness + real-model tests; add stop→paste Diag marks; fix watchdog log spam.
Harness: `.context/speed-audit/`.

**Implemented (Noah: "do both"), uncommitted:** `LlamaContext` speculative decoding +
prefill decode-shape warm-up, new `LlamaSpeculativeDecodingTests`. Build ✓, unit
424 pass / 6 skip / 0 fail, parity.sh vs installed 0.1.26 96/96 cleanup + ASR
identical, multilingual 16/16, gate suites ✓. Not installed/released. Next: commit/PR,
check thresholds on an M1/M3, then stop→paste Diag marks + watchdog log-spam fix.

### Free sharing shipped — v0.1.27 (2026-09-23, pretoria workspace)

User said “ship it.” Released 0.1.27 / build 76, source commit/tag b308275,
pushed to origin/master. Public release:
https://github.com/noahdevkagan/rhino-releases/releases/tag/v0.1.27
Signed app and DMG both accepted by Apple; stapled DMG validation passes.
Sparkle signed item published in rhino-releases main at 9ae2555; website
Cloudflare deployment 9bc2d1b1-f1d1-4597-bcc4-bee3546de333 is live. Verified
/thanks, /appsumo’s redeem-form JS, and /changelog serve the new version.
Raw GitHub feed was still CDN-cached at 0.1.26 immediately after publishing
(max-age 300); GitHub contents API confirms the signed 0.1.27 item on main.
Tag-triggered CI is also running: Actions run 35957628009.

Shipped UI: “Happy Rhino Day! 🦏” / “Give 3 friends Rhino Voice for free.”
Menu-bar sharing and one-time idle popup after five successful dictations.
Selectable AppSumo listing URL + user-supplied coupon `rhinofree`; both copy
actions include coupon. No recipient tracking or app networking; three friends
is honor-based. Coupon validity is user-provided; no checkout performed.

Validation: 421 unit tests pass; complete local ASR, latency, dynamic privacy,
release/smoke gate passes; website 9/9 tests pass. One release-gate attempt hit
929 ms latency while another workspace’s Rhino process used CPU; unchanged
standalone recheck passed at 460 ms and full release retry passed. Limits unchanged.
Logs and preview screenshots: `.context/share-check/` (release retry log contains
publication details). No replacement of /Applications/Rhino.app in this session.
Dev copy previously reported missing/stale permissions; other workspace processes
have since run Rhino, so do not assume this workspace’s dev app remains active.

### Clipboard-history fix (2026-09-22, madrid-v1 workspace)

Implemented: clipboard borrows now publish text and the standard transient
marker together so Maccy ignores temporary dictation entries when Copy to
clipboard is off. Ordinary copies and clipboard restoration are unchanged.
Validated all 12 ClipboardRestoreTests against production ClipboardUtil.swift
in an isolated XCTest runner using named macOS pasteboards: all pass; the new
marker assertions fail against HEAD's original utility. Static hygiene passes.
Full app build blocked by uninitialized whisper.cpp/llama.cpp submodules.
Logs/runner: `.context/clipboard-tests/`; build: `.context/clipboard-build.log`.
Not installed or released; live Maccy end-to-end testing remains outstanding.

### Prompt-cache implementation (2026-09-21, windhoek workspace)

Implemented the user-authorized cache optimization in `LlamaContext.swift`.
One inactive system-prefix snapshot survives switches between formatting and
spoken edits; one model, existing serial queue, no transcript/output snapshots.
Combined serialized-state cap during swaps: 64 MiB. Exact-token/logits checks
and fail-closed truncation behavior retained; idle context unload frees caches.
Other audit proposals remain separate follow-up work. App/settings untouched.

Validation: app build passed; full unit suite 418 passed / six skipped / zero
failures, with the new real-model cache test running and passing. Output parity
against installed v0.1.24: 108/108 cleanup comparisons identical (24 each default,
formatting, edits, combined; 12 combined Auto multilingual). ASR parity: seven
offline and five stable boosted clips identical; two boosted clips excluded as
unstable on unchanged baseline. `bench/parity/parity.sh` now includes combined
formatting+edits for future checks. Hygiene (including dynamic egress), ASR,
latency, smoke and release suites all passed; latency p50 422 ms / max 779 ms.
Production-source isolated benchmark: warm corrections+formatting 504 ms vs
2,182 ms baseline, 12/12 paired outputs identical. No install/release/commit.

### Performance audit (2026-09-21, windhoek workspace)

Audit complete in `docs/performance-audit-2026-09-21.md`; raw measurements and
isolated prototype live in `.context/performance-audit/`. Garrett clarified the
issue is AFTER dictation and uses smart formatting. His model/Mac/spoken-edits
setting are unknown. Production source and real preferences remain unchanged.

236 installed v0.1.24 CLI results on this M4: warm Parakeet v2 62–80 ms for
4–11 s fixtures; formatting cleanup 239 ms sentence / 731 ms 42-word email;
spoken correction + formatting 2,362 ms. Cold CLI runs include loading and do
not measure the preloaded GUI. Shared edit/cleanup KV cache is a confirmed
slow path: the edit prompt displaces the 1,380-token warmed formatting prefix.
An isolated same-model two-cache prototype reduced this path by ~1.75 s in
both run orders (2.34→0.58 s and 2.18→0.43 s), with 24/24 paired outputs
identical and ~50 MiB snapshots. See audit for limitations. No fix shipped.

Next: end-to-end local release→paste instrumentation, bounded per-pass prompt
cache implementation with full parity/quality/memory validation, deduplicated
model readiness and foreground queue priority. Do not replace accurate final
ASR with the deliberately lower-quality live caption. Do not merge the edit
and cleanup prompts: past real-model probes rejected that design.

### Fn-to-recording launch-delay evaluation (2026-09-17, sarajevo workspace)

Implemented plan: shorten the entrance to 120 ms; resolve caret and window
title on background queues using the captured target PID; reject late results
from previous recordings. Preserve recorder serialization and device fallback.
Build passed; relevant regression checks below. Existing timing excludes event
delivery, first audio, and first rendered frame; animation is a hypothesis,
not a measured 350 ms startup penalty.

Diagnostic complete against the installed v0.1.23 app's unified hot-path log
(nine Fn starts, cursor-position indicator). From the logged key-down handler
to `AVAudioRecorder.record()` returning: median 77 ms, range 56–231 ms. The
median synchronous UI path was only ~8 ms; actual audio setup after it was
~66 ms. The entrance effect was a possible contributor: 50% scale / +20 pt /
zero opacity and a 0.35-response spring. The slow 231 ms tail included a 55 ms
caret query and a 50 ms start method (not individually instrumented inside),
followed by a 99 ms recorder start.

Implemented on user request: 120 ms entrance (0.95 scale / 4 pt motion), and
asynchronous PID-pinned caret/title queries with stale-result guards. The
bubble initially appears at the mouse and then moves to the resolved caret.
Only after further measurement should we prototype reuse
of the prepared `AVAudioRecorder` (current init+record median 43 ms, but stale
AirPods-device risk makes this the risky option). The 0.3 s hold threshold does
not delay start. Separate diagnostic bug found: `MainThreadWatchdog.check()`
uses wrapping subtraction, so a heartbeat racing ahead of its sampled `now`
logs a fake 18,446,744,073-second stall; fix independently, not as the latency
solution. Build passed; 24 targeted tests for caret decisions, indicator
layout, recording duration, AirPods fallback/taps and chime passed. Static
privacy hygiene passed (dynamic egress check skipped). All 30 trigger/access
regression tests also passed (54 targeted tests total).
No physical-key-to-first-audio/frame timing has been measured; the installed
app was subsequently superseded by the dev launch at the user's request.

Measurement completed after the user enabled dev Accessibility: 18 real Fn
starts at 13:15:40–13:15:57, Sep 17, PID 11826. Handler-to-record-return median
50.7515 ms, maximum 66.899 ms, minimum 44.419 ms. Earlier nine-sample baseline
was median 77 ms / maximum 231 ms. Separate sessions and rapid warm presses:
these are observed results, not a controlled causal benchmark or guaranteed
upper bound. Dev build remains running; installed app on disk is untouched.
Earlier synthetic probes produced zero events before permissions were granted
and are excluded. `.context/startup-timings.py` pairs unified-log events.

### Auto-detect cleanup language fix (2026-09-15, shanghai workspace)

Confirmed against the installed v0.1.22 binary and real embedded Qwen 1.5B
model: this is a cleanup regression specific to language Auto-detect. Across 36
sequential cleanup probes (six representative German inputs repeated six
times), five of the six inputs were deterministically translated into English;
the email-shaped input stayed German. Setting the same isolated prefs suite to
explicit German kept all six outputs German. Fixed by resolving Auto locally
with Apple's on-device `NLLanguageRecognizer` when confidence is ≥0.80, feeding
the resulting named language to cleanup, and rejecting any confident
input/output language switch as a final fail-closed guard. The rebuilt app kept
all 36/36 probes German. Build and the complete `OpenSuperWhisperTests` suite
pass; `Scripts/verify-german.sh` now tests cleanup under both `de` and `auto`.
The separate number-word bug remains: `einundzwanzig` became 18 before the fix
and 19 with named German cleanup.

Customer report (kids-movie user) triaged; Noah is shipping 0.1.21 for the
AirPods wedge separately. **All three fixes below are implemented, gate-green,
and up as PR #51** (`crxnamja/customer-feedback-triage-v1`; tests in
CustomerFeedbackGuardsTests; decisions.md 2026-09-11):

1. **Stuck indicator hardening** — decode-state watchdog (bubble hides after
   120s if the pipeline never drains), Esc dismisses the bubble in ANY state
   (was recording-only, and Rhino kept swallowing Esc system-wide while
   stuck), `hide()` now clears an orphaned panel even with no view model.
   (A menu-bar "Cancel Dictation" item was built, then removed on Noah's
   review.)
2. **Verbatim in AI & terminal apps** — LLM cleanup is skipped when the
   dictation's captured target app (the previously-unused `bundleID` param
   of `LLMPostProcessor.process`) is an AI assistant or terminal, so
   meta-instructions meant for Claude pass through verbatim. Pref
   `verbatimInAIApps`, default ON.
3. **Long-recording hold** — a clip ≥5 min (movie-while-recording case) is
   copied to the clipboard + flashed instead of auto-pasted; history still
   saves. Pref `reviewLongRecordings`, default ON.
   Both toggles live under Settings → Advanced → Safeguards (Noah's call).

Not done here (needs the 1.5B probe cycle): delimiting the transcript in the
cleanup prompt (fenced block) as injection hardening for non-verbatim apps.

## Previous state (2026-09-05, Noah's Mac: AirPods "Connecting…" hang, both fixes → 0.1.21)

Noah's report: AirPods on, hotkey → "Connecting…" forever, app looked hung.
Log showed the live-preview tap raising an ObjC exception (stale engine
format after AirPods reconnected) that wedged the main dispatch queue; the
WAV kept recording. Branch `claude/airpods-live-preview-fix` carries:
(1) the reapplied 2026-09-01 disconnect fix (revert of revert 8f9c407),
(2) fresh AVAudioEngine per tap + hardware format + `RhinoCatchObjCException`
guard (MicTap.swift, ObjCExceptionCatcher.m via Bridge.h), MicTapTests.
Staged 0.1.21 (CHANGELOG, website pins + rendered-html test). Noah field-tests
on landing: AirPods dictation, AirPods-reconnect-then-dictate, AirPods-into-
case-then-dictate (expect built-in mic fallback ≤4s). See decisions.md
2026-09-05 and 2026-09-01.

## Previous state (2026-08-31, davao workspace: merging master into latency PR)

Current plan: fetch the latest `origin/master`, merge it into
`crxnamja/parakeet-latency-trim`, preserve both sides of the append-only
`bench/history.jsonl` and `decisions.md` conflicts, validate the resolved
tree, then commit and push the merge branch.

### Latency work completed before merge

Stop-to-text latency PR implemented and gated (field report: 3.2s clip
603ms warm ASR, 986ms median stop-to-text vs Wispr Flow 677ms). Shipped in
this branch: stage instrumentation (bench JSON "stages", "ASR stages:" /
"LLM cleanup pass:" log lines, `Rhino cleanup --repeat`), warm-up inference
at Parakeet load, samples-based FluidAudio invocation, CTC boost-vocabulary
cache, LlamaContext KV-prefix reuse + recording-start prefill. Measured on
this Mac (M4, macOS 15.6): warm 3.2s offline ASR 80ms; boosted 240→82ms;
cleanup one-sentence 655→300ms, smart-formatting 2,550→404ms. The field ASR
slowness did NOT reproduce here — next diagnose report will carry the stage
split. Details in decisions.md (4 entries, 2026-08-31). Full push gate green.
Verification: new `bench/parity/parity.sh` byte-compared this branch vs
master (cleanup ×3 configs ×24 inputs incl. sequential shared-KV mode via
new `cleanup --stdin`; ASR offline+boosted) — all identical. Found the
boost path nondeterministic on unchanged master (decisions.md). Report on
PR #39. Follow-up for Noah's M3 Max: stopwatch + bench there (steps in the
PR comment).

## Previous state (2026-08-27, overnight)

- **Master is fully staged for v0.1.15 — NOT yet tagged/released.** Noah
  aborted last night's cut mid-run ("just wait for all"); everything since
  merged in. Contents: spoken edits (self-corrections as a dedicated
  pre-cleanup LLM pass, #34), long-email formatting + no-period sign-off
  (#34), media resume via CoreAudio probe (#32), both wrong-language fixes
  (#33 cleanup pin, #35 Parakeet hint), AudioRecorder serial-queue race fix
  (#36), OpenSuperWhisper→Rhino scrub (#37), onboarding now recommends
  Parakeet v2 for English (Noah's call; Whisper turbo is the non-English
  row; v3 stays in Settings → Models).
- All FIVE release pins already point at 0.1.15 (CHANGELOG has the section;
  thanks page, AppSumo redeem, website changelog + entry, rendered-html
  test ×2). cut-release validated the section parses.
- CI hardening: pushes to `claude/**` branches now trigger Build Check
  (session containers have no local gate); one run per branch head via
  concurrency; the XCTest bundle is gate stage 2 locally AND on CI
  (`FAST=1` skips locally). CI release publish still skips (no signing
  secrets) — releases go through Noah's Mac.
- Spoken edits verified on the real 1.5B via `Rhino cleanup` probes on
  Noah's Mac: prompt-section design failed (model ignores delete-words
  instructions inside the keep-every-word cleanup contract), dedicated
  cue-gated pass works. See decisions.md 2026-08-26/27.

## Outstanding

- Smart formatting misses lists behind a hedged lead-in: "…which number
  one noah number two cypress…" stays prose (Noah repro 2026-08-31; CLI
  repro confirms — works without "which"). Fix = add a worked example to
  smartFormattingPrompt; needs the usual 1.5B probe cycle. Own small PR.

- **Noah's morning command** (his tree may hold a half-made local release
  from the abort):
  `git checkout master && git tag -d v0.1.15 2>/dev/null; git reset --hard origin/master && git pull && ./Scripts/cut-release.sh`
  Then notify the two German reporters to re-test.
- German number-word cleanup bug ("einundzwanzig" → "19") — restrict digit
  conversion to English or add German examples.
- Baseline cleanup sometimes drops a lead-in phrase ("She said …") — seen
  in probes, pre-existing; worth a bench case.
- `SlidingWindowAsrManager` (boost path + live preview) has no language
  parameter in FluidAudio 0.15.4; patch FluidAudio if reports continue.
- Carried forward: onboarding tester re-run; Parakeet RSS check (#27) never
  recorded; Apple Dictation double-🌐 race; `crxnamja/bern` items.

## Next session

Confirm v0.1.15 shipped (tag + appcast live, rhinovoice.app at 0.1.15);
then take the German number-word cleanup bug.
