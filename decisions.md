# Decisions

Append-only log of non-obvious choices: what was decided and the why that
would otherwise be lost. Newest last. Never rewrite old entries — if a
decision is reversed, append a new entry saying so and why.

Read this before re-litigating anything.

---

**2026-08-13 — The smart-formatting stray-marker backstop is input-aware.**
The small cleanup model sometimes prefixes ordinary one-line prose with a list
marker, but a one-item list is valid output. Rhino strips a one-line marker only
when the original transcription has no explicit list cue; spoken “bullet” /
“number one” cues and existing markers are preserved. This keeps the prose
backstop without undoing formatting the user requested.

**2026-08-13 — Smart formatting is a prompt section inside LLM cleanup, not a
separate pipeline pass.** Turning "item 1, yes, item 2, no" into a list needs
semantic judgment (is this an enumeration or prose?), which deterministic
regexes get wrong in both directions — so the feature rides the existing
cleanup LLM as an extra system-prompt section plus a carve-out in the
user-message wrapper (whose blanket "do not add anything" would otherwise
forbid the bullets). It is off by default and nested under "Clean up with an
LLM" in Settings because it loosens the transform-only contract and requires
the ~1 GB model anyway; onboarding does not flip it on.

**2026-08-13 — Feedback is direct email, not a hosted form or upstream link.**
Rhino mirrors Meeting Coach's small menu-bar feedback form and hands a
prefilled `mailto:` draft to the user's email client at
`noahkagan@gmail.com`. This restores an intentional Rhino-owned feedback path
without adding telemetry, a backend, or any network request made by Rhino.

**2026-08-12 — The app icon uses a committed illustration master, not Apple
Color Emoji.** `Scripts/Assets/rhino-app-icon.png` is the reproducible source;
`Scripts/make-icon.swift` downsamples it with high-quality interpolation and
clips it to Rhino's native macOS squircle for every ICNS size. This removes the
emoji-source blur and keeps the app icon aligned with the AppSumo artwork. The
menu-bar icon remains a monochrome template silhouette because that is the
native macOS treatment for status items.

**2026-08-12 — AppSumo uses Codes, not Licensing.** The marketplace offer is
one $5 AppSumo redemption code with lifetime product updates and usage on
unlimited Apple-silicon Macs. The redemption system is being built. Since the
base code is already unlimited and no higher allowance exists, the initial
listing does not enable code stacking.

**2026-08-10 — Fork OpenSuperWhisper, don't rebuild.** 467 commits of
working hotkey/audio/text-insertion/engine code (MIT-licensed). The work
is stripping remote paths, grafting process, rebranding — not rewriting
solved problems.

**2026-08-10 — This is a product to distribute, not a personal tool.**
Own brand (now Rhino), own site, signed/notarized DMG, full release
pipeline. Cribbed from MeetingCoach's pipeline in Phase 3.

**2026-08-10 — HARD CONSTRAINT: private, all-local.** Nothing goes to any
cloud; open-source on-device models only. This is the differentiator vs.
Wispr Flow ("your voice never leaves your Mac"). Only acceptable network
calls: Sparkle updates to our own appcast, explicit user-initiated model
downloads. Remote ASR and remote LLM cleanup get deleted (code paths, not
just UI) in Phase 1, and a hygiene gate makes the promise regression-proof.

**2026-08-10 — Private mirror, not a GitHub fork.** GitHub can't make a
fork of a public repo private, so `noahdevkagan/rhino-app` is a fresh
private repo holding the full upstream history, with upstream kept as a
git remote (`upstream`) for future pulls.

**2026-08-10 — Gate scripts live in `Scripts/` (capital S), not
`scripts/`.** Upstream already has `Scripts/`; macOS's case-insensitive
filesystem would silently merge the two while git records both paths.
Hooks path is `Scripts/githooks`.

**2026-08-10 — No Dependabot.** Config deleted, its 8 auto-PRs closed.
Submodule/SwiftPM auto-bumps are risky here (run.sh patches FluidAudio
source; whisper.cpp/llama.cpp bumps need real testing). Deps get bumped
deliberately, gated by the push gate.

**2026-08-10 — Phase 1: Remote ASR engine and remote LLM cleanup deleted
(code paths, not hidden UI).** 7 app files + 9 test files removed, plus
all prefs/UI plumbing. Stale `selectedEngine == "remote"/"groq"` migrates
to "whisper"; stored `aiBackend == "remote"` migrates to "builtin"; the
three remote API keys are scrubbed from the Keychain on launch (no code
can use them anymore). `usedLocalFallback` stays as a DB column and an
always-false flag so old history rows keep decoding.

**2026-08-10 — UpdateChecker deleted (the second update path).** Upstream
had Sparkle AND an unauthenticated GitHub-releases poll that pinged
api.github.com with the user's IP when Settings opened. Sparkle to our own
appcast is the ONE sanctioned update channel; the Updates tab is now
Sparkle-only and the release-notes feed will live on the Rhino site.

**2026-08-10 — Ollama cleanup endpoint is loopback-pinned in code.** The
endpoint field is free text, so `OllamaBackend` refuses any host that
isn't localhost/127.0.0.1/::1 — no DNS resolution (could change under
us), no LAN ranges (another machine is still another machine).

**2026-08-10 — ATS re-enabled.** `NSAllowsArbitraryLoads` existed solely
for the remote engine; replaced with `NSAllowsLocalNetworking` only.
Sparkle + model downloads are HTTPS and pass full ATS.

**2026-08-10 — PLAN.md was rewritten upstream (00:29) and the session
discovered it late.** The new plan wanted compile-time guards instead of
deletion; Noah chose to KEEP the deletion (privacy is the product; deleted
code can't regress; upstream fixes become cherry-picks). Adopted from the
new plan instead: no Ollama in v1, no post-record hook, history off by
default, layered privacy verification, personal-corpus benchmark before
public quality claims, rebrand last.

**2026-08-10 — The app's final name is Rhino** (Noah: "it just goes
forward"). Repos are noahdevkagan/rhino (plan) and noahdevkagan/rhino-app
(code); local clones ~/rhino and ~/rhino-app. In-app rebrand (bundle id,
icon, Sparkle feed) still deferred to the productization phase per plan.

**2026-08-10 — Ollama backend and post-record hook removed from v1.**
Embedded llama.cpp/Qwen is the only cleanup backend (one less process,
socket, and misconfigurable endpoint); the hook was an unbounded egress
channel ("run any shell command with the transcript"). Both come back only
if measured demand justifies the support surface. aiBackend normalizes to
"builtin" on launch.

**2026-08-10 — Transcription history is OFF by default.** A log of
everything you ever said is opt-in, not opt-out (privacy-safe defaults per
plan). Existing installs that had it on keep their stored choice.

**2026-08-10 — Silence-hallucination fix in WhisperEngine.** When Silero
VAD finds no speech AND the clip peaks below 0.004 (digital silence / dead
mic, two orders of magnitude under real speech), return "" instead of
running whisper — tiny models hallucinate "you"/"Thank you." on silence
and that text would be typed into the user's document. A quiet sentence
the VAD merely missed still goes through whole (peak check fails).
Found by the tests/asr silence case on its first run.

**2026-08-10 — Gate ASR/latency suites run the bundled whisper-tiny in an
isolated $HOME.** Hermetic (no downloads, no real-prefs contamination) and
fast, at the cost of not measuring the shipping engine — the gate detects
regressions; absolute quality lives in bench/corpus (Noah's voice, real
models, vs Wispr Flow). Latency budgets set from measured actuals
(p50 393ms / max 861ms → bars at 800/2000ms), ratchet down over time.

**2026-08-10 — tests/hygiene is the privacy regression gate.** Static:
forbidden endpoint strings, resurrected remote files, ATS exemption.
Dynamic: a real CLI transcription in an isolated $HOME with `lsof`
sampling — any non-loopback socket fails the gate. The detector itself is
negative-tested (a synthetic remote lsof row must trip it). Fix the code,
never the gate.
**2026-08-10 — History ON by default (reverses the earlier off-default).**
Noah's call: "it should store everything to the local computer." Local
history is the product's memory — the Home stats page, rerun, and search
are its payoff. The privacy promise is "never leaves your Mac", not
"never exists". The privacy-safe-defaults idea survives as the retention
caps and the one-toggle off switch surfaced at the top of History.

**2026-08-10 — Main window is sidebar + Home/History/Dictionary**, per
Noah's Typeless mockups (white-first, stat tiles, dictionary as a
first-class tab). Settings stays its own window.

**2026-08-10 — Upstream-facing UI stripped; Sparkle neutered until we
have our own feed.** Feedback tab, Ko-fi, their GitHub links: gone (MIT
only requires the license notice, which stays). SUEnableAutomaticChecks
is false and the Check-for-Updates entry points are removed because the
feed URL still targets upstream's appcast — an "update" from there would
replace the hardened build with stock OpenSuperWhisper.

**2026-08-10 — In-app rebrand executed (pulled forward from Phase 4 by
Noah).** Rhino.app / com.noahkagan.rhino, module name pinned to
OpenSuperWhisper so 460+ files and all tests keep compiling — display
identity and code identity are deliberately decoupled. One-time migration
carries prefs + Application Support across the bundle-id change; TCC
can't migrate and re-prompts once. Icon is generated code
(Scripts/make-icon.swift), not a binary asset — regenerate, don't edit.
Forced light appearance: white-first is the design, not a theme option.

**2026-08-10 — The 80/20 axe (Noah: "cut it all").** Removed: per-app
Rules (model rules, formatting profiles, ask/auto modes, browser-URL
capture + its AppleScript automation permission), SenseVoice and Apple
Speech engines (whisper + parakeet remain; sherpa-onnx/onnxruntime
vendoring goes with them), Asian autocorrect (and the entire Rust/cargo
build dependency), translation-to-English, mouse-button/latch-with-space/
stop-and-submit/paste-last/voice-command-submit triggers (one shortcut or
modifier + Esc remains), indicator layout editor + on-bubble buttons +
text-scale UI (position picker incl. notch stays), whisper tuning knobs
and editable cleanup-prompt/filler-regex UI (prefs keep good defaults),
volume ducking (pause-media stays). Rationale: settings sprawl nobody
opens, native deps that slow every build, and permissions that widen the
privacy surface. Everything is one git revert away if measured demand
returns.

**2026-08-10 — Speed: engine + LLM warm at launch.** The selected ASR
engine and (when cleanup is on) the llama context load at launch instead
of on the first dictation — first hotkey of the day now behaves like the
tenth. Guarded on completed onboarding so preload can never trigger a
surprise model download.

**2026-08-10 — App icon is a face crop, menu bar is a silhouette** (both
generated by Scripts/make-icon.swift from the rhino emoji — the app-icon
zoom parameters and the alpha-mask silhouette live in code, so brand art
later is a script edit, not an asset hunt).

**2026-08-11 — Deterministic number compaction runs before the LLM.**
"forty-two thousand" → "42,000", "thirty-eight percent" → "38%",
"four p. m." → "4pm" — as code, not prompting: the corpus proved the 1.5B
model won't comply reliably (h02). Deliberately conservative: bare small
number words ("the one thing", "one-on-one", "two lemons") and ambiguous
runs ("ten thirty") are left alone — a wrong conversion types itself into
the user's document. Halved corpus WER (12.6 → 7.8 → 5.3 with variants).

**2026-08-11 — Gate prefs isolation is RHINO_PREFS_SUITE, not $HOME.**
The suites' `HOME=$SCRATCH defaults write` never isolated anything:
`defaults` and the app both talk to cfprefsd, which keys domains by USER.
Every gate run silently rewrote the developer's real settings (engine →
whisper-tiny, history off) — the source of the night's mystery pref
drift. Now scripts seed a named suite and the app opts into it via env.

**2026-08-11 — Benchmark uses accept-variants.** Formatting taste
($42,000 vs 42k, 4:00pm vs 4pm, bullets, resolved self-corrections) never
decides the score: items carry human-reviewed acceptable outputs, best
match wins, same bar applied to every engine. First honest head-to-head:
Typeless 10/10, Rhino 8/10 (80% of target; both remaining misses are
recording artifacts, not product gaps).

**2026-08-11 — Cleanup is offered in onboarding, still opt-in.** A
"Punctuation & cleanup — recommended" card with an explicit ~1GB download
button; enabling toggles aiPostProcessingEnabled and preloads. Dictation
never requires it.

**2026-08-11 — Hands-free lock is a double-tap, not the single-tap
toggle.** Double-press the trigger inside 0.35s to lock recording on
(release stops nothing; next press stops), `doubleTapLock` pref, on by
default, toggle in Settings → Shortcut. The second press deliberately
does not arm push-to-talk's hold timer, so double-tap-and-hold still
locks. Single-tap toggle and hold-to-talk are unchanged — the lock only
rescues the case where a second press lands while recording is live,
which previously killed the recording.

**2026-08-11 — Transcription failures say why; onboarding proves the
model loads.** The shared-DMG new-user failure: every engine error
collapsed into a bare "Transcription failed" flash. Now the flash and
the failed history row name the actionable cause (model not loaded /
audio unreadable), onboarding's Continue test-loads the selected engine
before setup can finish (a truncated download otherwise fails on every
first dictation — worst first impression), and whisper downloads are
size-checked (≥95% of catalog size) with stale partial files deleted
instead of short-circuiting retries as "done".

**2026-08-11 — CI releases are tag-driven and secret-gated; local
release.sh stays the working fallback.** release.yml (cribbed from
MeetingCoach) runs on every v* tag: the test gate always runs, but the
sign/notarize/publish job checks for the signing secrets first and skips
green with a notice when they're unset — so until Noah uploads secrets,
tags stay quiet and Scripts/release.sh (proven: shipped v0.1.0) is the
publish path, with no risk of a double- or half-publish. CI never bumps
versions: it verifies the tag matches MARKETING_VERSION + CHANGELOG and
fails fast, keeping "what's tagged is what's shipped" true. The
fresh-checkout preamble (cmake configure, libomp vendoring, SwiftPM
resolve + FluidAudio patch) moved to Scripts/prepare-build-deps.sh,
shared by run.sh, make-test-dmg.sh and CI — it also fixes the fresh-clone
bug where run.sh copied libomp into a build/ dir that didn't exist yet.
build.yml is now a thin wrapper calling test-gate.yml (its macos-26 pin
existed for the deleted Apple Speech engine; rust was for the deleted
autocorrect submodule).

**2026-08-11 — Elided-word reconstruction is a cleanup-prompt clause, not
code.** Dropped function words ("Schedule review" for "Schedule the
review", corpus h01) are context-dependent — the opposite of
NumberCompaction's deterministic cases — so the fix is an explicit
restoration rule in the cleanup prompt (with a worked example; the 1.5B
model follows examples, not abstractions), scoped to short function words
with "never add names, facts, or any other words" keeping the
transform-only contract. A/B on the real Qwen2.5-1.5B (greedy, app's
exact prompt assembly): new prompt restores h01's "the" and "a buffer
week before the launch date"; old prompt left both broken; all
pass-through and question-trap cases byte-identical. Reconstruction
therefore only works when cleanup is enabled — by design, dictation
never requires the 1GB model. The prompt also stopped being a pref: its
editing UI died in the 80/20 axe, so a launch migration drops any stored
copy (installs from the editable era would otherwise be pinned to old
wording forever).

**2026-08-11 — Sparkle key rotated (fallback path).** The original EdDSA
key lives only on the marathon dev machine's keychain; releasing from
the laptop meant either exporting it or rotating. Rotated: new keypair
(keychain account "Rhino" on the laptop), new SUPublicEDKey in
Info.plist from 0.1.1 on. Cost, accepted knowingly: the two v0.1.0
installs (Noah + Nick) pin the old public key, so their Sparkle
update to 0.1.1 fails signature verification — they re-download the DMG
once. Every install from 0.1.1 forward updates normally. The Developer
ID cert was likewise re-issued from the laptop (new CSR) rather than
exported — Gatekeeper/notarization accept any valid team cert, so that
rotation costs nothing.

**2026-08-11 — Retired working-name references were scrubbed.** The Rhino
rename now applies to source comments and project documentation as well as
the shipped product. The historical decision entries were updated in place
for this one explicit cleanup so repository-wide name searches cannot revive
stale branding.

**2026-08-11 — Rhino's homepage is a one-screen $20 purchase page.** The
first site pass overbuilt the brief with feature, privacy, setup, FAQ, and
repeat-CTA sections. Noah's screenshots clarified the target: retain only the
header, product hero, PayPal purchase, and a compact footer; put release history
on `/changelog` and the DMG on the post-purchase `/thanks` route. Checkout uses
the same `paypal@okdork.com` account, one-time $20 price, and 30-day guarantee
as MeetingCoach. The visible logo renders the system rhino emoji at its native
display size instead of enlarging the app icon's cropped emoji bitmap, which
keeps it sharp on Retina screens.

**2026-08-11 — The public site lives in `website/` beside the app.** It
is a self-contained Sites/vinext project so web dependencies and builds
cannot disturb Xcode, while the product, release automation, and website
copy still evolve in one repository. The first launch page is intentionally
one route: direct notarized DMG download, concrete local-only privacy proof,
three-step onboarding, product FAQ, and no account or payment flow. Its
download URL is pinned to the tested v0.1.2 asset rather than resolved at
request time; updating that one constant is part of each release until the
release workflow automates it.

**2026-08-11 — The website favicon uses a full rhino, not the app or tray
crop.** The app artwork deliberately zooms into the emoji's face and the tray
art reduces it to a monochrome silhouette; both become ambiguous in a browser
tab. The site now generates a 512px coral tile with the full native rhino emoji
and publishes it through Next's `app/icon.png` convention, which emits an
explicit cache-busted favicon link that browsers reliably discover.

**2026-08-11 — Shortcut hints read `recordingTriggers`, never legacy
slots.** The recorder moved to a unified trigger list, but Home and the
legacy recorder footer still read `modifierOnlyHotkey` / `toggleRecord`.
Fresh installs therefore displayed an em dash even while hold-Fn was
armed. Compact hints now use the first unified trigger (the complete list
remains visible in Settings), so displayed instructions cannot drift from
the keys ShortcutManager actually monitors.

**2026-08-11 — Dictionary editor rows bind by UUID, not array position.**
Deleting a rule synchronously removes its array slot while AppKit is still
ending the popover's focused text-field edit; SwiftUI's generated
`ForEach($entries)` binding then reads that stale slot and traps in
`Array.subscript`. Each row binding now resolves the rule's UUID on every
access. Once removed, teardown reads return the last rendered value and late
text commits are ignored, so deletion remains immediate without retaining an
invalid positional binding.

**2026-08-11 — Modifier-only triggers require Input Monitoring, not just
Accessibility.** Fn appeared to work only while Rhino was focused because its
listen-only `flagsChanged` event tap was created but disabled for other apps by
macOS TCC. Rhino now requests event-listening access when a modifier trigger is
armed, shows Input Monitoring as its own missing permission, and rebuilds the
tap when access arrives. Key-combination-only setups do not request it. We keep
the tap listen-only and subscribe only to modifier-flag changes; switching to a
more powerful active tap merely to reuse Accessibility would broaden capability
without improving the product.

**2026-08-11 — The changelog is the release command's source of truth;
release tags are immutable.** `Scripts/cut-release.sh` derives the next version
from the newest numbered changelog section, rejects versions that are not newer
than the existing tags, and refuses to carry unmerged code or unrelated dirty
files into a release. It selects the tag-driven CI publisher only when all
eight signing/publishing secret names exist; otherwise it uses the proven local
keychain publisher, so the same command works before and after CI credential
setup without double-publishing. The release commit and tag push atomically to
`origin/master`, and neither path force-moves a tag: a shipped version denotes
one exact source commit forever.

**2026-08-12 — AppSumo redemption mirrors MeetingCoach's hashed static gate.**
Rhino's 10,000 random `RH-XXXX-XXXX-XXXX` codes are delivered as a private,
gitignored CSV while the website ships only their SHA-256 hashes. The browser
hashes an entered code locally before revealing the already-public signed DMG;
no plaintext codes, customer data, account system, telemetry, or new backend
exist. This deliberately is a lightweight AppSumo fulfillment gate rather than
one-time license enforcement: it matches the proven MeetingCoach flow and the
download itself is public, so a database would add personal-data and operating
surface without protecting a private asset.

**2026-08-12 — Accessibility is Rhino's single required keyboard TCC grant
(reverses the separate Input Monitoring requirement).** Apple DTS confirms
that Accessibility authorizes both event posting and listening, while Input
Monitoring authorizes listening only. Rhino already needs Accessibility to
insert dictated text, so forcing a second permission for the listen-only Fn
tap was redundant and produced a false-negative loop when System Settings
showed Input Monitoring enabled but the running process still saw cached TCC
state. The tap remains listen-only and watches only modifier flags; it now
accepts either grant for compatibility, while Rhino requests and displays only
Accessibility. Debug builds also use the real TCC result so permission UI can
never claim a global trigger will work when macOS will block it.

**2026-08-12 — First-use shortcut setup uses compact choice cards, without a
full keyboard diagram.** The diagram scaled its keys from the live window width
but reserved height from a hard-coded narrower width, so it escaped its bounds
and covered the model picker in the default 900-point window. The two shortcut
cards already communicate the complete choice and remain the single control;
removing the decorative duplicate makes onboarding shorter and eliminates the
fragile custom keyboard layout.

**2026-08-12 — Sparkle release notes are embedded from the canonical
CHANGELOG section.** Both local and CI publishers extract the exact version's
Markdown into a sidecar matching the DMG name, then run `generate_appcast` with
embedded release notes and refuse to publish an appcast without the Markdown
description. Embedding makes the standard Sparkle update prompt show what
changed without adding another network request or a second source of release
copy; GitHub releases consume the same extracted text.

**2026-08-13 — Dictation hot path: insert before history save; kill dead I/O
probes.** Three fixed overheads sat between the engine finishing and the text
landing, none of which affected transcription quality: (1) `transcribeAudio`
serially awaited an `AVAsset.load(.duration)` whose result (`totalDuration`)
was never read anywhere — removed; (2) `DictationPipeline.process` moved the
WAV into history and awaited a second `AVURLAsset` duration probe BEFORE
pasting — reordered so insertion (what the user is watching) comes first and
the bookkeeping after, with a history-save failure logged instead of surfacing
as a failed dictation (the text already reached the user); (3)
`AudioRecorder.stopRecording` re-opened the just-written file with
`AVAudioPlayer` only to discard sub-1s clips — it now uses the recorder's own
`currentTime` captured before `stop()`. The Silero VAD context is also built
at engine load rather than lazily inside the first dictation. Decode params
were deliberately left untouched (greedy, temp 0, GPU+flash-attn already on):
every remaining millisecond in the bench is whisper decode, and shrinking that
means a smaller model or fewer fallback retries — an accuracy trade this
change refuses. Gate bench (tiny.en, 4 clips, warm): p50 ~470ms → ~435ms;
WER unchanged (0.0% on all main cases, no silence hallucination).

**2026-08-13 — Keep Silero VAD lazy; zero-length recorder output is short
audio.** This reverses only the VAD warm-up portion of the latency decision
above. Whisper engines are themselves created lazily inside the first
`transcribeAudio` call, so building the VAD in `initialize()` merely moved the
same work earlier within that hot path; it also loaded VAD unnecessarily when
timestamps bypass speech detection. VAD therefore remains lazy in
`detectSpeech`. The recorder still avoids reopening its WAV, but a measured
duration of zero (or a missing/non-finite duration) is now discarded alongside
all other sub-second clips instead of sending empty audio into transcription.

**2026-08-18 — Enabling LLM cleanup auto-starts the model download.** With no
model on disk the whole cleanup pass (smart formatting included) silently
returns the text unchanged, and the first v0.1.7 tester read that as
"formatting doesn't work": both toggles sat green while doing nothing. The
toggle is now the consent to fetch the ~1 GB model — flipping it on starts the
download immediately with inline progress, instead of relying on the user to
notice a separate button. The button stays as the retry/fallback path (failed
download, or a relaunch that finds the toggle on with no model), and its hint
now states that cleanup is skipped until the model is present. Explicitly
user-initiated, so it stays within the all-local/no-surprise-network rule.

**2026-08-18 — Desktop release cuts must hard-fail on an unsigned appcast
item.** v0.1.8 was cut from the desktop, whose keychain "Rhino" key is the
pre-rotation one; `generate_appcast` only warned about the SUPublicEDKey
mismatch and published the item with no `edSignature`, which installed apps
download and then reject. `release.sh` now blocks the release before touching
the feed when the new item lacks a signature. Sparkle signing remains
laptop-only by design (see 2026-08-11 rotation entry) — a desktop cut gets
everything ready and stops at the feed step.

**2026-08-18 — Releases move to the desktop; Sparkle key rotated back to the
original keypair.** The laptop holding the 2026-08-11 rotated key is in
another location and this desktop is now the release machine. Its keychain
"Rhino" key turned out to be the ORIGINAL v0.1.0 keypair, so rather than
generating a third key, SUPublicEDKey was rotated back to it. Cost, accepted
knowingly (same shape as 2026-08-11): installs of 0.1.1–0.1.8 pin the laptop
key and cannot verify the next update — they re-download once from the
website; v0.1.0 installs regain auto-update. v0.1.9 re-ships 0.1.8's code
with the new embedded key. If the laptop's key is ever needed again it still
exists there; nothing signed by it is trusted by 0.1.9+ installs.

**2026-08-18 — rhinovoice.app serves from Noah's own Cloudflare account; the
release script deploys it.** The launch site had been a custom hostname on an
external "Sites" hosting account nobody could reach, so shipped releases
(0.1.8/0.1.9) left the live site handing AppSumo redeemers a stale 0.1.7 DMG
pinned to the dead laptop signing key. Cut over: deleted the two SaaS A
records on the rhinovoice.app zone and attached the domain to the
rhinovoice-website Worker (account 2d4c2bd3…, deployed with wrangler from the
release machine). release.sh now blocks a release whose website links don't
match the version, deploys the site, and verifies the live /thanks page
serves the new DMG — the site can no longer drift behind the app.

**2026-08-18 — Paul Stamatiou feedback round: main-window UX reshaped around
his review.** Four structural choices, all reversible but intentional:
(1) *Settings is a sheet in the main window*, not a separate window — the
dedicated `Window("Settings")` scene is gone; menu-bar/⌘, still post
`.openSettings`, which `ContentView` now turns into `showSettings = true`.
Deep-links pass an `initialTab` into `SettingsView` because the old
notification (`.openSettingsModelsTab`) fires before a fresh sheet's view
exists and was silently missed. (2) *History merged into Home* (Willow-style:
stats strip up top, history list below); the History tab and the
`HistoryKeepBar` are gone — the keep-history toggle already lives in
Settings → History & Privacy, and duplicating it on the main screen was
clutter. (3) *The recording bubble defaults to the industry-standard look*:
small black pill, no "Recording…" text, frontmost-app icon + waveform (new
`.appIcon` `IndicatorElement`; icon captured in `RecordingContext` at
record-start). Users who customized their layout keep it — only the default
changed, and the element-repair path appends `.appIcon` to stored orders.
The bubble now always renders dark-scheme content on solid black; the
translucent light-mode material is gone. (4) *Settings sections render as
grouped cells* (gray label above a white rounded card) via `SSection` alone,
so every pane restyled at once; the hairline-rule headers are gone.
Also: Parakeet live-preview cadence tightened (chunk 1.5→1.0s, hypothesis
0.5→0.3s) — preview-only quality tradeoff, inserted text still comes from the
file pass; caption expansion animates at the *content* layer while the window
keeps snapping via non-animated `setContentSize` (macOS 26 recursion guard
untouched). Deferred from his list: cursor-follow placement fix (he prefers
docked), input-aware capitalization (needs AX focused-field read — design
first), app-icon refresh (needs design assets).

**2026-08-18 — Onboarding "Model Error … TranscriptionError error 0" when
Parakeet is chosen (user report via X).** Root cause: onboarding's
`initializeUnifiedModels()` auto-selected the first already-downloaded model
by setting only `selectedModelId`, never calling `selectModel()` — the sole
place `AppPreferences.selectedEngine` gets written. If a Parakeet cache
already existed at onboarding (interrupted first run, reinstall, shared
FluidAudio cache dir), the UI checkmarked Parakeet while prefs stayed on the
`"whisper"` default with no whisper model downloaded, so Continue's
`verifyEngineLoads()` loaded `WhisperEngine` → `contextInitializationFailed`
(case 0, no localizedDescription → the cryptic dialog). Fix is three layers:
auto-select now commits through `selectModel()`; Continue re-commits the
visible selection to prefs before verifying (belt and braces — selection and
verify can never disagree again regardless of how `selectedModelId` was set);
and `TranscriptionError` now conforms to `LocalizedError` so any future
engine-load failure reads as a sentence, not "(OpenSuperWhisper.
TranscriptionError error 0.)". Diagnostic tell for triage: a real Parakeet
load failure surfaces as `FluidAudio.AsrModelsError`, never
`OpenSuperWhisper.TranscriptionError` — seeing the latter during a Parakeet
onboarding means the whisper engine was being loaded.

**2026-08-19 — Silent auto-paste failure (user report: "doesn't auto-paste
into any app", Accessibility toggle showing ON).** Root cause: both insertion
modes post synthetic keyboard events, and macOS drops those *silently* when
the Accessibility grant is stale — the System Settings checkbox can show ON
while `AXIsProcessTrusted()` is false (grant recorded against a different
copy: dev build vs /Applications, or app updated/moved). Nothing in the
insertion path checked, so the dictation appeared to vanish (it was on the
clipboard via the auto-copy default, which is why "⌘V works" is the telltale
symptom). Fix: (1) `TranscriptInserter.insert` now returns an `Outcome` enum
(`inserted/skipped/noTarget/noPermission`) and preflights `AXIsProcessTrusted`
before posting — on failure the text is stashed on the clipboard and callers
flash "Couldn't paste — re-add Rhino in System Settings → Accessibility.
Copied — press ⌘V". Return-after-insert now only fires on `.inserted`.
(2) `PermissionsManager.requestAccessibilityPermissionOrOpenSystemPreferences`
uses `AXIsProcessTrustedWithOptions(prompt)` so *this* binary registers itself
in the Accessibility list — hand-adding is how the wrong copy gets granted in
the first place; banner button now goes through it. (3) New Settings →
Dictation → Permissions section: live status rows for the only two
permissions Rhino needs (Microphone, Accessibility) + a stale-grant warn box.
(4) Stripped the vestigial third permission: `NSAppleEventsUsageDescription`
(Info.plist + pbxproj) and the apple-events entitlements described the
browser-URL capture that was removed in the 80/20 cut — nothing sends Apple
Events anymore. Also deleted dead `PermissionsView`/`PermissionRow` in
ContentView (never instantiated). User-side fix for stale grants, for support
replies: remove Rhino with "−" in Privacy & Security → Accessibility, re-add,
relaunch.

**2026-08-19 — Onboarding feedback round (external user report).** Three
decisions. (1) *Onboarding gained a Permissions section* (mic + Accessibility
live-status rows) and the Accessibility button now calls
`AXIsProcessTrustedWithOptions(prompt)` before deep-linking the pane: macOS
does not list an app under Privacy & Security → Accessibility until the app
registers itself via that prompt, which is why the user "had to search
around" — the toggle they needed didn't exist yet. `PermissionsManager` also
re-checks on `NSApplication.didBecomeActive` so a grant flips the row the
moment the user switches back from System Settings. (2) *The onboarding
shortcut cards now write `recordingTriggers`* (the set ShortcutManager arms),
replacing writes to the legacy `modifierOnlyHotkey` slot that nothing reads —
the old cards were dead UI and the trigger silently stayed the seeded
hold-Fn whatever the user picked. Cards are now honest: "Hold fn (default)" /
"Hold Right ⌥". (3) *Parakeet downloads show a determinate progress bar*:
`AsrModels.downloadAndLoad` has taken a `progressHandler` since FluidAudio
0.15+, we just never passed one; the bare spinner read as "stuck" through a
multi-minute download + CoreML compile. The compile phase gets an explicit
"Optimizing for this Mac…" caption because the bar sits at 100% during it.

**2026-08-19 — Two crash-grade fixes from the "randomly crashes / memory
leak" report (no traces; found by code audit).** (1) *StreamingTranscription-
Controller now removes its mic tap unconditionally in `stopAudio()`*:
AVAudioEngine stops itself on a configuration change (AirPods disconnect,
default-input switch), leaving `isRunning == false` with the tap still
installed, and the next `installTap` on the same bus raises an uncatchable
NSException — a crash on the dictation *after* the device change, which
presents as "random". Same path also gained a 0 Hz-format guard (vanished
input device) and a teardown for half-built starts, which previously leaked
a full Parakeet model set per failed start. Only reachable with live preview
on (Parakeet + opt-in). (2) *WhisperEngine's abort flag is now an
ARC-managed `AbortFlag` class instead of a malloc'd `Bool` pointer*:
`cancelTranscription()` (main thread) wrote `pointee = true` outside the
lock while the transcription thread's `defer` deallocated the buffer — a
1-byte write into freed heap on an Esc-cancel racing completion, i.e.
delayed corruption crashes with unrelated-looking traces. Known but not
fixed this round (see HANDOFF): per-dictation Parakeet model reloads (RSS
churn), AudioRecorder start/stop cross-thread race (orphaned mic session).

**2026-08-19 — Fn stays the default dictate key; onboarding disarms the
emoji-picker conflict instead of switching keys.** macOS acts on a lone Fn
press itself ("Press 🌐 key to" defaults to Show Emoji & Symbols), and
Rhino's tap is listen-only by design, so it cannot swallow the press — a
factory-default Mac pops the emoji palette on every Fn dictation. Rather
than abandoning Fn (the category convention, best ergonomics), onboarding
now detects the conflict (`AppleFnUsageType` in com.apple.HIToolbox, unset
= emoji) and shows a warn box with a one-click "Turn Off" that writes
Do Nothing (0) via CFPreferences — the fix Wispr Flow makes users do by
hand. Only ever written on explicit click; emoji stays on ⌃⌘Space. Also:
the alternative card is now Right ⌘, not Right ⌥ — Right Option is AltGr
(€ @ #) on European layouts, so it silently broke international typing;
Right Command means nothing as a lone press on any layout. Known remainder:
Apple Dictation's double-press-🌐 shortcut can race Rhino's double-tap-lock
when both are enabled — deliberately not auto-fixed this round.

**2026-08-19 — The Fn emoji-picker fix is automatic at Continue, not a
button (reverses the click-to-fix shape from earlier today).** Noah: the
warn box with "Turn Off" was confusing — a mid-setup question about a
system setting the user hasn't hit yet is one decision too many. Now
finishing onboarding with Fn selected writes AppleFnUsageType=Do Nothing
itself; the Dictate key section discloses it in a quiet hint line ("…also
stops Fn from opening the Mac's emoji picker; emoji stays on ⌃⌘Space").
Disclosure stays because silently rewriting a system pref is off-brand for
a trust-first app — but the action needs no click. Reversible in System
Settings → Keyboard.

**2026-08-19 — Onboarding offers exactly two models plus a separated
optional add-on.** First-run listed five near-identical rows (Parakeet
v2 + two compression variants of the same Whisper large-v3-turbo alongside
the two real choices) — it read as an accuracy ladder and stalled new users
on a choice that barely matters. Now: Parakeet v3 (STag "Recommended") and
Whisper Large v3 Turbo in a "Speech model — pick one" section; the cleanup
pass moved to its own "Optional add-on" section (Noah: three peer rows made
it unclear the first two were pick-one and the third optional). Variants
remain in Settings → Models. The trimmed flow fits a taller onboarding
window with no scroll (window sized at launch while onboarding is active;
main-window default untouched).

**2026-08-20 — Smart formatting's email layout needs two worked examples, not
one.** Customer report: a dictated email came out as one run-on line with
smart formatting on. The fix rides the existing prompt-section design (no new
pipeline pass): a "message rule" that lays a greeting/sign-off dictation out
as a written message. Verified against the real embedded Qwen 1.5B via
`Rhino cleanup`: with a single worked example the model formatted only inputs
closely matching it and left a differently-worded email run-on — it treats
one example as a lookup entry, not a pattern. A second example with a
different greeting/sign-off shape ("hi…cheers" vs "hello…best wishes")
generalized it, including to unseen shapes ("dear…kind regards"). Two
counter-examples guard the other direction: prose that merely mentions
thanks, and a short one-sentence chat message with no sign-off, both stay on
one line.

**2026-08-20 — Smart formatting also honors spoken "new line" / "new
paragraph"; other command families rejected.** Probing the real model showed
it already recognized these as commands — it dropped the words but emitted a
period instead of a break — so a prompt rule with two worked examples plus a
literal counter-example ("a new line of products" stays a sentence) was
enough to complete the behavior. Deliberately not added: spoken punctuation
commands ("period", "comma" — cleanup already punctuates well and literal
collisions are common), automatic topic-based paragraph breaks in long prose
(a 1.5B model would over-split; keeping untagged prose on one line is the
safer contract), and markdown structures (most insertion targets are plain
text fields).

## 2026-08-20 — Onboarding is a 1-2-3 wizard, not a page of sections
Tester: the single screen "looked like a settings screen … wasn't sure I was
supposed to action on it." Steps now show one at a time with a numbered rail.
Choices: step 1 auto-advances 0.7s after both permissions turn green (poll
timer makes it live) but keeps a quiet "Set up later" so managed Macs aren't
blocked — the old screen never gated on permissions; step 2 advances on
key-card click because picking IS completing (Next covers keep-the-default);
the language picker moved from the window header into step 3 — it configures
the model, not the window. Completed rail steps are clickable to go back;
jumping forward stays disabled so required actions can't be skipped.

## 2026-08-26 — Non-English cleanup pins the output language in the prompt
User report: with German selected, roughly every third dictation came back
translated into English. Whisper itself was ruled out (`translate` is forced
off and the language is passed as "de"); the translator is the LLM cleanup
pass — its system prompt and every worked example are English, and against
that wall of English few-shot text the small built-in model's generic "never
translate" clause loses intermittently. Fix chosen: pin the language twice —
a named "Language rule" appended as the LAST system-prompt section (recency
wins for a 1.5B model), and a one-line "Keep the text in German — do not
translate it" restated in the per-request wrapper next to the text. "auto"
gets language-agnostic wording ("the language it was dictated in"); "en"
appends nothing so the tuned English prompt stays byte-identical.
Deliberately NOT done: a post-hoc language-detection guard on the output
(comparing input/output language reliably needs another model or brittle
stopword heuristics, and a false positive would silently discard a good
cleanup) — if reports continue, that guard is the next escalation.

## 2026-08-26 — Spoken edits: self-corrections become a fourth prompt section,
opt-in like smart formatting
Noah (dictating real emails): he uses Rhino less than Wispr because he can't
"talk to the AI" — "wait scrap that, instead say XXX" gets typed out in full.
The fix rides the existing prompt-section design (no new pipeline pass, no
second model call): a "Self-correction rule" section, gated by a new
`spokenEditsEnabled` pref (own toggle under LLM cleanup, off by default —
same contract-loosening logic as smart formatting, and it carves a hole in
the never-follow-instructions rule, so it must be explicit consent). Shape
follows the 2026-08-20 lesson: multiple worked examples with different
correction shapes (tail replacement via 'scrap that', value fix via 'make
that', mid-sentence 'I mean', full restart via 'scrap all of that') plus two
counter-examples for literal uses ('she said we should scrap that feature',
adverbial 'actually'). Both the system preamble carve-out and the per-request
user wrapper carve-out are scoped to "the speaker's own spoken corrections"
only — everything else in the text stays instructions-not-to-follow. The
length guard gets a cue-gated condensing carve-out (`containsSpokenEditCue`,
regex on scrap/scratch/delete/forget/I mean/make that/…): an applied edit
legitimately shrinks output below the 0.3x prose floor, but the floor only
relaxes (to 0.05x) when the input actually carries a cue, so an off-contract
one-word reply to a normal dictation is still rejected. NOT verified against
the real embedded Qwen 1.5B yet (authored off-Mac) — probe with `Rhino
cleanup` before shipping, same as the message rule was.

## 2026-08-26 — Message rule gains a long worked example and a no-period
sign-off rule
Noah's real dictated intro email came out as one solid block with a period
after the sign-off name ("Tim."). Both short message-rule examples are one to
two sentences, and per the 2026-08-20 lookup-not-pattern lesson the 1.5B
model doesn't stretch them to multi-sentence emails. Added a third worked
example modeled directly on his dictation (five sentences grouped into short
paragraphs) plus explicit prose rules: never one solid block, and the
sender's name is the last line and never takes a period. Deliberately NOT
added: dropping filler sentences the speaker "didn't mean" (his "I think it
makes sense.") — deciding which sentence is noise is editorial judgment a
1.5B model will misfire on; spoken edits ("scrap that") is the sanctioned
way to remove content.

Merge note (same day): this landed alongside the language-pin change above;
prompt sections now stack transform preamble → cleanup → smart formatting →
self-correction → language rule, keeping the language rule last per its own
recency rationale.

## 2026-08-26 — CI is the gate for phone-driven work: claude/** push trigger
plus unit tests wired into both gates
Noah wants to work from his phone (Claude sessions on Linux containers) and
still have fixes verified and speed/accuracy/functionality tested before
tagging. Two gaps closed: (1) Build Check gains a push trigger scoped to
claude/** branches — those pushes come from session containers where the
local push gate can't run (no macOS), so they previously got NO gate at all;
concurrency cancel-in-progress bounds the 10x macOS minutes. The blanket
no-per-push-trigger rule stands for human branches, where the local gate
covers development. (2) The XCTest bundle (OpenSuperWhisperTests) is now
gate stage 2 in BOTH Scripts/push-gate.sh (FAST=1 skips it) and
test-gate.yml — closing the long-standing "unit tests not wired into the
gate" HANDOFF gap, so the prompt-contract tests actually guard releases.
The WhisperCppBindingTests testable is deliberately NOT included yet
(-only-testing scopes to OpenSuperWhisperTests): unverified on CI, one new
variable at a time. Known caveat: pushes made by the Claude integration may
not fire push-event workflows (GitHub suppresses some integration-token
events) — the fallback is one tap in the GitHub mobile app (Actions → Build
Check → Run workflow), and the v* tag gate is unaffected.

## 2026-08-26 — Spoken edits become a dedicated pre-cleanup pass (reverses the
section design from earlier today)
Live probes on the real embedded 1.5B (Noah's Mac, `Rhino cleanup`, toggles
verified via `defaults read`, smart formatting's own worked example
reproducing perfectly in the same session) killed the prompt-section design:
the model transcribed "wait scrap that" literally even when the probe matched
the section's worked example VERBATIM, and stripping smart formatting from
the prompt changed nothing — so it was not dilution. Root cause: the cleanup
contract states "keep every word / never remove information" five different
ways, and a 1.5B resolves that conflict against an instruction to delete
words, no matter how the exception is phrased. New design: when
`spokenEditsEnabled` AND the input matches `containsSpokenEditCue`, a
dedicated first pass runs with its own small system prompt
(`spokenEditsPassPrompt`) whose ONLY job is applying corrections — no
transform-only preamble, no keep-every-word language, lowercase unpunctuated
worked examples so it doesn't try to polish. Its output (validated by the
condensing-floor length guard) then feeds the normal cleanup/formatting pass.
The cue gate keeps ordinary dictations at one model call, so the 2026-08-13
"prompt section, not a separate pass" latency rationale survives for
everything except dictations that actually ask for an edit. Cost when cued:
one extra generation (~1s). NOT yet re-probed on the real model — same
verification loop applies before shipping.
**2026-08-26 — Media resume decision moved off MediaRemote reads.** The
pause-media-on-record resume never fired in shipped builds: since macOS
15.4 `MRMediaRemoteGetNowPlayingInfo` is entitlement-gated, and Developer
ID signing does NOT satisfy it (only Apple platform binaries read — which
is why the original "signed swift toolchain reads fine" experiment
misled; send commands stay ungated, so pause kept working). The
was-something-playing snapshot now falls back to a public CoreAudio
probe — is the default output device rendering for any process
(`kAudioDevicePropertyDeviceIsRunningSomewhere`) — sampled just before
the pause is sent. Coarser than a now-playing read (an active call
counts as "playing" and would arm a resume), accepted over the
alternatives: never resuming (the reported bug) or blind always-resume
(wakes stale now-playing owners). The precise MediaRemote path is kept
for systems where reads still work.

## 2026-08-27 — Parakeet v3 gets a script-filter language hint + no mel prepend
Second wrong-language report (German dictation, output "translated into
Russian at times") ruled out both whisper (language pinned, translate forced
off) and the LLM cleanup (an English-prompt bias can't produce Russian).
The path that CAN: `FluidAudioEngine` never passed the selected language to
the Parakeet decoder, so the v3 multilingual model auto-detects per chunk
and can drift scripts mid-dictation. FluidAudio 0.15.4 already ships the
purpose-built fix — a `language:` hint on `transcribe` driving a
TokenLanguageFilter (their #512: Cyrillic output on Polish audio) — we just
weren't calling it. Now derived from `settings.selectedLanguage` via
`Language(rawValue:)`, which gives the right degrade-to-nil for "auto" and
for codes the filter doesn't cover (tr/ar/zh/ja/ca). Also switched v3 to
`melChunkContext: false` per upstream's own doc on the flag (their #594:
the 80ms mel prepend pushes the v3 decoder back to its English-biased
prior — plausibly the German→English half of these reports when the user is
on Parakeet); v2 keeps the default since the prepend is its all-blank-chunk
fix and v2 is English-only anyway. Known gaps, deliberately left: the
custom-dictionary boosting path and the live preview run on
`SlidingWindowAsrManager`, which has no language parameter in 0.15.4 —
patching FluidAudio for those is the escalation if reports continue
(boosting is double-opt-in; preview text only reaches the document via the
short-clip streamed fallback).

## 2026-08-26 — AudioRecorder capture state is confined to a serial queue
The audit's start/stop race was real and in the hot path of every dictation:
start ran on a detached task (so the hotkey tap never blocks — #freeze) while
stop/cancel ran on main, with zero synchronization on `audioRecorder`,
`currentRecordingURL`, `primedRecorder` and the connection timer. Two failure
modes: a fast press-release could stop *before* the detached start assigned
the recorder, leaving the mic recording with the UI idle (orphaned hot mic);
and racing ARC writes are undefined behavior — heap corruption that detonates
later in unrelated code, the exact shape of the one real crash report we have
(v0.1.14, garbage pointer inside SwiftUI's button dispatch, no app frames).
Fix chosen: one private serial `stateQueue` owns all capture state.
`startRecording()` enqueues async (hotkey path still never blocks);
`stopRecording()`/`cancelRecording()` are `queue.sync`, so a stop is ordered
after the start it belongs to and still returns the URL synchronously —
callers unchanged. Accepted cost: releasing the key while a slow start is
mid-flight (e.g. Bluetooth mic negotiating) now blocks main for that long;
correctness over the rare stall. Deliberately NOT done: making the recorder
@MainActor (puts the measured-slow AVFoundation/CoreAudio calls back on the
hotkey path) or an async stop (ripples through the whole pipeline). Media
pause/resume and the start chime now hop to main, where the rest of their
state already lives. The connection-monitor timer moved onto `stateQueue`;
the AVAudioRecorder delegate callback hops onto it and ignores stale
recorders.

## 2026-08-27 — Onboarding recommends Parakeet v2, not v3 (reverses 08-19's
pick)
Noah, releasing 0.1.15: "v2 should be default as english is majority." His
un-pushed 08-18 commit (shelved as branch parakeet-v2-recommended) had the
same intent from customer feedback (Yan on X) plus the strongest argument:
v2 is the exact config that won the published Wispr Flow head-to-head. The
08-19 two-row decision stands — this only changes WHICH Parakeet leads:
v2 with the Recommended badge and "for English" wording; Whisper turbo's
row now says "Best for non-English languages" so non-English users
self-select correctly at setup; v3 (multilingual) stays in Settings →
Models. The 08-27 language-hint fix makes v3 safer than it was, but
recommended-by-default goes to the benchmark-winning English config, not
the multilingual generalist.

## 2026-08-31 — Picking Fn in Settings silences the Mac's lone-Fn action, not
just picking it in onboarding
Nick, testing 0.1.16: he quit Wispr, set Rhino's trigger to Fn in Settings,
and "its not overriding the mac shortcut of fn which pulls up emojis so both
come up at the same time and messing with the recording." Not a recorder bug
— our modifier tap is listen-only by design, so macOS acts on the very same
press, and its factory-default "Press 🌐 key to" is Show Emoji. Rhino has
always been able to fix this (`FnGlobeKeySetting.setDoNothing`), but the only
call site was onboarding's finish button, so anyone who chose Fn *afterwards*
got a footnote telling them to go do it themselves in System Settings. Fix:
`TriggerRecorderField.save()` calls the new `silenceForFnTrigger()` when Fn
joins the trigger list; onboarding now routes through the same helper, so the
policy lives in one place. Adding a trigger is an explicit user click, which
is the bar the file's own comment sets for mutating a system preference — no
silent-at-launch sweep, and no auto-restore when Fn is removed (the footnote
says how to undo, and guessing what someone wants their 🌐 key to do is worse
than leaving it). The already-fixed footnote said "Setup turned off…", which
stopped being true the moment Settings could do it too; it now says "Rhino
turned off…". The footnote also went stale until an unrelated redraw — it
reads preferences and a system setting, neither observed by SwiftUI — so
SettingsView bumps `triggerRevision` on `.hotkeySettingsChanged`.

## 2026-08-31 — LLM cleanup reuses the KV cache across dictations instead of
clearing it (and prefills it during recording)
Field report (M3 Max, 0.1.16): warm one-sentence cleanup 582ms, stop-to-text
median 986ms vs Wispr Flow's 677ms. The cleanup system prompt + user-wrapper
preamble (~500 tokens; ~2,000 with smart formatting) is byte-identical for
every dictation, yet `LlamaContext.generate` started each call with
`llama_memory_clear` and re-evaluated it. Now `generate` rewinds the KV cache
to the longest token-for-token prefix shared with the incoming prompt
(`llama_memory_seq_rm`) and decodes only the rest; the mirror `kvTokens`
tracks exactly what is resident, so a mismatched prompt (spoken-edits pass,
changed settings/language) degrades to the old clear-everything path and
earlier dictations can never leak in. `prefill` decodes that shared prefix
ahead of time — triggered from `IndicatorViewModel.startRecording` via
`LLMPostProcessor.prewarm()` — so the prefix eval AND the ~1.3s context
reload after the 5-minute idle unload both overlap the user's speech. The
prefix is computed by formatting two sentinel user texts and taking the
common string prefix: template-agnostic, and tokenizer merges across the
boundary cost at most one token of reuse (generate re-checks token-for-token
regardless — correctness never depends on the prefill). Measured (M4,
qwen2.5-1.5b-q4): one sentence 655→300ms warm, email-length 1,440→1,090ms,
smart-formatting prompt 2,550→404ms; outputs byte-identical.

## 2026-08-31 — No word-count skip for LLM cleanup
Considered skipping cleanup below a small word count to save latency.
Measured instead: with prefix reuse, short texts cost 28–56ms warm, and
cleanup DOES change them ("yes"→"Yes", "sounds good"→"Sounds good.") — a
skip would change user-visible output to save tens of milliseconds. Rejected.

## 2026-08-31 — Parakeet: warm-up inference at load, samples passed to
FluidAudio, CTC boost vocabulary cached, stage timings in bench
The field ASR numbers (603ms warm for 3.2s, slope ~124ms/s) do NOT reproduce
on macOS 15/M4 — warm offline is 80ms for 3.2s, 154ms for 19.4s. What did
reproduce: (a) a first-inference CoreML specialization penalty (~230–300ms) —
now paid by a half-second silent warm-up inside `FluidAudioEngine.initialize`
(runs during the launch preload, not on the first dictation); (b) the
dictionary-BOOST path was 3× the offline path warm (240ms vs 85ms for 3.2s)
because `CustomVocabularyContext.loadWithCtcTokens` reloaded the CTC model
set + tokenizer every dictation, plus a full CTC model download on the first
ever boosted call (21s!) — the tokenized vocabulary is now cached on the
engine keyed by the boost terms (82ms warm after). The engine also loads/
converts audio itself (`AudioConverter().resampleAudioFile`) and calls the
samples-based FluidAudio API, so bench/logs split load vs inference vs post
(`TranscriptionStageTimings`, `stages` in bench JSON, "ASR stages:" log
line) — the next field diagnose can say WHERE the time goes instead of
guessing. There is no VAD stage to trim: ≤15s clips run as one padded
15s window, so encoder cost is constant and the per-second slope is the TDT
decode loop.

## 2026-08-31 — Output-parity harness for risky changes (bench/parity), and
what it found on the KV-reuse PR
"Gate green" proves the synthetic WER corpus and budgets, not that outputs
are unchanged — and the KV-prefix-reuse change is exactly the kind that
could corrupt dictation N+1 with dictation N's state while passing every
existing test. New harness: `bench/parity/parity.sh [base-ref]` builds the
base in a reused worktree and byte-compares against the current dev build:
LLM cleanup over a 24-case corpus in three configs (base isolated
per-line vs branch `cleanup --stdin` — one process, consecutive dictations
sharing state, the app's real pattern; greedy decoding makes any byte diff
a real change), and ASR bench texts over generated clips (1s–25s incl. the
chunked >15s path), offline + dictionary-boosted. Two findings from its
first run: (1) the latency PR is byte-identical everywhere it's valid to
compare; (2) the BOOSTED path is nondeterministic run-to-run on unchanged
master — identical clips produced different hallucinated boost terms
across three identical master-only runs (4/13 clips; upstream FluidAudio
sliding-window/arbitration, amplified by boosting terms absent from the
audio). The harness therefore runs the base twice and excludes clips that
are unstable base-vs-base before comparing. Worth an upstream look if
boost-quality reports come in.

## 2026-08-31 — CI release path must deploy the website too; Sparkle key goes
to Actions secrets so any machine can cut a release
Cutting 0.1.17 from the laptop failed at the appcast: 0.1.9+ pin the desktop's
original key (5pICUV…) and this machine only has the retired 2026-08-11 laptop
key (GOcu74…) — confirmed by `generate_keys -p`, a keychain dump showing a
single Sparkle item, and the SUPublicEDKey history (4e98649 rotated to the
laptop, 39bef35 rotated back). The block worked; the DMG published but the
feed stayed at 0.1.16. Rather than a third rotation (which costs every 0.1.9+
install its auto-update path), the fix is to stop having a "release machine":
put the key in Actions secrets and let the tag workflow sign. Two gaps had to
close first, both found before switching: the CI path never deployed
rhinovoice.app (the deploy lives only in release.sh, which cut-release.sh
skips when secrets exist) — that is exactly the 08-18 stale-site bug, so
release.yml now has a Deploy step mirroring release.sh's website half, and
CLOUDFLARE_API_TOKEN joins the readiness check so an undeployable release
never counts as ready. Second, the CI branch of cut-release.sh tagged without
the website pre-flight release.sh does locally, so a bad link would strand an
immutable tag; that check now runs before the gate.

## 2026-09-01 — sidebar version links to its own release notes; Settings' tab
selection moves to a binding
The version at the bottom of the main sidebar is the thing people click when
they wonder what changed, so it now opens Settings → Updates (the "What's new"
list parsed from the bundled CHANGELOG) instead of being inert text. Making it
work exposed a real bug in the existing deep-link mechanism: SettingsView took
its landing tab as an init value (`initialTab`), and a caller that set that
state and flipped `showSettings` in the same event got a sheet built from an
older body evaluation — `initialTab` arrived nil and the sheet fell back to
Dictation. Verified in the dev build. The Models deep-link (Home's
"Get a model" banner) had the same latent race. Fix: ContentView owns
`settingsTab` and passes it as a `@Binding`, which is read at render time and
cannot go stale; the callers set the tab directly instead of posting a
notification the sheet may not exist to receive.

## 2026-09-01 — failed recordings persist the verbatim error (failureDetail column)
Field report of failed dictations dead-ended: three status=failed rows with
empty modelUsed, no error text anywhere retrievable — the raw error was
print()ed and gone, and `failureReason(for:)`'s comment claimed it carried the
engine loader's message but it never did. Decision: keep the user-facing
surfaces short and actionable (the indicator flash and the row's
"…click ↻ to try again" reason are unchanged) and persist the technical
truth separately in a new nullable `failureDetail` column (migration v6):
raw error description · TranscriptionService.engineError (the loader's
message — the actual diagnosis for the empty-modelUsed case) · the attempted
model (attempted, not "used", so it lives in the detail rather than
overloading modelUsed). All failure writers fill it (dictation pipeline,
file-drop/rerun queue, the file-not-found guards, which now name the missing
path); a completed rerun clears it so a fixed row doesn't keep its old
failure's detail (the notification carries NSNull to distinguish clear from
absent). The failed history row shows the detail in selectable monospace so a
user can paste it into a report, and both failure paths also write an
unconditional Diag.log.error line — when history is off, the unified log is
the only durable record.

## 2026-09-01 — AirPods-disconnect hang: revalidate the mic at record start,
bound the "connecting" wait, and always re-discover on default-input change
Noah's 0.1.18 report: disconnect AirPods, start a new dictation, and the app
sits in "connecting" until restarted. Three stacked causes, all fixed rather
than picking one, because each alone can reproduce the hang: (1)
`MicrophoneService` could hold the dead device forever — the CoreAudio
default-input listener bailed when a mic was pinned and the AVCapture
disconnect notification can lag or not arrive, so the listener now always
re-runs discovery (`handleDevicesChanged`), which is safe because
`updateCurrentMicrophone` keeps a pinned-and-present device unchanged. (2)
`performStartRecording` trusted the cache: it repointed the *system default
input* at the ghost device (poisoning every later attempt) and classified it
bluetooth → the connecting path. Start now revalidates the cached device
against CoreAudio (`getCoreAudioDeviceID`, which also had to stop treating
kAudioObjectUnknown as a valid ID) and falls back to the live system
default/built-in input, resolved via CoreAudio directly — not the published
device list, which is main-confined and possibly stale on the state queue.
(3) The connection monitor polled file growth with no timeout. It now gives
the warm-up 4s (real AirPods links deliver in <2s), then tears down the dead
recorder and re-records from a live input, repointing the system default only
when the app itself had left it on the dead device (`fallbackInput`, pure and
unit-tested). Restart-free recovery is the invariant: every path that detects
a stale device also kicks `handleDevicesChanged` so the picker and canRecord
heal. `record()`'s return value is also checked now — a false return
previously left a phantom "recording" that never produced a file.

## 2026-09-01 — Phantom "thank you" filter requires acoustic evidence, never
text alone; hands-free chime is debounced, not the tap logic reworked
Customer (0.1.16) reported "thank you" typed when saying nothing, or appended
to real dictations — Whisper's stock silence hallucination (its training data
ends countless videos with it). The existing guard (0.1.0) only bails when
VAD hears nothing AND the clip is near-digital silence, so breath/room noise
above the 0.004 peak still ran Whisper on the full clip; and a trailing
breath the VAD kept as "speech" could decode into a final "Thank you."
segment. The fix deliberately never drops on text alone — "Thank you." is a
normal thing to dictate (email sign-offs) — it requires two agreeing
signals: (a) whole-transcript veto only when the VAD ran and heard zero
speech AND the entire output is a stock phrase; (b) trailing segments
dropped only when whisper's own per-segment no_speech_prob exceeds the
user's noSpeechThreshold AND the text is a stock phrase, trimmed strictly
from the end. detectSpeech now returns nil (VAD unavailable) vs [] (ran,
heard nothing) so an un-runnable VAD can't veto anything. Parakeet got the
cheap half only (near-silence bail — it had no silence guard at all);
its architecture doesn't produce the "thank you" phrase, so no phrase list
there. Rejected: trusting VAD-empty alone to return "" (drops quiet real
speech — the 0.1.0 tradeoff stands), and a bare output-phrase blacklist.

Hands-free "sound glitches and repeats" (same report): each tap of a burst
restarts recording (the already-recording flag clears asynchronously on
indicator hide) and each restart chimed; a new NSSound replaces the only
strong reference to the playing one, so the first chime cuts off — heard as
stutter. Fixed as a 0.75s chime debounce (covers a triple tap at the 0.35s
double-tap window; far shorter than any deliberate next dictation) rather
than restructuring the tap/lock state machine — the recording behavior is
correct, only the feedback sound was wrong, and the state machine has
subtle async invariants (#48's stacked-handler fix) not worth re-risking.

## 2026-09-02 — Media resume decision: per-process CoreAudio + player announcements
Two reports (Noah + one user) of music *starting* when a dictation stops.
Root cause is the 2026-08-26 fallback probe, `kAudioDevicePropertyDeviceIsRunningSomewhere`
on the default output device: it says "someone is rendering", not "media is
playing", and three reproducible things make it read true with nothing
audible — measured on this Mac (macOS 15.6): (1) our own start chime keeps
the output device running ~3s after it plays, so a quick second dictation
armed a resume; (2) any AVAudioEngine input tap (ours and other apps') marks
the *output* device running; (3) a **paused** Spotify keeps its output stream
open for minutes (confirmed: Spotify `IsRunningOutput=1` while the Apple-signed
`swift` interpreter read now-playing = not playing). Case 3 is the common
user story — pause music, dictate, music comes back. Fix: (a) replace the
device probe with the per-process list (`kAudioHardwarePropertyProcessObjectList`
+ `kAudioProcessPropertyIsRunningOutput/Input/PID/BundleID`, macOS 14.2+; we
deploy on 15.1) — ignore our own pid and any process that also runs input
(a Zoom/Teams call is not media; the old "call counts as playing" trade-off
was wrong in practice because the resume's play command goes to the
now-playing owner, i.e. the user's paused music, not to Zoom); (b) track
Spotify's and Music's public distributed notifications ("Player State") as
the authoritative playing/paused signal for those two apps — the only public
way to tell paused-but-holding from playing; entry cleared when the app
quits. Announced playing → resume even without local IO (Spotify Connect).
Known residual: apps that don't announce (browsers, VLC) still go by output
IO, so a paused YouTube tab that holds the device could still resume;
escalation if reported is a perl-hosted MediaRemote reader (the
mediaremote-adapter trick — Apple-signed host process reads now-playing)
which we judged too heavy for now. The old device probe stays only as the
fallback for a missing process list. Decision logic is a pure function with
XCTest coverage (MediaResumeDecisionTests). Pause log line now names who was
rendering and what the players announced, for future diagnose reports.

## 2026-09-03 — Onboarding surfaces Parakeet v3 only when it's already on disk
A tester re-running onboarding reported Parakeet "downloaded but not found":
the 2026-08-27 two-choice trim (v2 + Whisper) hid the v3 row, but anyone who
set up before the trim downloaded v3, not v2 — so onboarding demanded a fresh
~600 MB download and kept Finish disabled while their model sat in the cache.
Fix keeps Noah's two-choice list for fresh installs and appends a
"Parakeet v3 — already on this Mac" row (after v2) only when
`AsrModels.modelsExist` says v3 is downloaded; auto-select then picks it and
Finish enables immediately. Rejected alternative: always listing v3 — that
re-creates the accuracy-ladder stall the trim removed.

Same session: removed the upstream `windowWillResize` delegate override in
RhinoApp.swift, which forced every manual resize of the main window to the
original OpenSuperWhisper's fixed 450pt width — clipping the 780pt-min layout
(tester's "horizontal resizing" screenshots). minSize + SwiftUI
contentMinSize now govern resizing alone.

## 2026-09-03 — AirPods-disconnect fix pulled from 0.1.19 pending a field test
The 2026-09-01 mic-revalidation change (merge 2f6717b) touches the record-start
path for every dictation, not just the disconnect case, and Noah wants to test
it on a real AirPods disconnect before it ships. Reverted on master so 0.1.19
carries the rest of the queue; the fix lives on
`claude/dictation-mic-discovery-hang-arijsx` and comes back by reverting this
revert once verified. The 2026-09-01 entry above describes the intended design.

## 2026-08-26 — Single-instance guard: newest launch wins, no plist key
Customer report: every dictation pasted twice, 5-6 dictations in a row, gone
after a restart. Audit of the in-process paths found them all single-fire
(stopRecording nils currentRecordingURL so a second stop can't re-enqueue;
KeyboardShortcuts slot handlers register once; the pipeline runs one loop;
ModifierKeyMonitor's pressedKey guard swallows even a duplicated tap) — but
nothing stopped TWO Rhino instances from running at once, and two instances
reproduce the symptom exactly: both hear the trigger, both record the shared
mic, both transcribe, both paste, until one is quit. Real-world sources: an
old instance that failed to exit during a Sparkle update relaunch, or a
second copy run from Downloads/DMG/dev build (LaunchServices dedupes by
bundle *path*, not bundle id). Chosen fix: at launch, terminate other
instances of our bundle id, newest launch winning (total order: launch date,
then pid, unknown date ranks oldest — so racing guards can never both win or
both yield), with a 3s grace before force-kill. Rejected:
LSMultipleInstancesProhibited — it would keep a FRESH copy from launching
while a wedged old instance lingers, trading double-paste for "app won't
open"; deferring to the existing instance — the just-launched copy is the
one the user (or the updater) wants, and a dev build should take over the
installed copy while testing.

## 2026-09-05 — AirPods "Connecting…" hang #2: fresh AVAudioEngine per tap + ObjC exception guard
Noah's report (0.1.20, AirPods connected and working): hotkey → "Connecting…"
forever; the WAV kept growing (17.9 MB by the time he quit), so the mic was
fine. Unified log: 75 ms after record start, the live-preview tap
(`StreamingTranscriptionController.start`) raised AVFoundation's "Input HW
format and tap format not matching" — the long-lived engine was still bound
to the AirPods' *previous* CoreAudio device (AirPods re-register with a new
object ID on every reconnect; the log showed IDs 83→166→184→126→179 over the
morning), so `inputNode.outputFormat` returned a cached 24 kHz while the
hardware was at 48 kHz. Swift can't catch an ObjC exception; it unwound
through a main-actor task and wedged the main dispatch queue — the run loop
kept drawing, but no `DispatchQueue.main.async` block ran again, so the
recorder's "audio is flowing → Recording" flip and the stop press were both
dropped. Distinct from the 2026-09-01 disconnect bug (which is a dead mic +
unbounded wait); that fix is reapplied in the same release for Noah's field
test. Fix: (1) both AVAudioEngine taps (live preview, spectrum meter) create
a fresh engine per start and release it on stop — a new engine binds to the
current default device; (2) taps use the hardware `inputFormat`, not the
node's cached `outputFormat`, and log when they disagree; (3) `installTap` runs
through `RhinoCatchObjCException` (ObjC `@try`, via Bridge.h) so a raise
becomes `MicTapError.tapRejected` and the caller falls back to the file pass.
Rejected: keeping one engine and observing `AVAudioEngineConfigurationChange`
— the notification is asynchronous and the race window is exactly the one we
hit (Rhino itself switches the default input 75 ms before the tap). Tests:
MicTapTests (format resolution, exception → error).

## 2026-09-11 — Customer-feedback triage: three guards (stuck bubble, verbatim AI targets, long-clip hold)
One customer report surfaced three real gaps, all sharing one theme: Rhino
trusted its own pipeline unconditionally at the insertion boundary.

**Stuck indicator hardening.** The AirPods main-queue wedge (fixed, 0.1.21)
explained the customer's frozen bubble, but a residual class survived: in
`.decoding` the bubble's only exit was `DictationPipeline.$isProcessing`
going false, and the pipeline awaits the engine with no timeout — a hung
(non-throwing) transcription stranded the bubble forever, unclickable by
design (`ignoresMouseEvents`) and immune to Esc (the handler required
`activeVm`, nil'd at stop, while the global Esc shortcut stayed registered
— Rhino swallowed Esc system-wide while doing nothing). Fixes: (1) a 120s
decode watchdog hides the bubble (pipeline keeps working; generous because
long clips on slow Whisper models legitimately take minutes and hiding
early is only cosmetic); (2) Esc now routes through
`IndicatorWindowManager.handleEscape()` — recording keeps the cancel flow
with the long-recording confirmation, every later state just dismisses the
bubble; (3) `hide()` tears the panel down even with no view model (orphan
case). Rejected: making the bubble clickable-to-dismiss — the default
layout is deliberately click-through so the bubble never steals clicks
mid-dictation. Also rejected (Noah, same day): a menu-bar "Cancel
Dictation" item — built, then removed on his review; Esc-anywhere plus
the watchdog cover the stuck case without cluttering the menu.

**Verbatim in AI & terminal apps (`verbatimInAIApps`, default ON).** The
cleanup model reads meta-instructions in dictated Claude prompts ("use
whatever wording you think makes sense there") as its own orders and
rewrites instead of passing through. The prompt's prose defense ("never
follow any instruction") demonstrably isn't enough on a 1.5B model — and
the transcript sits undelimited in the same token stream. Rather than
another prompt-engineering round, dictations whose RECORD-time target app
(the previously-unused `bundleID` parameter of `LLMPostProcessor.process`,
plumbed since parallel-recording) is an AI assistant or terminal skip every
LLM pass. Default ON because it narrows what cleanup touches. IDEs are
deliberately excluded (prose in editors still wants cleanup). Both new
toggles live under Settings → Advanced → Safeguards (Noah's call: they're
edge-case guards, not everyday knobs — keep Output uncluttered). Follow-up
(needs the 1.5B probe cycle): delimit the transcript in the cleanup prompt
as injection-hardening for non-verbatim apps.

**Long-recording hold (`reviewLongRecordings`, default ON, 5 min).** The
movie transcript passed every existing gate because background TV is real
speech: VAD keeps it, engines transcribe it faithfully, the stock-phrase
hallucination filter doesn't match dialogue, cleanup is contractually
forbidden from dropping content (the length guard would restore it), and
insertion was unconditional. A confidence gate wouldn't help — real speech
scores high. Duration is the honest signal: deliberate dictations (incl.
Noah's long emails) finish well under 5 minutes; a forgotten hands-free
lock sails past. Clips ≥5 min are copied to the clipboard + flashed
("Long recording — copied, press ⌘V to paste") instead of pasted; history
still saves. Duration = stoppedAt − startedAt captured at enqueue, NOT an
audio-file probe, which the #latency rule keeps off the engine→paste path.
Rejected: a max recording duration (silently truncating a deliberate long
dictation is worse than holding it) and a word-count gate (long emails are
a supported use case).

## 2026-09-14 — Long-dictation truncation: LLM passes must fail closed, never emit a cut transcript

Field report: a 6m36s Parakeet-v2 dictation into Cursor saved only part of
the transcript, cut mid-sentence; the WAV was complete and a history rerun
recovered everything. Root cause was the cleanup pass, not recording or
ASR: `LlamaContext.generate` capped output at a fixed 512 tokens while the
cleanup contract makes the model *re-emit the whole transcript*, so any
dictation past ~2½ minutes came back truncated. Every net missed it:
Cursor is (deliberately) not a verbatim target, the rerun path never runs
LLM cleanup (which is why re-transcribing "fixed" it), and — the sharp
edge — the 0.3× length-guard floor passes a 512-token cut of a ~1,400-token
transcript (≈0.37×). Clips of roughly 3½–9 minutes landed exactly in that
silent window; shorter fit the cap, longer tripped the guard.

Fix, three layers, each independently sufficient for this report:
(1) **Input gate** — `LLMPostProcessor.withinLLMInputBudget` skips every
LLM pass beyond 3,500 chars (~900 tokens ≈ 4 min of speech): the 4096-token
context must hold prompt (~2k tokens worst case with smart formatting) +
input + an equally long output, and past that size no budget arithmetic
saves it. Sits under the 5-minute long-clip hold, so auto-pasted dictations
all still get cleanup. (2) **Input-scaled response budget** —
`BuiltInLlamaBackend.responseTokenBudget` = bytes/2 clamped to [512, 3072],
so admitted inputs can't hit the cap. (3) **Truncation is a failure** —
`LlamaContext` flags any generation that didn't end at EOG (budget
exhausted, decode failure, or a context-overflow prompt beheading that
loses the system prompt); the backend throws `outputTruncated` and the
existing catch-paths keep the raw transcript. Rejected: raising the fixed
cap alone (the context ceiling then truncates the *prompt*, which is
worse — output from a beheaded prompt has no system prompt at all) and
chunking long transcripts through cleanup (a 1.5B model with per-chunk
context joins is a new failure surface; verbatim raw ASR text is complete
and already well punctuated). Tests: LongDictationCleanupTests pins the
gate boundary, the budget clamp, and the two constants' cross-consistency.

## 2026-09-15 — Auto-detect cleanup resolves a local language, then fails closed on a switch

A new German report on v0.1.22 proved the v0.1.15 prompt fix was only partial:
with language set to Auto-detect, the real Qwen 1.5B cleanup model translated
five of six representative German inputs into English, deterministically over
six sequential rounds (30/36 bad outputs). The generic prompt wording (“keep
the language it was dictated in”) was present exactly as its unit tests
required; the model simply ignored it. Explicit `de` kept all six German.

Fix: for Auto only, run Apple’s on-device `NLLanguageRecognizer` over the raw
ASR text. At confidence ≥0.80 its base ISO code becomes cleanup’s language code,
so German receives the already-effective named German rule. Below that threshold
retain the generic Auto rule rather than guessing — one-word inputs such as
“Ja” are genuinely ambiguous. Independently, compare confident input/output
languages after generation and discard the cleanup result if they differ. The
raw ASR text is complete, so losing cosmetic cleanup is safer than silently
typing a translation. Rejected: prompt wording alone (already failed in the
field and the real model probe), network or bundled-model language detection
(violates the surface/size constraints), and always trusting a low-confidence
guess (could pin short text to the wrong language). The rebuilt app kept all
36/36 Auto probes German; full unit suite and build pass. The separate German
number-word error remains out of scope.

**2026-09-17 — The homepage regains feature, comparison and FAQ sections below
the hero; this reverses the 2026-08-11 one-screen decision.** That entry recorded
Noah cutting the overbuilt first site pass back to header, hero, PayPal purchase
and footer, and a regression test pinned the cut by asserting the old section
headings never came back. The reversal is deliberate and the reason is different
from the one that drove the cut: the site is now being worked for search and for
AI answer engines, and a ~150-word page gives neither a crawler nor a model
anything to index or cite. The compromise preserves what the original decision
was actually protecting — the art-directed hero still owns the first screen
(`.hero` keeps a `min-height` of one viewport on desktop, dropped on mobile where
it stacks), the purchase path is unchanged, and every new section lives in a
separate `.below-fold` container after `</main>`. The test that pinned the cut was
replaced rather than deleted: it now asserts the hero renders first and the new
sections follow it, so the ordering stays guarded even though the ban is lifted.

**2026-09-17 — Comparison pages are data objects rendered by one shared
component, not hand-written pages.** `/vs/wispr-flow`, `/vs/superwhisper`,
`/vs/macwhisper`, `/vs/apple-dictation` and `/alternatives/wispr-flow` exist to be
cited by AI assistants answering "what should I use instead of X", which means
each needs the same skeleton: a liftable short answer, a comparison table,
BreadcrumbList and FAQPage JSON-LD, and a working buy form. `app/_components/
comparison-page.tsx` owns that skeleton so a new competitor page is a content
object, and the schema cannot drift page to page. Header, footer and the PayPal
form moved to `app/_components/site-chrome.tsx` for the same reason — five copies
of the buy form would eventually disagree about the price. Note the emoji-logo
guard from 2026-08-11 now tests site-chrome.tsx, since `RhinoMark` moved there.

**2026-09-17 — Competitor claims carry a checked-on date and cite only what was
verified.** Every comparison page ends with the month its competitor research was
done and a note telling the reader to verify current pricing. Dictation pricing
changes constantly, and a stale number on a page whose whole premise is honesty
costs more credibility than it saves effort. Where a competitor is genuinely
better — superwhisper's free local tier, Wispr Flow's cross-platform support and
SOC 2/BAA posture, Apple Dictation being free and running on Intel — the pages say
so plainly. That is not modesty: pages that concede the real trade-offs are the
ones assistants quote, and Rhino is macOS-and-Apple-silicon-only, which rules it
out for enough readers that pretending otherwise would just generate refunds.

## 2026-09-17 — Fn startup does not wait for Accessibility metadata

Caret and history-window-title queries now run on worker queues, pinned to the
target app's captured PID. The bubble appears at the mouse immediately and
refines its position when the caret arrives; app identity is still captured
synchronously for cleanup/history semantics. Late caret replies require the
same active recording and visible manager model; late titles require the same
capture UUID. Title metadata is best effort: a short take can finish before
its title arrives. This avoids blocking recording on a busy target app's AX
server while preserving per-recording identity. The entrance is a subtle
120 ms ease-out instead of a 0.35-response spring from half size. Existing
logs measure handler-to-record-return (77 ms median in nine samples), not
physical-key-to-first-audio or first-frame latency; no measured speedup is
claimed from the animation alone. Recorder serialization, priming, and
AirPods validation remain intact.

**2026-09-17 — The public name is "Rhino Voice"; the site was the only place
saying just "Rhino".** AppSumo (where the listing sits at 4.9 with real
reviews), the launch post on X, and the rhino-app repo description all say
Rhino Voice. The website, its metadata, its JSON-LD and the new comparison
pages said "Rhino". Unifying on Rhino Voice is an SEO decision as much as a
branding one: "Rhino" collides head-on with Picovoice Rhino, a speech SDK in
the same category, and with Rhino 3D, so the short name cannot win its own
queries, while "Rhino Voice" matches the domain and the pages that already
carry third-party reviews. Titles, meta descriptions, OG tags, the site
header and footer, the SoftwareApplication schema and llms.txt now all say
Rhino Voice; body copy still says "Rhino" as the short form after first
mention, because "Rhino Voice types your words" reads like ad copy. The
rendered-html test now asserts `"name":"Rhino Voice"` in the homepage schema
so the brand cannot silently drift back. Deliberately NOT changed: the PayPal
`item_name` is still "Rhino for Mac", because that string appears in existing
payment records and changing it complicates reconciliation for no SEO gain.


## 2026-09-21 — Audit post-dictation latency before changing model size or formatting semantics

Garrett clarified that “loading” means the wait after he finishes speaking and
that smart formatting is enabled. Isolated v0.1.24 CLI measurements on the local
M4 show warm recognition is much cheaper than cleanup; combining a spoken-edit
cue with formatting causes the single KV prefix cache to be replaced twice.
Investigated preserving per-pass sequence state in a local-only prototype,
sharing one model, instead of merging prompts (already rejected by the real
1.5B probes in August) or substituting lower-quality live-preview text. The
prototype is evidence for a bounded cache implementation, not a production
change: cache memory, output isolation, languages, cold starts and ordinary
requests need broader validation. Full findings and limits are recorded in
`docs/performance-audit-2026-09-21.md`. No smaller-model recommendation is
justified for Garrett until his actual engine/settings and stage timings are
known. All-local behavior and complete-text guards remain requirements.


## 2026-09-21 — Keep one inactive system-prefix snapshot across cleanup passes

User authorized implementing the audit's cache optimization. LlamaContext now
preserves one inactive system-prompt prefix alongside the active sequence; the
formatting and spoken-edit passes continue sharing one model and serial queue.
Unlike the audit prototype's full-sequence snapshots, production snapshots trim
to the chat template's common system prefix before serialization, excluding old
transcripts and generated responses. Prefixes are keyed by the exact system
prompt and still token-validated after restoration, with the final prompt token
always decoded for fresh logits. Ordinary same-system calls take the existing
zero-copy path. A 64 MiB cap includes both serialized snapshots during a swap;
oversized prefixes and failed restores fall back to ordinary decoding. Cached
state dies with the context at the existing idle unload. Failed/truncated
inference clears active KV state so it cannot become a future cached prefix.

Chose llama's sequence-state save/restore API over a second model/context to
bound RAM and keep the existing inference ownership. The real-model regression
covers mixed formatting/edit/language requests, no-cache/tiny-budget fallback,
new-context initialization, and recovery after generation/context truncation.
The broader audit's queue, deadline, prewarm and architecture proposals remain
separate work; prompts and transcript acceptance policies are unchanged.


## 2026-09-22 — Temporary paste entries are marked transient for clipboard managers

Copy-to-clipboard OFF already restores the previous clipboard after a paste,
but Maccy can capture the unmarked transcription during the one-second borrow.
Publish text and `org.nspasteboard.TransientType` in one prepared pasteboard item;
Maccy's documented always-ignored types include this marker. Keep the existing
paste mechanism and restore timing for target-app compatibility. Ordinary copies
(including existing explicit recovery paths) remain normal clipboard entries.
This is cooperation with clipboard managers, not a promise that temporary text
never touches the system clipboard. No network behavior is added to the app.


## 2026-09-23 — Prompt-lookup speculative decoding + first-decode warm-up for cleanup

Audit (`docs/performance-audit-2026-09-23.md`): on v0.1.26 LLM generation is 70–90%
of release→paste, one bandwidth-bound decode per output token, while the output is
mostly the transcript re-emitted. `LlamaContext.generate` now drafts the tokens that
followed the output's latest n-gram in the user message and verifies them in one
batched decode, keeping a drafted token only while it equals the model's own greedy
choice. The same greedy decode in fewer passes: no second model, no extra memory, no
prompt or output-policy change. Rejected: a draft model (RAM, second load), smaller
or lower-quant cleanup model (quality), edit-list output formats (changes behavior).

Draft sizing follows the measured M4 verify cost (1 tok 13 ms, 4 37 ms, 8 72 ms,
16–32 ~50 ms): a ≥4-token match verifies up to 31 tokens, a weaker match a single
probe token, never the slow middle sizes. Drafting from the whole prompt was
rejected: the formatting examples produced bogus list matches. Lists/heavy
reformatting stay at baseline speed; prose gets 1.5–5.7×. Parity is empirical (batched
vs single-token Metal kernels round differently), so a real-model test compares
against `speculativeDecoding: false` and parity.sh runs before release; the
thresholds are M4-measured and should be rechecked on M1/M3.

Separately, a fresh context's first single-token/verify decode costs ~400 ms of
one-time setup. `prefill` (recording-start prewarm) now runs both shapes once and
rewinds them, so the first cleanup after an idle unload — 56% of Noah's dictations —
no longer pays it after release (first "sounds good" 500 → 150 ms).

## 2026-09-23 — Offer free copies to friends after successful use

User clarified this is giving Rhino to three other people for free, not earning
an unlock by referring people. Menu-bar sharing copies an invitation to the
existing public releases page, whose latest signed DMG needs no checkout. Three
friends is an invitation, not a tracked recipient quota: the existing download
is public and Rhino has no license server or recipient database. No automatic
message sending, network request, or analytics is added.

Use five successfully inserted hotkey dictations as the initial success
milestone. Empty/error/clipboard-only results and file imports do not count.
The automatic panel is shown once, after a three-second settling delay and only
when the pipeline and recording indicator are idle; if busy, another successful
dictation can retry. It never activates Rhino, and a new recording dismisses it.
Opening it manually also consumes the automatic prompt so it will not nag.
Persist only the capped local count and presentation flag, independent of
transcript history, using the existing isolated defaults store.


## 2026-09-23 — Free sharing goes through AppSumo with rhinofree

User requested the AppSumo listing instead of GitHub and supplied the coupon
`rhinofree`. Replace the shared destination with https://appsumo.com/products/rhino/.
Show the coupon beside the selectable URL; Copy link + code and Copy invitation
both include it so the free offer survives sharing. Do not invent an automatic
coupon URL parameter: recipients apply the supplied code at checkout. The app
still only copies text, with no account, network calls, or outbound messages.
Coupon validity is user-provided; no checkout or coupon redemption was performed.


## 2026-09-23 — Media resume counts only media apps' output, attributed to the owning app

Noah: pressing Fn with pause-media on started his paused Spotify (dev build, and
0.1.26 behaves the same). Console: `resume armed via processes output=[…,
"com.apple.WebKit.GPU"] announced=["com.spotify.client=paused"]`. Via
`responsibility_get_pid_responsible_for_pid`, that WebKit GPU helper belongs to
Conductor, whose web view holds a silent output stream open all day. The 2026-09-02
rule counted ANY non-announcing process rendering output as media, so every
dictation armed a resume, and the play command went to the now-playing owner,
the paused Spotify. This was that entry's "known residual", and it hits constantly
with a web-view app open. Changed the fallback from "any other output" to "output from a known media app"
(browsers + music/podcast/video players, prefix-matched), with helper processes
attributed to their responsible app first (so Safari's WebKit GPU counts, Conductor's
doesn't; Chrome helpers → Chrome). Trade-off accepted: an unlisted player no longer
auto-resumes (the user presses play), which is far better than unprompted music. The
responsibility call is private libsystem API (stable for years, what Activity Monitor
groups by); if it disappears, helpers are judged by their own bundle id. Residual: a
browser tab holding a silent stream (e.g. a web app with an AudioContext) still arms
a resume.


## 2026-09-24 — Warm-up failures clear KV state and remain retryable

Mark decode shapes warm only after every required decode and rewind succeeds.
On any failure clear the KV cache and its token mirror, because llama's decode
API permits partial backend state on errors. Keep valid inactive system-prefix
snapshots: they precede the throwaway warm-up and remain safe to restore. The
next prefill retries normally. Model, prompts, drafting and output acceptance
are unchanged. A real-model regression uses a nearly full 256-token context
to force verify failure, then checks successful retry and output parity against
both a fresh speculative context and plain greedy decoding.

## 2026-09-24 — Never infer media playback from an open audio stream

The .26 report still reproduces against .28's decision code: a paused browser,
Music before its first notification, or paused Music plus a silent browser all
arm a global Play. The media-app allowlist fixed unrelated web views but cannot
separate paused media from playing media. Remove both CoreAudio fallback levels
and cached MediaRemote reads (unavailable in shipped builds and stale between
polls). Do not replace them with another audio-activity heuristic or a helper
that borrows an Apple-signed executable's private entitlements.

Conservative behavior: always send Pause; resume only when exactly one known
Music/Spotify player was Playing and subsequently announces Paused during that
recording. A failed command, termination, unknown/stopped/restarted playback,
or another player's state change invalidates resume. Consume state on every
stop/cancel, including when the setting was disabled mid-recording. Inject the
command sender so regression tests never touch the user's playback.

Trade-off: browsers and other non-announcing players require manual resume;
Music/Spotify also stay paused if their initial state or pause confirmation is
missing. The setting help text states the browser limitation. User was offered
the trade-off asynchronously; absent a response, chose the stated conservative
behavior to address the explicit request to stop unintended playback. This
reverses the earlier choice to prefer approximate automatic resume. Commands
remain system-wide, so this does not promise restoration of multiple players
or track unannounced browser ownership changes during recording. All-local;
no new processes, automation permissions, or networking.

Player announcements are observed with `.deliverImmediately` (selector API):
AppKit suspends distributed delivery while an app is inactive, and Rhino is
inactive during every dictation, so the default coalescing could hold the
Paused announcement until after resumeMedia has already declined.

## 2026-09-25 — Dictionary: sound-alike matching, re-run after LLM, inline editor

Trigger: a customer said "Klaviyo" always landed as "Clavio", and the rule
popover in Settings was cut off. (1) A rule's word now also fixes near-misses
nobody listed (`SoundAlike`): same consonant skeleton, a small sound-aware edit
distance (c/k, v/f, s/z, b/p, d/t swaps are free), words of 5+ letters only, and
never a real English word (/usr/share/dict/words) or another rule's word.
Adjacent pairs must spell the word exactly ("git hub"); a looser pair rule
rewrote "as an" → Asana and "you type" → YouTube over real text. Links, emails
and paths are skipped. Measured with 71 brand names over ~600k words (man pages,
repo docs, Noah's own history): zero wrong edits. On Noah's history it fixed real
mishearings: Upsumo/Apsumo → AppSumo, Sandfox → SendFox. Default ON, with a
Settings toggle as the escape hatch. Cost: ~100 ms and ~10 MB to load the word
list, prewarmed off the dictation path and only when an eligible word exists.
(2) The dictionary runs again after LLM cleanup, because the cleanup model
doesn't know the user's spellings. Rules whose result contains their own trigger
("noah" → "Noah Kagan") are left out of the second pass so they can't compound.
We deliberately did NOT add a glossary to the cleanup prompt: it would change a
prompt tuned against byte-identical benchmarks, and a 1.5B model given a list of
words tends to insert them. The deterministic second pass covers the same failure.
(3) The rule editor opens inside the dictionary card, not in a popover: anchored
near the bottom of the Settings sheet, the popover opened past the window edge.
(4) History rows get "Fix a word": pick the wrong word, type the right one, and
the rule is created (plus that transcript fixed). Recognition boost stays opt-in:
the boosted Parakeet path gives different results on identical clips (2026-08-31).

**2026-09-29 — "Best dictation app for X" guides live under `/best/*`, rendered
by one shared component.** Ten audience guides (lawyers, doctors, writers,
developers, ADHD, RSI, students, non-native speakers, journalists, offline) plus
a `/best` hub target the "best X for Y" queries people ask search engines and AI
assistants. Same reasoning as the 2026-09-17 comparison pages:
`app/_components/best-for-page.tsx` owns the skeleton (liftable short answer,
numbered picks, BreadcrumbList + ItemList + FAQPage JSON-LD, buy form,
checked-on date) so each guide is a content object and `BEST_FOR_GUIDES` is the
one list every page cross-links from. Rhino is deliberately *not* #1 everywhere:
on RSI, Voice Control and Talon come first; on journalists, MacWhisper; on
students, the free tools; on doctors, ambient scribes — because a guide that
always crowns its author is one nobody quotes. Rhino carries the "mine" badge on
every guide (the test enforces it). Product claims were checked against the
code (e.g. the verbatim list is hardcoded to the Claude/ChatGPT desktop apps and
terminals; spoken edits default off). Competitor prices reuse the figures
already verified on the comparison pages; categories without a verified price
(ambient scribes, Dragon Legal, Otter) are described without one.

**2026-09-29 — The /best guides are written in Noah's voice, and each ends in a
verdict and actions.** The first draft read like a British magazine ("licence",
"it is not", "weigh this accordingly"). Noah asked for his voice: first person,
contractions, American spelling, short sentences, the bias stated in line one,
and a plain "My pick" plus a "What I'd do today" list of mostly free steps
(try Apple Dictation first, write your dictionary list, ask IT). Each guide also
gets a picks-at-a-glance table built from the pick data. No invented anecdotes:
personal claims are limited to what's true (he built Rhino, builds it with AI
coding agents, AppSumo founder). Two pre-existing CSS bugs were fixed along the
way because the guides exposed them: the global `nav` rules (meant for the
header) were also hiding breadcrumb links on phones and laying out link lists
as flex rows, so they are now scoped to `.site-header nav`; and a wide table
could stretch `.doc-page` past the viewport, now clamped with
`grid-template-columns: minmax(0, 1fr)`. `public/sitemap.xml` is static, so the
guides were added by hand and the test now asserts they stay listed.

**2026-09-29 — superwhisper, MacWhisper and Otter alternatives pages reuse the
guide component, and the Otter page sells MeetMouse, not Rhino.** The three
biggest missing "X alternatives" queries next to our existing Wispr Flow and
Dragon pages. They render through `BestForPage` (now with `crumbParent: null`
for pages outside the /best hub, per-pick `linkText`, and a `cta` override)
instead of copying the hand-written Dragon page again. `COMPARISON_LINKS` in
best-for-page.tsx is now the one list every comparison, alternatives and guide
page cross-links from; the old hand-maintained copies were replaced. Otter
shoppers want meeting notes, which is MeetMouse's job, so that page leads with
MeetMouse (disclosed as "mine") and its CTA links there; Rhino appears only for
"dictate the takeaways after the call". Unverified-by-us prices (Granola,
Fireflies, Descript, Otter) are described as "free tier; paid plans monthly".

**2026-09-30 — The website can deploy on its own, from GitHub Actions.** Until
now rhinovoice.app only deployed inside an app release (Scripts/release.sh on
Noah's Mac, or release.yml, whose publish job skips without signing secrets),
so site-only work like the /best guides sat merged but unpublished and could not
be shipped from a phone session. `.github/workflows/deploy-website.yml` deploys
on pushes to master that touch website/**, or by hand from the Actions tab. It
reuses the CLOUDFLARE_API_TOKEN secret name release.yml already expects, fails
loudly if it is missing, and refuses to deploy while the pinned DMG is not yet
published (the window between a "Stage X.Y.Z" commit and its release), so it
cannot hand buyers a 404 download.


**2026-09-30 — One site playbook shared with MeetMouse.** `SITE-PLAYBOOK.md`
(identical copy in the meetmouse repo) now holds the rules both sites' marketing
pages follow: one page per search intent, "us vs X" before "X vs Y", Noah's voice
with no invented anecdotes, verified-or-unnumbered prices with a checked-on month,
one page list driving every cross-link, and at most one sister-app pointer per page.
meetmouse.com moved its pages onto a port of this site's doc-page template. Two
changes here came out of that: `.answer-box h2` lost to the later `.doc h2` at
equal specificity (the TL;DR label rendered as a full-size heading), now
`.doc .answer-box h2`; and guides gained an optional `sister` link, used on the
lawyers guide to point client-call readers at MeetMouse's lawyers guide, with the
/best hub linking MeetMouse's guide hub.

**2026-09-30 — MacWhisper "free" and "discount code" searches: one new page, one
upgraded page, not three.** Search results show a crowd of competitor pages on
"free MacWhisper alternative", "is MacWhisper free" and "MacWhisper discount
code" (VoiceInk, Voibe, LumeVoice, Spokenly, OpenWhispr and others), which is the
demand signal we had; no keyword-volume tool is connected, so there are no exact
numbers. Per SITE-PLAYBOOK §1 (one page per intent), "free MacWhisper
alternative" was folded into `/alternatives/macwhisper` (Buzz added, a
free-tier section, "free" in the title) instead of a near-duplicate page.
Pricing, free tier and discount codes are a distinct intent, so
`/macwhisper-pricing` is new. It doesn't pretend to have a coupon: it says no
public code exists, cites the 25% student/journalist/nonprofit discount from
MacWhisper's own docs, warns about coupon farms and copycat download sites, and
only sells Rhino to readers who really wanted dictation.

**2026-09-30 — The homepage overflowed on iPhones; both page shells now clamp
their grid column.** Noah's iPhone screenshots showed rhinovoice.app laid out
~600px wide on a 390px screen (hero cut off, Buy button off-screen). Every iOS
browser is WebKit, which sizes `.home-page`'s implicit auto grid column to its
widest descendant, the 560px compare table; headless Chromium does not, so it
never showed up in local checks. `.home-page` now gets the same
`grid-template-columns: minmax(0, 1fr)` `.doc-page` got earlier, the mobile hero
uses `minmax(0, 1fr)`, the eyebrow wraps, and small phones (≤380px) get a tighter
header. The phone table-cards change (6eff204) also removes the 560px minimum
under 640px. A test asserts both shells keep the clamp. meetmouse.com shows the
same symptom and shares the design, so it likely needs the same fix in its repo.

## 2026-10-01 — Spoken punctuation joins smart formatting (reverses 2026-08-20)
Customer (Troy Cole, v0.1.30, coming from phone dictation) says "period",
"comma", "new paragraph" out loud; with LLM cleanup on they still landed as
words — the cleanup contract's "keep every word" wins, and his speech model
output ("rad. Period. I will") isn't the unpunctuated form the 08-20 layout
rule was tuned on. Reversed the 08-20 "no spoken punctuation" call, but
deterministically (`Utils/SpokenPunctuation.swift`), not as a prompt rule,
and with no new toggle (Noah: fewer toggles) — it runs whenever smart
formatting is on, at the top of `LLMPostProcessor.process`, so model
fallbacks and verbatim targets still get it. The collision worry from 08-20
is handled by the pause, not the word: Parakeet brackets a paused command with
punctuation ("Sam comma. New paragraph. The site…") and leaves run-on speech
bare ("rad period I will" vs "the trial period ended" — indistinguishable, so
bare commands are left alone). period/colon/new line/new paragraph collide
with sentence-final prose ("a grace period.") and need punctuation on both
sides; comma/question mark/etc. need one side; with no pause before it, a
determiner in the two words before ("a period", "the word comma", "the Oxford
comma.", "a big question mark.") is always a mention — one word wasn't enough,
since one-sided commands converted "the Oxford comma." to "the Oxford,". The
cost: an unpaused "the deck comma." stays as words; dropping a word the speaker
meant is worse than leaving one. Troy's own email is the
test fixture: every command converts, his mentions of "period" don't.

## 2026-10-01 — Number formatting is a local default, independent of Smart formatting

Deepak's v0.1.30 screenshots show LLM cleanup already enabled, yet "zero point
seven two five" and "point six seven four" remain words. Smart formatting is
for lists/email layout and must not be required for numeric entry. The cleanup length guard also rejects the valid shortening
from "zero point seven two five" to "0.725" (5/25 < 0.3); formatting before
cleanup fixes that without weakening the guard. Extend the
existing deterministic pass to decimals (fractional digits kept as strings to
preserve zeros and precision), standalone numbers and a conservative English
quantity vocabulary. This revises the 2026-08-11 choice to leave all small
quantities as prose; known idioms and ambiguous digit runs remain unchanged.

Expose Smart (default), Prefer digits, and Keep as spoken under Output → Numbers.
The last means keep ASR output, which may already contain digits; it cannot
recover the user's literal spoken words. No other preferences are changed or
reset. An absent new key selects Smart; explicit choices persist. Cleanup's
old blanket digits instruction becomes a preservation instruction, and the
formatter runs on accepted cleanup output too. Keep as spoken rejects cleanup
when its number-token representation changes, falling back to the pre-cleanup
text (after any explicitly enabled spoken edits). This may decline a cleanup
that adds/removes numbered list markers; honoring the explicit preservation
choice takes priority. English rules only; no remote calls or new model.

Parser changes also preserve conjunctions outside numeric phrases and reject
repeated/ascending magnitudes and malformed runs rather than adding unrelated
numbers or overflowing. Other proposed default changes (fillers, onboarding,
smart layout) remain outside this numbers-focused change.

**2026-10-01 — Alternatives pages use the ranked format, Rhino first.**
`/alternatives/wispr-flow` and `/alternatives/dragon` now follow the format
Noah approved on sendfox.com/compare/mailchimp-alternatives: founder byline
with a "Prices checked" date, a Quick answer that names a pick, a buy button
above the ranked table, one identical card per app (Best for, price, review,
Good / Not so good), a 1- and 3-year cost table, "When X is enough",
"Checked, but not ranked" and "How we checked". Competitor facts live once in
`app/_components/competitors.ts`; the layout is `ranked-page.tsx`. Rhino's
price is `rhinoPrice` in site-chrome.tsx, which the PayPal form also reads, so
the pages cannot disagree with checkout. The /vs pages keep the 2026-09-17
two-column component. The honesty rule stands: our own card lists real
limits, and "How we checked" reports the August 2026 voice test where
Typeless beat Rhino (10/10 vs 8/10).

## 2026-10-04 — Free tier: 2,000 words/week after an unlimited first week

Noah: make Rhino free on the site and charge at a usage threshold, to grow
usage; keep v1 simple and grandfather existing users. Site traffic was ~1,400
human visits/month with ~20 PayPal buyers, so the paid-only download was the
bottleneck. Weekly reset (not a lifetime cap) so free users keep the habit and
keep sharing; 2,000/week matches Wispr Flow's free plan for the comparison
pages; first 7 days unlimited so the paywall lands after the habit forms.

Enforcement is local and honor-based, consistent with the 2026-08-12 hashed
AppSumo gate: counts live in preferences (`usage.*`), the DMG is public at
/download, and unlock codes are checked against SHA-256 hashes in the app (one
shared purchase code shown on /thanks, plus the bundled AppSumo hash list).
No license server, account, or network call: the paywall's buy button only
opens rhinovoice.app in the browser. Grandfathering: the first launch of 0.1.32
records an install date; if onboarding was already complete, the install
predates the free tier and is unlocked for good. Word count is whitespace-split,
so CJK dictations under-count (generous, acceptable for v1). Anyone can bypass
by resetting preferences; people who would do that were never going to pay.

## 2026-10-04 — Reject blanket relaxation of spoken "period" guard (investigation)

Matt's `period .` report reproduces on installed 0.1.31 with Smart formatting
on. Local Parakeet v2 synthetic speech emits `See you there period.` without
a pause; the strict formatter skips it and cleanup produces `.\n.`. Paused
versions convert correctly. A context-only prototype allowing either pause
boundary fixes that case but deletes literal `period` from `the next billing
period` and other noun phrases; it also duplicates marks for spaced punctuation.
Do not apply that simple relaxation. No production changes chosen yet; a fix
must handle noun phrases and the `this` mention-guard false negative as well
as existing punctuation. Evidence: `.context/punctuation-investigation/`.

## 2026-10-04 — Recognize clear unpaused period endings; consume pause marks once

User requested the fix after the investigation. Keep the general pause rule,
adding positive English sentence-ending evidence for `period`: common terminal
pronouns/adverbs, a small set of complete verb phrases, and action + this/that
(e.g. `reporting this`, but not `during this` or `extend this`). Require a mark
after the command or end of text. This fixes the captured no-pause ASR and email
cases without a denylist of period modifiers: unseen noun phrases remain
unchanged. Arbitrary unpaused commands and ambiguous literal language cannot
all be resolved from ASR text; do not claim this recognizes every command.
The existing cleanup/Smart formatting gates and LLM prompt are unchanged.

The matcher consumes horizontal whitespace and repeated punctuation together
on both sides of a matched command. The replacement emits the requested mark
once; line boundaries are not swallowed and unmatched prose is unchanged.
This avoids both `Thanks . period .` being missed and the naive fix producing
`Thanks ..`. Tests cover failure shapes, noun phrases, existing layout commands,
and idempotence. No new model, dependencies, preference, or network access.

Review follow-up (same day): action + this/that converted literal time phrases
("did we fix this period?", "we are reporting this period."), and a `?`/`!`
after `period` was accepted as a boundary ("Is it period?" → "Is it."). Narrowed
this/that to thanks/requests (`for reporting|fixing|sending|sharing this`,
`please fix|send|share that`), and a `?`/`!` after `period` now keeps the word:
the speech model heard a question, not a dictated full stop.


## 2026-10-05 — Imported audio cannot auto-retry after a process interruption

Customer report (0.1.30/build 79): an M4A raised an Objective-C exception in
FluidAudio's AVAudioFile.framePosition getter; the persisted transcribing row
replayed the crash on every launch, even after reinstalling. Swift do/catch
already handled ordinary errors but cannot catch this exception. Replace
Parakeet's file reader with ExtAudioFile's OSStatus-based local decoder,
reading chunks to EOF into 16 kHz mono Float32 without querying framePosition
or allocating from untrusted container lengths. No network or new dependency.

On each database open, converting/transcribing rows become failed, with a
retry explanation; their transcript and source path remain intact. Pending
jobs that never started still run. This deliberately gives up automatic
resumption after a normal quit during transcription: an interrupted job must
be retried explicitly, because a normal quit and a decoder crash are not
reliably distinguishable. Commit the converting marker before calling the
engine and stop processing if that write fails. A queue pass selects only
pending rows so an incomplete or cancelled active row cannot loop within the
same session. The original failing M4A was not provided; regression coverage
uses generated valid audio, malformed containers and persisted interrupted rows.

## 2026-10-05 — Interrupted-row recovery is read-first and non-fatal

The startup UPDATE took SQLite's write lock even when it matched no rows, so it
failed with "database is locked" whenever another process held the lock
(parallel XCTest hosts, a second Rhino instance) and `RecordingStore.init`
crashed through its `fatalError`. Recovery now counts interrupted rows with a
read, writes only if there are any, and only logs a failure. That's safe
because the queue selects only pending rows: a row the recovery leaves
unlabelled still can't auto-retry.

## 2026-10-05 — MP4 imports normalize to local audio before transcription

Accept MP4 alongside audio drops (detected by MPEG-4 movie type, so .m4v
too, not by extension). AVAssetReader extracts the first audio track
in bounded chunks into a temporary 16 kHz mono WAV, shared by Whisper and
Parakeet. This avoids depending on each engine's container support and avoids
retaining large videos in history. The queue saves that WAV and points reruns
at it; temporary output is removed on success, error, or cancellation. Multiple
tracks use the first track for this initial version. Imported recording names
use UUIDs so a multi-file drop cannot overwrite another recording in the same
second. No additional dependency, model, or network access.

## 2026-10-05 — Test hosts get a private recordings database

Crash reports kept arriving from `xcodebuild test`: parallel test workers (and
other Conductor workspaces running the gate) each launch Rhino.app with the
same bundle id, so they all opened and migrated the one real
`recordings.sqlite` at launch. The loser of the lock race hit
`RecordingStore.init`'s `fatalError`. Under XCTest the database and audio
folder now live in a per-process temp directory (`Recording.storageDirectory`,
same reasoning as DefaultsStore #59), so tests also stop touching the real
history. The queue also has a 5 s busy timeout so the installed app and a dev
build briefly contending for the lock wait instead of crashing.

## 2026-10-05 — Cleanup output must keep the spoken words (word-retention guard)

Audit 3 (`docs/performance-audit-2026-10-05.md`) replayed 84 of Noah's real
dictations through cleanup. Three outputs passed every guard while being wrong:
a 24-word sentence deleted from a 71-word dictation, a dictated request answered
with the drafted message, and a dropped lead-in. `CleanupFidelityGuard` now
compares input and output word by word after the length guard and keeps the
transcript when the output drops a run of 8+ words, drops 4+ content words
amounting to over 8% of the text, or adds 3+ content words (2% on long texts).
Function words, list/layout cues and numbers are ignored, list output gets a
looser 40% bound, texts under 12 words are left to the length guard. On the 84
real results it rejects exactly those three and none of the other 32 changed
outputs. Chosen over a cue gate (only run cleanup when there is a greeting, list
or layout cue), which would also cut 71% of cleanup time but changes behavior for
every dictation; that stays Noah's open call. Thresholds come from one speaker's
data and should be revisited if customers report cleanup "not applying".

## 2026-10-05 — Parakeet no longer boosts the dictionary in the decoder

"Boost recognition" routed Parakeet through `SlidingWindowAsrManager`. On 85 real
clips with a five-term dictionary it lost 5.4% of all words (one 33-word dictation
came back as 6), inserted dictionary terms that were not said, differed from the
offline path on 13.8% of words and ran 6–7× slower. This is the nondeterminism
noted on 2026-08-31, now measured as text loss. The offline path is always used;
the live preview no longer boosts either; the toggle shows only for Whisper, where
it is a prompt hint. Replacement + sound-alikes fixed 11 of Noah's misheard brand
names in the same test with no false changes. The stored pref is left alone.

## 2026-10-05 — A bare "million/thousand/hundred" stays a word

"Million Dollar Weekend" (in Noah's history) became "1,000,000 Dollar Weekend";
"thanks a million" became "Thanks a 1,000,000." A magnitude word with no count
before it is prose or a title, in Smart and Prefer digits alike. "two million"
and "a twenty five million dollar house" still convert.

## 2026-10-05 — Conductor is a verbatim target

Every dictation into Conductor is an agent prompt (10 of Noah's 85), the same
reason Claude and ChatGPT skip cleanup. IDEs stay off the list as before.

## 2026-10-05 — Cleanup runs only when there is layout to produce (cue gate)

Noah approved after the audit. With smart formatting on and English resolved, the
cleanup pass is skipped unless the dictation carries a layout cue: opening
greeting, closing sign-off, list cues, or "new line / new paragraph"
(`containsLayoutCue`). Pref `cleanupOnlyWhenNeeded`, default on, toggle under
Smart formatting. On 84 real dictations 64 skip the model and cleanup time drops
40.1 s → 11.9 s; every list and message layout the model produced before is still
cued. The cue list is generous because a false hit only restores old behavior.
An applied spoken edit always continues to cleanup (its output is unpolished).

Not gated: non-English (cues are English words) and smart formatting off (the
model cannot add layout there, so a cue gate would amount to disabling cleanup
for people who chose prose-only cleanup). No length exception: I had proposed
keeping cleanup for long dictations so rambles get paragraphs, but the replay
showed the model does not paragraph them (over 100 words: unchanged or a single
word changed), so the exception would only add back the slowest calls.
Accepted cost: uncued dictations lose occasional comma tweaks and the rare
garble fix. `bench/parity/parity.sh` pins the pref off so parity still runs the
model on every line.

## 2026-10-06 — Staged changelog push to master is the release

v0.1.34 needed four Terminal hand-offs: auto mode blocks Claude from the
release commands, a silent `hdiutil` "Operation not permitted" (App Management
protection, hidden by `-quiet`) killed the local DMG step twice, and each
failure left a bench commit + version bump that blocked the rerun. Now: all
eight signing secrets are on the repo, `auto-release.yml` releases when a
staged version lands on master (MeetMouse's pattern), `cut-release.sh` rolls
its own leftovers back on failure, `make-test-dmg.sh` shows hdiutil errors and
retries, and Deploy website skips instead of failing before the DMG exists.

## 2026-10-06 — Referral loop: 2 friends unlock Unlimited

Noah: "get it free with 3 referrals" yes; keep the AppSumo `rhinofree` coupon
(he wants AppSumo sales); no auto-popup after 5 dictations. Each install makes
a random 8-char base32 code; the share panel and the paywall send friends to
rhinovoice.app/r/<code>, which offers AppSumo (coupon) or the free DMG. A
friend counts when they click either (hash of code+IP+UA, D1 `rhino-referrals`,
one row per friend), Noah's choice over "download only" or "actually uses it"
(the latter needs the app online, which breaks zero-cloud). At 2, the status
page shows the same public unlock link as /thanks. Noah then lowered 3 → 2
("easy / reasonable") and asked for a standing sidebar card for free users. The app never contacts the
site; users open the URLs in their browser. Gameable by design: it's a $20
unlock and the honor-system code is already public.

## 2026-10-06 — Prepare the dictation bubble before revealing it

Noah's recording shows the hotkey bubble opening as a wide grey bar, then
shrinking into the compact pill. `show()` hosted the `.idle` view (200pt wide)
and ordered a seeded 380×120 panel onscreen before `startRecording()` changed
its contents. Start with the intended state and current app icon, explicitly
measure the hidden host with `sizeThatFits`, then reveal it. Geometry preferences
alone do not fire for an ordered-out host on macOS 15. Manual, non-animated
window sizing and empty hosting sizing options remain the crash guard.

Revises the 2026-09-17 placement choice: cursor mode gives the background caret
lookup up to 100 ms before revealing the bubble at the caret or mouse fallback.
The microphone starts without waiting. After reveal the anchor stays put; slow
AX replies are ignored rather than moving an already-visible bubble. Non-cursor
modes, previews and status flashes have no caret delay. Replacement/cancel
invalidates pending presentation, stale resize callbacks and old hide work.

Follow-up: Noah saw the dev overlay only over Rhino after granting Accessibility.
Use `orderFrontRegardless()` for the deferred reveal: AppKit explicitly supports
showing a helper window over another active app without changing its key/main
window, whereas `orderFront` is conditional on activation. Keep the nonactivating
panel and its screen-saver level/space behavior. Add an inactive-app presentation
test and a diagnostic marker for actual reveal state/geometry. Relaunch the dev
app after the permission grant too; a live Slack hotkey check remains necessary
to distinguish the old listener's permission state from window ordering.

## 2026-10-07 — Sentence-final "period" is the mark unless it reads as a noun (revises #74)
Matt (repeat reporter) dictates "I had salmon for dinner period" with no pause;
the ASR leaves "dinner period", #74's positive-ending list ("there",
"tomorrow"...) doesn't cover "dinner", the word survives, and cleanup renders it
as the emphatic "dinner, period." For someone who says punctuation, that misses
on nearly every sentence. Flipped the default for the unpaused period only when
it closes a sentence or the dictation: convert unless a modifier list ("billing",
"third", "Jurassic", "summer"...) sits right before it or a determiner/possessive
("the", "this", "my", "our"...) is in the three words before. #74 rejected a
modifier list mid-text because unfamiliar phrases would lose a word; at a
sentence end that risk is limited to article-less noun uses ("We studied
Paleozoic period."), which are rare, while the missed command was constant.
Mid-sentence bare "period" ("rad period I will") still stays a word.

## 2026-10-07 — Separate development TCC identity

Debug uses com.noahkagan.rhino.dev and displays Rhino Dev; Release remains Rhino.
Both previously used one bundle ID with incompatible signing requirements, so
switching builds left Input Monitoring trusting the wrong signature. Keep the
Rhino.app/executable paths to avoid changing every build/test runner. Existing
stable dev signing stays in place. Settings and history naturally separate by
bundle ID; no automatic migration. Disable Sparkle in Debug to prevent replacing
it with a release. The single-instance guard recognizes both IDs to prevent two
Fn listeners. An already-installed old release lacks this guard change: quit Dev
before opening that old release. First dev launch needs its own permissions.

## 2026-10-07 — Validate caret bounds before replacing the mouse anchor

Rhino 0.1.36 logged repeated bubble frames at (0,20) with cursor placement;
Noah reports triggering on screens without a clear input box. AX success alone
is not proof of usable caret geometry. Reject nonfinite/negative-size bounds,
zero-height rectangles and origins outside all displays, keeping the captured
mouse anchor. Allow zero width because real insertion carets have it; allow
negative screen coordinates for secondary monitors. Do not use screenContaining's
main-screen fallback for validation: it accepts offscreen points and clamps them
to a screen corner. Keep the existing 100 ms reveal deadline and no-late-move
behavior. No broad editable-role filter, since custom editors may expose useful
caret bounds under other accessibility roles.

## 2026-10-08 — Bigger hero button; non-Mac desktops get a Windows waitlist

Since Oct 5 about half of real site visits were not on a Mac (iOS 16%,
Windows 13%, Android 7%, Linux 2%, unknown 13%). Only about 4–5% of homepage
hits clicked download. Noah chose: a bigger hero download button (64px tall,
was 52px) for everyone, plus a waitlist for Windows/Linux/ChromeOS desktops
("Rhino is Mac-only for now" + email → SendFox form 296020, list 678242
"Rhino Windows waitlist" on Noah's account). Phones keep the download button
(Noah declined an email-me-the-link flow for now). The page detects the OS
after it loads and assumes a Mac until then, so Mac visitors never see the
form flash. The form redirects back to /?waitlist=windows, which shows a
"you're on the list" message.

Update the same day: Noah asked for the email flow on phones after all. Phones
(iPhone, Android, and iPads, which report themselves as Macs but have a touch
screen) now see "Email me the link" → SendFox form 296025 → list 678250. The
active automation 122583 emails the /get?src=send-to-mac download link at
once. The form redirects back to /?sent=mac, which shows "Check your email".

## 2026-10-12 — Phone "Email me the link" sends via SendFox transactional

Noah: "move the email signup to transactional so we can just capture those emails." In 4 days the
form → list 678250 → automation 122583 path gave 2 confirmed contacts and 1 sent link email
(list opt-in held the rest). Now the hero POSTs /send-to-mac, which sends the /get link at once
from noah@okdork.com (one per address per day via Idempotency-Key, honeypot respected). The form
post to list 678250 stays so the contact is still captured; automation 122583 is turned off so
nobody gets two link emails.

## 2026-10-12 — Bulk dictionary: review the paste flow before implementation

Customer feedback requested CSV import or at least bulk paste. The proposed
first version accepts one word per line and an optional second spreadsheet
column for the current mishearing. Correct spelling alone can use the existing
conservative sound-alike matcher; short words and phrases need an explicit
replacement. The review screen makes that distinction visible rather than
promising every pasted term will be corrected automatically. CSV parsing and
file selection are deferred. Noah requested a PR to review on another computer;
this commit preserves the latest interactive mockup and screenshot only, not
a native feature implementation. See docs/mockups/bulk-dictionary/README.md.

## 2026-10-12 — Native bulk dictionary import for the Dev walkthrough

Noah asked to try the actual paste UX in Rhino Dev. Use a sheet on the shared
badge editor so both Dictionary and Settings get the same paste/review flow.
Keep imported rows as drafts until the final save; Cancel never writes them.
Accept newline-separated words and optional tab-separated exact mishearings;
reject extra columns or a missing correct spelling instead of discarding data.
Require explicit mishearings for ineligible sound-alike terms and when automatic
matching is off. A word already saved — or carried by another line of the same paste —
may be re-pasted without re-entering its correction.
Reuse existing merge semantics: result capitalization is meaningful, existing
IDs/spacing/alternates survive, and repeated triggers are case-insensitive.
Reject a mishearing that points to different spellings rather than silently
creating order-dependent replacements. CSV files and transcription changes are
outside this feature.

## 2026-10-12 — Conservative split sound-alikes and taught alias spacing

Customer screenshot: Adzviser needs seven different heard-as spellings with
both Parakeet and Whisper. The shared matcher required split names to join to
exactly the target spelling. Permit fuzzy pairs only when at least one component
is absent from the system word list, keeping the existing consonant skeleton,
distance, joined-real-word, ambiguity and dictionary-word guards. This catches
"ads viser" without relaxing "as an" / "you type". Spaces and tabs may vary;
punctuation, newlines, links and paths stay boundaries.

Explicit aliases for eligible single-word names also match after joining or
splitting into two tokens, including real words the user explicitly taught.
Conflicting alias targets and other canonical names are protected. This remains
under Fix sound-alikes; exact replacements keep their existing behavior.
No phonetic relaxation for missing consonants ("ad viser"), ordinary-word pairs
("ad visor") or distant errors ("Add sufficer"): these still require teaching.
This is a bounded improvement, not a promise that adding a brand once resolves
all acoustic variants. No models, network calls or saved dictionary changes.

Validation: 42 isolated XCTest cases against the production dictionary sources
pass; original source fails eight new assertions. Static privacy hygiene passes.
PR follow-up: initialized the pinned submodules and resolved packages; the full
push gate passes, including app build, unit tests, ASR, latency, static/dynamic
privacy, release and smoke. No customer audio or dictionary export supplied.

Review follow-up: two guards. A fuzzy pair is skipped when either half already
matches alone, since the pair otherwise swallowed a following "a"/"I" ("Clavio
a lot" → "Klaviyo lot"). A lone word whose fold is a real word never takes a
joined alias: teaching "ad visor" must not rewrite every "advisor". An alias
that is itself a single real word still works through the exact rule.

## 2026-10-12 — Observe live bubble geometry directly and measure its full height

The customer screenshot was reproduced on macOS 15.7.9 with the real panel:
new live captions rendered through the old 87×34pt compact window. The background
GeometryReader/PreferenceKey path did not deliver the resize. Replace it with
onGeometryChange (the single-value overload supports our macOS 14 minimum),
keeping the existing manual, non-animated AppKit resize and empty hosting sizing
options. Automatic hosting sizing remains forbidden by the macOS 26 crash guard.

Width observation alone left multiline captions clipped vertically: the flexible
minHeight frame accepted the panel's old height. Apply vertical fixedSize outside
that frame, before background and measurement, so the panel gets the complete
caption height. Give the caption the remaining horizontal space instead of a
fixed 300pt, which clipped Cancel with scaled controls. Keep the existing caption
width, entrance animation and anchors. Tests inject preview updates through the
same method as the streaming loop, without opening a microphone or loading ASR.

## 2026-10-13 — Prefer digits is an explicit opt-in, so it converts what Smart will not

Customer email (Steve Swindon): "despite me setting it to prefer digits, it still
types out numbers as words." The #67 formatter ships since 0.1.31 and handles plain
counts; what it still left as words were the shapes the parser rejects because they
are not one well-formed number — years ("twenty twenty five"), clock times ("ten
thirty"), digit runs (phone numbers) — plus "a hundred people", "fifteen hundred"
and ordinals. Those rejections protect Smart, where a wrong conversion types itself
into the document unasked. Prefer digits is the user saying they want digits, so
only that mode widens; Smart's behavior and tests are unchanged.

Rules, digits only: a phrase that fails the parser becomes a time when the first
word is 1–12 and the rest 10–59 (not when a count noun follows), a year when the
first word is 10–29 and the rest 10–99, a digit run when three or more single
digits are spoken (two stay: "four five minutes" is "four, five"). The parser
accepts 10–99 before "hundred". "a/an + magnitude" converts when a plural noun,
"of" or "percent" follows; "thanks a million", "a million dollar idea" and "a
hundred times better" stay. Compound ordinals always convert; a lone ordinal only
beside a month name, because "first of all" and "my second job" are prose. "twenty
second" followed by a duration noun stays a count. A number word followed by a
decade or plural magnitude ("the nineteen nineties") is protected in every mode.


## 2026-10-14 — Optional original-media timestamps for imported files

Luke's MP3/MP4 feedback asks for timestamps for editing. Expose the existing
hidden showTimestamps preference under Output → Imported files, default off,
and only pass it to engines for imported history rows. Dictation (including
reruns) stays plain. Original source paths distinguish imports from retained
mic recordings; preserve that path when an import reruns from retained audio.
Whisper skips VAD trimming in timestamp mode so silence does not shift the
clock. Parakeet uses the offline decoder's absolute token times and joins
subword fragments into sentence/roughly ten-second lines. Render both as
[HH:MM:SS.mmm → HH:MM:SS.mmm] text, so copying a transcript includes the times.
Dictionary and number formatting touch text only. Missing Parakeet timings
produce an actionable error instead of invented times. No extra model/network
calls or LLM pass; changing the setting requires rerunning an existing import.


## 2026-10-18 — Homepage copy led by what AppSumo buyers say

Rewrote the hero/meta/download/llms.txt copy from the 34 AppSumo reviews (deal
259975). Buyers' strongest benefit is time saved by talking instead of typing
("saved me hours", "never typing again", "push one button"), then privacy
("nothing is sent off my computer") and dropping one subscription. So the H1 is
"Talk instead of typing." over the kept privacy line "Free, and nothing leaves
your Mac." (matching the MeetMouse hero pattern). Deliberately not claimed,
because reviews contradict it: filler words always removed (only with AI
cleanup on), perfect list/number formatting, flawless language auto-detect,
text streaming in as you speak, any Intel/phone/Windows support. Apple silicon
moved into the hero eyebrow after a buyer said it was only clear after
redemption. Added file transcription (audio + MP4) as a feature since several
buyers call it a highlight, and the invite-2-friends unlock everywhere the
free-tier terms appear. llms.txt's "no free tier" line was stale and removed.


## 2026-10-19 — Cleanup settings: three rows; Smart formatting folds into AI cleanup

Noah found Settings → Output → Cleanup "just a lot" (six controls at three
indent levels, a status pill, idle-memory fine print, three info popovers) and
chose "less is better". Now: Remove filler words; Clean up with AI ("Formats
lists and emails, privately on your Mac"); and, under it, Spoken edits. Hints
replace info buttons. "LLM" became "AI".

- Smart formatting has no toggle: AI cleanup includes it. `smartFormattingEnabled`
  defaults to true and a one-time reset (`smartFormattingFoldedIntoCleanup`)
  clears stored `false` values, so no one is left without layout and without a
  switch. Cost: people who wanted prose-only cleanup now get list/email layout
  and spoken punctuation. Side effect: the cue gate only applies with smart
  formatting on, so those users also stop paying for a model call on every
  sentence. The pref stays for bench/parity, which pins the reset flag.
- "Only when there's something to format" is gone from the UI: it is a speed
  optimization, not a choice. `cleanupOnlyWhenNeeded` stays (default on;
  parity pins it off); anyone who turned it off keeps that.
- The "Model ready" pill and "frees ~1 GB after 5 minutes idle" line are gone;
  the model row appears only while it needs downloading or failed.
- Spoken edits stays separate and off by default: it deletes words the speaker
  said, which is the one behavior worth an explicit opt-in.

## 2026-10-19 — AI cleanup on by default; the model is offered later, not in setup (reverses 2026-08-11)

Noah: turning cleanup on should be a no-brainer, but not "insanely heavy on first
usage". The privacy rule still holds: the ~1 GB model downloads only on a click.

- `aiPostProcessingEnabled` defaults to true. Without the model the pass is a
  no-op, so nothing gets slower or heavier until someone downloads it. Users who
  explicitly turned cleanup off keep it off; users who never touched it are now on.
- Onboarding drops the "Optional add-on" cleanup card: setup is only about the
  speech model and permissions.
- Home shows a one-click card ("Want lists and emails formatted for you?
  Download") once `CleanupOffer` says it's earned: after 5 dictations, or at the
  first dictation with a list/email cue (`containsLayoutCue`, the same cues that
  make cleanup run). "Not now" hides it for good; Settings keeps the download.
  Not shown to anyone who turned cleanup off.
- Side effect: Smart formatting's deterministic spoken punctuation ("period",
  "new line" with pauses) now applies by default even before the model is
  downloaded, since it runs ahead of the model check.
- Gate suites and verify-german pin `aiPostProcessingEnabled`, so they are
  unaffected.

## 2026-10-19 — Double-tap lock keys off "would this stop discard the take?"

Noah: double-tapping the trigger made the bubble pop up, vanish and pop back.
Two timing cliffs caused it: a first tap held past the 0.3s hold threshold
became push-to-talk, so its release stopped (and discarded) the take and the
second tap started a new one; and a second tap later than the fixed 0.35s
press-to-press window was treated as a stop. Replaced the fixed window with
the recorder's own keep threshold (`AudioRecorder.minimumKeptDuration`, 1s):
a press on a take younger than that locks it instead of stopping, and a
hold-release that young waits 0.35s for the second tap, then discards the take
(a plain stop after the wait could cross the 1s threshold and transcribe a
judged-too-short hold plus post-release audio). Both stops would have thrown
the take away, so nothing a user could want is lost.
Cost: a toggle-mode tap-tap within 1s now locks rather than stops (one more
tap, or Esc); hold-to-talk under 1s lingers 0.35s before closing. Hands-free
off keeps the old behaviour exactly. Rejected: just widening the window (still
a cliff, and does nothing for the slow-first-tap case).

## 2026-10-20: Pricing pages + third-party "X vs Y" pages from Search Console

Search Console (Jul 21 to Oct 19) showed rhinovoice.app's only non-brand
queries near page one were "macwhisper discount code" (pos 6-10, via
/macwhisper-pricing) and competitor-vs-competitor queries ("typeless vs wispr
flow" pos 6; aqua voice / monologue / voiceink vs wispr flow had impressions
at 60-76). Our own "X alternative" terms sit at 60-90. So we added
/superwhisper-pricing and /wispr-flow-pricing (the macwhisper-pricing format)
and four /compare/wispr-flow-vs-* pages on a new HeadToHeadPage template.
SITE-PLAYBOOK allows "X vs Y" as traffic plays if they end with "The part
neither fixes"; the template enforces that heading. These pages carry a
download button right under the short answer (Noah's top-third CTA rule);
BestForContent gained an optional `topCta` for the same reason. Prices were
re-read from each vendor's own pricing page on 2026-10-20; VoiceInk's official
price is $25 once (third-party pages claiming $29 were wrong), fixed in
competitors.ts and two alternatives pages. Sources are listed as plain text,
not deep links (playbook §5: competitor links go to homepages only).

## 2026-10-20 — One cleanup-model download, owned by LLMModelManager

Review of #98: Home's offer card kept download progress in its own view state,
and Home is rebuilt on every tab switch. Leave Home mid-download and the card
offered "Download" again; Settings never knew either. A second click started a
second 1 GB transfer, and the later one failed to move its file into place, so
the user saw an error after a successful install. Now `LLMModelManager` owns
the one in-flight default-model download and publishes its progress; a second
`downloadDefaultModel()` awaits the running one. Both views read that progress.
A Home card already on screen also stays up once the model lands, so its
"AI cleanup is on" confirmation isn't pulled when the window regains focus.

## 2026-10-27: Keep the clipboard by default: "Copy to clipboard" defaults off

Three users (Oct 19-22, v0.1.38 to 0.1.40) reported that dictation overwrote
what they had copied and filled their clipboard history; Willow, Wispr Flow and
Typedesk restore the previous clipboard. Rhino already had that path
(`ClipboardUtil.borrowForPaste`, #44): it ran only with "Copy to clipboard" off,
and that setting defaulted on. Now `autoCopyToClipboard` defaults to false.
Settings are `@UserDefault`, which store a value only when the Settings toggle
writes one, so changing the default is the migration: installs that never
touched it move to off, a stored true or false is an explicit choice and is
kept (same pattern as `aiPostProcessingEnabled`, 2026-10-19). Borrowed writes
now carry `org.nspasteboard.ConcealedType` and `AutoGeneratedType` alongside
`TransientType` (2026-09-22), since clipboard managers differ in which marker
they honor. Unchanged: typing mode never touches the clipboard, and the
recovery paths (no Accessibility permission, no text field, long-clip hold)
still put the text on the clipboard as a normal entry, because there the
clipboard is how the user gets the text. Rejected: a one-time migration that
also flips stored true values off (would override people who chose it).

Review follow-up (same PR): with "Auto-paste transcription" off, the old ON
default of "Copy to clipboard" was how those users received their text, so the
auto-paste-off branch now always puts the text on the clipboard as a normal
copy, like the other fallbacks. The restore after a borrow is also marked
`TransientType`, so clipboard managers don't log the user's own earlier copy a
second time after every dictation; it can't hide a new copy, because any write
during the borrow skips the restore.

## 2026-10-27: Catch Intel and old-macOS Macs on the website, before the download

7+ buyers in two weeks (Mark, Alina, Liz, Laura, Jeff, Nathan, Tyler) got Rhino
on an Intel Mac or macOS 12/13. Intel users only see macOS's generic "not
supported on this Mac" and email support or ask for refunds. The arm64-only app
can't show its own message on Intel, so the fix lives on the site.

- One pure helper, `website/app/_lib/mac-support.ts` (`classifyMac`), tested in
  `tests/mac-support.test.mjs` with sample userAgentData/WebGL inputs. The
  browser half is `app/_components/mac-check.tsx`: one check per page load,
  no network, no storage, no analytics.
- Signals: Chromium's `userAgentData.getHighEntropyValues(['architecture',
  'platformVersion'])` ("x86" = Intel; platformVersion is the real macOS
  version), plus the WebGL renderer ("Apple M…" = Apple Silicon; Intel, AMD,
  ATI, Radeon, NVIDIA = Intel-era Mac). Architecture comes first: Chromium
  reports the hardware ("arm" even under Rosetta). The renderer is read only
  when there is no architecture hint (so no WebGL context is created otherwise);
  if both exist and disagree (e.g. "arm" plus a spoofed "Intel" renderer) the
  verdict is "unknown", which never blocks. A UA older than 10.15 is trusted as
  "too old"; the frozen 10_15_7 says nothing. platformVersion "10.16" (the
  compatibility version old-SDK builds see) and any 10.x on arm are treated as
  an unknown version.
- Intel always beats old macOS (updating won't help). Old macOS on a confirmed
  Apple Silicon Mac says "update macOS", since every M1 runs macOS 14.
- Server render is "unknown", so the requirement line ("Needs a Mac with Apple
  Silicon (M1 or newer) and macOS 14+. Check: Apple menu > About This Mac >
  Chip.") is in the HTML for Safari, Firefox and no-JS visitors, and only
  disappears once Apple Silicon and macOS 14+ are both confirmed (Chromium).
- Where it applies: the homepage hero (non-Mac flows unchanged), /download,
  and /appsumo (a notice with the AppSumo refund path above the code form, and
  the gate on the post-redeem download). Intel/old Macs get the message plus a
  small "Download anyway" link, because detection can be wrong. Only the
  AppSumo message carries a refund line (AppSumo refund path, or email Noah);
  Noah asked for no refund line on the homepage and /download.
- The small "Download free" buttons (header, guides, comparisons) keep their
  look and position; on an Intel/old Mac they point to /download, which
  explains, instead of /get. Swapping them for a message box inside flex rows
  and tool cards would have broken those layouts on every content page.
- App side unchanged: `LSMinimumSystemVersion` is already 14.0 in
  OpenSuperWhisper-Info.plist (target MACOSX_DEPLOYMENT_TARGET 14.0), so macOS
  12/13 already get the system "requires a newer version of macOS" message. No
  universal binary. Site-only change, so no CHANGELOG.md entry.
- `npm test` now runs node with `--experimental-strip-types` so the test can
  import the .ts helper directly on Node 22.13+ (default-on from 22.18).

**2026-10-27: Casing and the closing period follow the text around the caret, with no
setting.** Parakeet and Whisper format every clip as a sentence (capital first letter,
closing period), so a phrase dictated into the middle of a sentence came out as
"the Quick brown fox. jumps", and single values typed into spreadsheet cells each got a
period (Steve, Kray; 2026-10-21 to 10-27). For a fresh dictation (not a re-insert from
history, where the user picked exact text), `TranscriptInserter` reads up to 32 characters
before the caret (or selection) and 2 after it via Accessibility (`FocusUtils.caretContext`:
`kAXStringForRangeParameterizedAttribute`, falling back to a local slice of
`kAXValueAttribute` only for texts under 20k characters). All AX calls share one 0.15 s
budget on the main thread. A caret at 0 only counts as "start of field" when the app also
reports a length, since some web fields answer {0, 0} for text they hide.
`ContextCasing.apply` then:
- Mid-sentence (last real character before the caret is not `.` `!` `?` `…`, ignoring
  closing quotes/brackets; not a new line, empty field, list marker or symbol-only prompt
  like "$ "): lowercase the first letter only for an ordinary capitalized word. "I"/"I'm",
  acronyms, mixed case ("iPhone", "McDonald"), titles ("Dr."), weekdays and months,
  custom-dictionary words, names the on-device NLTagger finds in context ("and Mark said"),
  and words whose lowercase form the spell checker rejects in the dictation language
  ("steve") keep their capital. Some names that are also words will still be lowercased
  when the tagger misses them; that is the accepted cost of fixing the common case.
- Drop a single trailing `.` (or a stray `,`) when the sentence continues right after the
  caret or the existing text already has punctuation there, and a `.` on a 1 to 3 word
  dictation at the start of a field or line (not mid-sentence, where it may finish the
  sentence, and not between two sentences). `?`, `!`, `...`, abbreviations ("U.S.", "Dr.",
  initials) and a spoken "period"/"comma" (detected on the pre-cleanup text, only when
  spoken punctuation actually runs) stay.
- One space at each seam, never two; none next to brackets/quotes or in scripts written
  without spaces (CJK, Thai).
Why no setting: the fix is what users expect by default, and a toggle would be one more
row for a behavior nobody wants the other way. Why AX and not a heuristic on the text
alone: only the surrounding text says whether this is a sentence start. If the app doesn't
expose its text (many web/Electron fields), nothing changes, including the short-dictation
rule, so a failed read can never make output worse than before.

## 2026-10-28 — A Sentence case switch after all; no greeting comma by default

Reverses half of the 2026-10-27 "with no setting" call. Steve installed 0.1.41 and saw no
change: he writes in Gmail in a browser, which (like most web and Electron fields) doesn't
expose its text over Accessibility, so `caretContext` returns nil and nothing is fitted. He
asked for an off switch twice. Settings → Output → Capitals & commas → Sentence case
(`sentenceCaseEnabled`, default on). Off: unreadable context counts as mid-sentence
(lowercase the first word with the usual name/"I"/acronym protection, drop a lone closing
period or stray comma, keep "?", "!" and a spoken "period"), and a readable mid-sentence
caret drops the period even at the end of the text. A readable sentence start still gets its
capital: the context is better evidence than the switch. Default stays on so nobody else's
output changes. Not done: forcing Chrome/Electron to expose their AX tree
(AXEnhancedUserInterface / AXManualAccessibility) — it would reach more apps automatically,
but it has known side effects on window management and needs testing on a Mac first.

"Hi, Steve" → "Hi Steve" by default (`GreetingComma`, toggle `greetingCommaEnabled`, default
off). The engines punctuate the vocative by the book; messages rarely do, and the cleanup
prompt's own examples already write "Hi Sarah,". Deterministic, runs after cleanup and the
dictionary. Only a greeting/thanks that opens a sentence or line, followed by a capitalized
word that isn't a common clause opener ("Thanks, I'll check" keeps it) or a group word
("everyone"). A name that is also a stoplisted word ("Will") keeps the comma.

## 2026-10-28 — British spelling is a deterministic word list behind a toggle

Steve asked to force UK spelling: engines and the cleanup model lean American, so "colour"
and "capitalize" turned up side by side. `BritishSpelling` swaps whole words from a fixed
table (listed -ize/-yze verbs with every inflection, -or→-our stems with only the suffixes
that keep the "u", -er→-re, doubled L, -ense, -og, ae/oe, grey/mould/cosy…). Not suffix
rules: "-ize" by rule breaks size/prize/seize, "-or" breaks doctor and humorous. Left
alone on purpose: meaning-dependent splits (program/programme, license/licence,
practice/practise, check/cheque, tire/tyre, meter/metre) and vocabulary (mom, airplane).
A capitalized word mid-sentence or an all-caps word is treated as a name (Pearl Harbor,
World Health Organization); dictionary replacements are kept. Runs after the engine
(with number formatting, so imports get it) and again after AI cleanup, before the
dictionary's last word. Only when the language is English or auto. Not a prompt rule: the
1.5B model is unreliable at it and cleanup is often off. Default on for Macs whose region
is GB, IE, AU, NZ or ZA; explicit choices win.

## 2026-10-28 — Brit mode: one switch for British spelling and the greeting comma

Noah: one toggle, "Brit mode", covering both. `britModeEnabled` (default on for GB/IE/AU/NZ/
ZA regions) turns on `BritishSpelling` and `GreetingComma` together; the separate
`britishSpellingEnabled` and `greetingCommaEnabled` (both unreleased) are gone. Revises the
earlier entry today: "Hi Steve" is no longer everyone's default, so outside Brit mode the
engines' "Hi, Steve" comes through as before. Sentence case stays its own switch (Settings →
Output → Capitals): it is about slotting phrases mid-sentence, not British style.
Sentence case off never touches a multi-line dictation when the context is unknown: a laid-out
email ("Hi Steve,\n\n…") is composed text, not a phrase, and would otherwise start "hi Steve,"
(found reviewing before 0.1.42).

## 2026-10-29: Restore the borrowed clipboard after the paste reads it, not on a timer

Deepak (0.1.41/0.1.42): dictating into claude.ai in Chrome worked once, then pasted his
previous clipboard while history had the dictation; turning on "Copy to clipboard" fixed it.
0.1.41 made the borrow-and-restore path the default (2026-10-27), and its fixed 1.0 s restore
fires before a busy Chrome page services the synthetic ⌘V. Not the nspasteboard markers:
Chromium's Mac clipboard reads never check ConcealedType. Fix: the borrowed text is a lazy
`NSPasteboardItemDataProvider`, so the first read of the string tells Rhino the paste
happened. Restore 0.25 s after that read, never before the old 1.0 s (a clipboard manager
that ignores the markers may read first, so such setups are no worse than before), and at
5 s if nothing reads it. Rejected: a longer fixed delay (every user waits it out, and a ⌘V
of their own in that window pastes the dictation); dropping the restore (the Oct 19-22
reports wanted their clipboard kept). Not changed: the caret-context AX read before the
paste, which may wake Chrome's accessibility tree and slow the page; revisit if Chrome
pastes are still slow.

## 2026-11-04 — Chrome resumes after dictation, from its tab's "Audio playing" label

Noah: YouTube stayed paused after a cancelled dictation (any stop, in fact; browsers
never resumed, see 2026-09-24). Chrome's Accessibility tab label ends in "- Audio
playing", confirmed live on 156: it appears on play and clears on pause. Unlike an open
audio stream, it separates playing from paused, and it needs no new permission.

Play is sent only when exactly one tab was audible at the pause, no Music/Spotify was
known playing, no player announced a change meanwhile, and that same tab is later present
and quiet. The quiet check proves the Pause reached the tab, so a tab that ignores Pause
can't lead to Play starting a paused Spotify. Chrome holds the label about 2 s, so a short
dictation resumes up to that late; after 5 s of checks it gives up and stays paused. A title
change also leaves it paused. English Chrome only (the label is translated); other browsers unchanged.
Rejected: only pausing Music/Spotify (YouTube audio bleeds into the mic on speakers).

## 2026-11-04 — Whisper leaves memory after 5 idle minutes; cleanup no longer loads at launch

Jacek: "Is it expected for Rhino to use 2gb of memory when its active?" Yes: Whisper stayed loaded
forever and the cleanup model loaded at every launch. Now Whisper is released after 5 idle minutes
and reloaded at recording start, and cleanup waits for the first recording.

Measured on an M4, large-v3-turbo-q5_0 + cleanup model, real launches (Real Mem / footprint):
launch 1.77 GB / 829 MB -> 617 MB / 676 MB; after 5 idle minutes 612 MB / 662 MB -> ~20 MB / ~35-70 MB.
Peak while dictating is unchanged by design (not measured). The cost: Whisper reloads in ~2.7 s
(steady over 3 in-process rounds), which only a dictation shorter than that waits for.

- Parakeet is not released: footprint moved ~85-90 MB -> ~85 MB, so there's nothing to show for it.
  CoreML/ANE memory sits outside these numbers, so its true cost is unmeasured. Reload was ~260 ms.
- Rejected: a Settings toggle (Noah's "less is better", see 2026-10-19). The old
  `unloadWhisperModelWhenIdle` pref still works for anyone who set it; it has had no UI since a95a5d4.
- Loads are now shared (`engineLoad`), because a warm-up at recording start followed by a quick stop
  would otherwise build two Whisper models at once. `engineGeneration` drops a load that finishes
  after the selection changed, a race that already existed.

## 2026-11-05 — AppSumo success screen keeps the code on screen and says to open Rhino first

Russell, Rob, Andrea: "Unlock Rhino" did nothing, because the rhinovoice:// link does nothing until Rhino has been opened once, and the code was never shown again. The success screen now shows the code with a Copy button, tells buyers to open Rhino once, and gives the menu-bar fallback. Site-only change, so no CHANGELOG.md entry.

## 2026-11-05 — Borrowed clipboard is written up front and restored on a fixed 5 s timer

Reverses the lazy provider and read-triggered restore from 2026-10-29. Robert, Steve, Benjamin, Deepak: dictation stops landing in Chrome text boxes after the first one. Benjamin's Loom shows the first landing in a GitHub comment box and the next two not; "Copy to clipboard" on, which pastes without the lazy path, is reliable. The cost is the one rejected on 2026-10-29: a ⌘V of the user's own within 5 s pastes the dictation. A second borrow now saves anything copied since the first, because the longer window makes copy-then-dictate common. Each borrow restarts the 5 s, so steady dictation keeps the old clipboard away until 5 s after the last one. The evidence is not airtight: with Copy on, a dictation whose text was fitted to the caret still used the lazy path, and the fix was not tried with real dictation in Chrome before merge.

## 2026-11-05 — Long messages get paragraphs from code, not the model

Noah: a 90-second dictated Slack message opening with a greeting came out as one block with
cleanup on. The cue gate let it through and no guard fired: the model returned it unchanged.
Replaying through installed Rhino with `Rhino cleanup`, the model laid out messages up to about
500 characters and returned one block from 554 to 1,379 (an ordinary neutral email failed from
about 650, with a sign-off from 526). More prompt wording is unlikely to help, since the prompt
already says "never one solid block", so `MessageLayout` does this deterministically: greeting
line, paragraphs on topic cues or at about 3 sentences, sign-off block. Noah prefers an occasional
odd break to a wall of text.

- Runs on messages (opening greeting or a closing sign-off sentence) with a line of 400+ characters.
  Shorter ones stay with the model, which does them well.
- Those skip the model, saving the call, unless they carry a list cue. Then the model runs first.
- Runs after the model passes, so it also covers transcripts over the model's input budget and
  people who have not downloaded the model, like spoken punctuation. Verbatim apps and non-English
  dictations are excluded.
- Long rambles with no greeting or sign-off stay one block: guessing a topic structure with no sign
  it is a message is a separate decision.

**2026-11-10 — One-click model setup stays click-initiated, never auto-start.** The model step's
footer button became "Download <recommended model> and finish" because new users stalled on the
small per-row Download button. The download still begins only from that click, not on appear: the
all-local rule allows only explicit user-initiated model downloads, and tests/hygiene enforces it.
Same change adds a skippable first-dictation step. It needs no hotkey changes (ShortcutManager is
armed at launch), and onboarding now completes only on Done/Skip there, so quitting mid-practice
replays setup (cheap: permissions skip ahead, the model is already on disk).

## 2026-11-10 — The user's own ⌘V ends the clipboard borrow early

Benjamin went back to Wispr Flow: he copies something, dictates a comment, then presses ⌘V to put the copy after it. Since 0.1.45 that ⌘V, inside the 5 s restore window, pasted the dictation a second time (the cost accepted on 2026-11-05). Now an event tap (`UserPasteWatcher`) sees the user's ⌘V key-down and `ClipboardUtil.restoreBeforeUserPaste` puts their clipboard back before the app receives the key. Rhino's own ⌘V carries a marker in `eventSourceUserData` so it is not mistaken for the user's. The 5 s timer stays as the fallback, so a slow Chrome page still gets the dictation.

Choices: the tap is active, not listen-only, because the restore must finish before the app reads the clipboard; it is enabled only while a borrow is pending, so it never sits in the keystroke path otherwise. It looks at key-downs for ⌘V only and keeps nothing. A ⌘V under 0.3 s after Rhino's is ignored: nobody reacts to seeing text that fast, and Rhino's paste may not be serviced yet. Rejected: going back to a read-triggered restore (broke Chrome, 2026-11-05); a shorter fixed timer (Deepak's late Chrome paste). Not covered: Edit → Paste with the mouse inside the 5 s, and a ⌘V pressed while a busy page still has Rhino's ⌘V queued (both pastes then carry the old clipboard). Not built or run: written in a Linux session, CI Build Check is the gate, and it needs a real try in Rhino Dev in Chrome.

## 2026-11-11 — The push gate tests Parakeet and the cleanup model, and records known gaps instead of hiding them

Until now the gate ran only whisper tiny on synthetic speech, so a broken Parakeet or a cleanup regression could ship (top item of the 2026-11-11 audit). Two new suites, both local-only (skip on CI and with FAST=1, never download a model):

- `tests/parakeet`: the asr suite's synthetic clips through `Rhino bench` with Parakeet v2 and v3, whichever are on disk. Bars allow one word miss per case over the M4 baseline. The time budget is the engine's own inference time (≤1000 ms), not wall time, because the first clip pays a one-time Core ML warm-up of about 15 s.
- `tests/cleanup`: 11 fixed transcripts through `Rhino cleanup --stdin` with `cleanupOnlyWhenNeeded` off, so the model runs every time. Scored for fidelity (required phrases, banned phrases, no more than 1 content word dropped or invented) and for effect (lists become lists, messages get laid out). Both directions matter because the guards turn a broken model into the unchanged transcript, which a harm-only test would pass. The mutation check confirms it: "every output equals its input" fails three cases.

Outputs are deterministic (two runs byte-identical), so bars are exact. Three cases fail on today's model and are marked `known_gap` in cases.json: they print every run and don't block a push, and the scorer says when one starts passing. They are `draft-prompt` ("Draft Matt: see if you can…"), `invented-words` ("looking forward to") and `spoken-edit` ("actually no, make that four" left in). The first two are the audit-3 rewrites, still reaching users. `CleanupFidelityGuard` lets them through because its floors (4 dropped, 3 invented) are tuned for long dictations, and these drop 2 or invent 1. Tightening the guard for short text is the obvious fix, but it needs its own replay against real history, since every legitimate rewrite it rejects is lost cleanup. Rejected: failing the gate on these three (no push could land until the model improves) and deleting them (the regression would be invisible).

## 2026-11-11 — CleanupFidelityGuard is strict on short dictations, and joins don't count

The audit-3 rewrites still reached users ("Draft Matt a message to see if he…" → "Draft Matt: see if you…"; "really liked your place" → "really looking forward to your place"). The guard's floors (reject at 4 dropped or 3 invented content words) were tuned for long dictations; these drop 2 or invent 1. Under 40 words the guard now rejects on any invented content word, or on 2+ dropped content words, that the spoken words don't explain. Explained means a join ("post hog" → "posthog"), a word-form change (shared prefix: "organizing" → "organize", "seatbelt's" → "seatbelt") or a completed fragment ("as f as" → "as far as"). For short text these explained counts replace the old floors, so a short message with three joined brand names is no longer rejected (the old raw counts would have rejected it). Long dictations keep the old rules. "as" and "are" joined the function-word list.

Evidence: 116 real dictations from the installed app's history, transcribed with Parakeet v2 and replayed through cleanup with the model on every one (old build vs new, deterministic). Exactly one output changed: a reworded sentence ("thing… issue" → "issue… problem") now keeps the speaker's words, at the cost of the model's closing period. Reading every row a flat "2 dropped or 2 invented" rule would hit showed mostly good edits (joins, a stammer repair, "smiley face" → emoji), which is why the rule pairs words off instead of counting them. Not caught, by design: a dropped one-content-word sentence ("I found it."); no count-based rule can separate it from removing a filler. The cleanup gate's `draft-prompt` and `invented-words` cases are now enforced; `spoken-edit` stays a known gap.

## 2026-11-11 — Short-dictation guard: real word forms only, adjacent joins, fixed order (code review)

Code review of the first version found it explained away too much and wasn't deterministic. Any prefix counted as a "word form", so "should" → "shouldn't" and "do" → "don't" were accepted. A shared 4-letter prefix let "approve" → "approach" through. Any fragment covered any word starting with it, and joins could pair words from anywhere in the text. Pairing iterated Swift dictionaries, so the same text was accepted 24 of 30 runs and rejected 6. Now: word forms are only the endings s, es, 's, ed, d, ing, er, ers, ly (plus a dropped final e), so "n't" is never explained. A fragment must be one letter, completed into a word of at most 4 letters. A join needs two spoken words side by side. Pairing walks the diff's ordered changes. Up to 2 words on a list heading line ("Shopping list:") don't count as invented. "as"/"are" are ignored only for short dictations, so long dictations are back to the exact old rules. Replay of 116 real dictations: 2 outputs change vs the old guard. Both are rejected rewrites: the earlier "thing… issue" rewording, and "slotssocial dot app" → "slotsocial app" (an email address mangled).

## 2026-11-11 — Spoken edits: a punctuated example, and edits are checked before use

"Let's meet at three, actually no, make that four o'clock" came out unchanged. The model applied the same edit when the text was lowercase with no commas (how every prompt example was written), but not with Parakeet's punctuation. Added one punctuated example ("Ship it on Monday, actually no, make that Tuesday."), deliberately different from the gate case.

Probing 8 corrections and 8 non-corrections on the real model showed the bigger problem: the edits pass had no guard and sometimes kept the retracted words. "Invite Priya, I mean Maya" became "Invite Priya to the kickoff"; "We land at nine, no wait, ten thirty" became "We land at nine". Both are worse than no edit. The punctuated example also garbled one case ("Order thirty shirts, actually make that in navy"). So `spokenEditIsSafe` now gates every edit. An unchanged result always passes. Otherwise the edit must only delete words (in any order, since "fifty dollars, make that forty five" → "forty five dollars" moves one), leave no correction command behind, and keep a word from the correction clause (after the last command, up to the next comma or period). A rejected edit leaves the dictation as spoken. On the probe set this accepts every correct edit and rejects every wrong one. Replay of 116 real dictations: only 1 contains a correction phrase, and its output is unchanged. The cleanup gate's spoken-edit case is enforced now, and a new case checks that "Maya" survives.

## 2026-11-11 — Spoken-edit check covers every command and needs the retraction gone (code review)

Review of the first `spokenEditIsSafe` found it checked only the last command, let a shared word ("with") vouch for a missing correction, never checked the retracted words were removed ("nine, no wait, ten thirty" → "nine thirty" passed), rejected any edit leaving a literal "I mean," in place, split curly apostrophes, and ran the cue pattern through two regex engines. Now one compiled NSRegularExpression serves the cue gate and the check. Each command is judged on its own. Left in with the same neighbours means it wasn't a command; left in with different neighbours means half-applied, so reject. Removed means the correction clause (minus filler and words already said) must survive and the retracted clause must have lost a word. Rejections log which check failed. Gate: `spoken-edit` must also drop "three". `spoken-edit-keeps-correction` is a known gap: the model can't apply "Invite Priya, I mean Maya". The guard rejects its wrong edit, so the user gets their words as spoken, never "Invite Priya".



## 2026-11-11 — A key pressed while the modifier trigger is held makes it a chord, not dictation

With hold-Fn as the trigger, Fn+↑ (Page Up), Fn+← (Home), Fn+Delete and Fn+F-keys started a take, and a quick one counted as a tap so the recording stayed on. Now `ModifierKeyMonitor` has a second listen-only keyDown tap, enabled only while a trigger is held (like UserPasteWatcher), so Rhino isn't on every keystroke's path when idle. The first counted key-down during a press fires `onChord` once. If it lands within `chordCancelWindow` (1 s) of the press, `ShortcutManager` discards the take that press started, quietly and without blocking main on the recorder queue, and ignores the press's release, so it can't count as a tap, arm the double-tap lock or start a deferred hold stop. A later key is a stray press during real dictation: ignored, and the take behaves as before (a long take is never wiped without Esc's confirmation).

Choices: the mic and bubble still start on press with no delay, but the start chime, media pause and the over-limit paywall wait `chordSettleDelay` (150 ms) and are skipped if the take is chorded or stopped first. Not deferred: the system default input switch (it is part of starting the mic on the recorder queue) and the share-panel dismissal in `show()`. A discarded chord take ends through `didFinishDecoding`, so if a previous take is still transcribing the bubble goes back to its decoding state with the drain watch and watchdog re-armed. With a take locked on (hands-free), Fn+↑ behaves exactly as before: the Fn press itself stops and transcribes the take before the chord arrives, so the chord finds nothing to cancel. Rhino's own synthetic keys (typed text, ⌘V, Return can land while the next take's Fn is held) are skipped by source PID. Other apps' synthetic keys (text expanders) still count: nothing in a CGEvent reliably separates them from a keyboard. Autorepeat is ignored, and so is whatever key the cancel shortcut is bound to (Esc by default), which keeps its own flow. Mouse clicks don't count. Keys are only counted, never recorded or logged. Known gaps: a tap then Fn+↑ inside the double-tap window locks the recording on (as before); the press counter is shared with key-combo triggers. Not verified by hand: a real Fn+↑ in Rhino Dev.

## 2026-11-11 — The dictionary learns from the user's own fixes, but only names and brands

Noah wants Rhino to learn spellings without opening the app ("too lazy to go into the app"). After a paste, `DictionaryAutoLearn` reads the focused field through Accessibility every 1.5 s for 30 s. If the user swaps a word Rhino typed (Apsumo → AppSumo, Tidy Cal → TidyCal), it adds a dictionary rule and shows "Learned AppSumo" with Undo. On by default (Settings → Dictionary → Learn from my fixes).

The risk is learning a wrong global rule, so `DictionaryLearner` is narrow. It learns only a one-for-one swap or a two-word join; the new spelling must have a capital letter, and for a swap Rhino's word must not be in the system word list and must be close in spelling. "their" → "there" or "Jon" → "John" never become rules, and a reworded sentence is not a correction. The new spelling must agree across two polls in a row, so a half-typed word is never taken. Password fields, fields over 20k characters, and apps that don't expose their text are skipped. Field text is compared in memory and never stored. Not built: seeding from Contacts (a new permission prompt; Noah to decide) and capitalized words near the cursor (no signal that they are spellings the user wants). Not tried live yet: needs a real dictation in Rhino Dev.

## 2026-11-11 — Auto-learn review fixes

Code review of the first version: a learned rule could be silently deleted, because open Dictionary editors weren't told and wrote their stale copy back. Sentence-start capitals ("Going", "Anyway") passed as "names". Adding 's to a brand would teach Klaviyo → Klaviyo's. A rule could be saved while a recording hid its Undo. An old notice's hide timer could hide the next take's bubble (this was pre-existing for every flash). The notice took over Esc. The watcher compared against pre-fit text and did its field reads on the main thread. Now learn and Undo post `.customDictionaryDidChange`. A real word capitalized at a sentence start is never learned, nor a join into an ordinary word, nor a plural or possessive. Learning waits until the notice can show. `show()` detaches the old bubble's timers. The learned notice leaves Esc to the app. Reads run on a utility queue, and a fix must hold for 3 polls (~3 s).


## 2026-11-11 — Snippets: whole-utterance match only, inserted verbatim

Snippets (like Wispr Flow's): a saved trigger phrase → expansion text. v1 expands only when the
whole dictation is the trigger, compared after `Snippets.normalize` (case, diacritics, every run of
punctuation/whitespace collapsed), so "My calendar link." matches "my calendar link". A match skips
everything that rewrites words: cleanup (and `CleanupOffer` counting), spoken punctuation, British
spelling, the dictionary, greetings, and at insertion the sentence spacing and `ContextCasing` caret
fitting. The expansion lands exactly as typed. History and the long-clip hold are unchanged (they
see the expansion). Free tier, no gate, and a snippet counts zero words toward the free weekly
limit: it is saved text, not dictation, and a long address shouldn't eat the allowance.

- No inline expansion inside a longer sentence. A trigger like "my address" is ordinary speech
  ("I changed my address last week"), and pasting a multi-line address into the middle of that is a
  worse failure than having to dictate the trigger on its own. Doing it safely needs an explicit
  cue ("insert my address") or trigger words nobody says otherwise; revisit with real use.
- Lives as a main-window tab next to Dictionary (where the dictionary is edited), stored in
  UserDefaults as JSON like the dictionary. Duplicate triggers: the first in the list wins, and the
  editor warns. Only usable rows (trigger and expansion both filled) take a phrase, in matching and
  in the warning alike (`Snippets.shadowing`).
- The transcript reaches the matcher after the engine's dictionary pass, number formatting and
  British spelling, so each trigger goes through the same three before comparing
  (`snippetTriggerTranscriptForm`); a trigger matches in its typed or transformed form. "room two"
  matches "room 2", "my clavio link" matches after a clavio → Klaviyo rule.
- Multi-line expansions are pasted even in typing mode: typed newlines are Return keystrokes and
  would send a Slack or Messages message halfway through an address.
- Stored rows decode one by one with defaults for missing fields, so a bad row costs that row. If
  the stored data couldn't be fully read, the first write copies it to
  `snippetsDataUnreadableBackup` (kept once) before replacing it, rather than refusing writes
  forever.

## 2026-11-12 — Auto-learn doesn't watch snippet expansions

A snippet's expansion is text the user saved, inserted verbatim, never heard by the recognizer. An
edit to it right after insertion is the user changing their own text, not correcting a mishearing,
so learning a dictionary rule from it would rewrite future dictations on bad evidence. The pipeline
starts the auto-learn watcher only when no snippet matched.


## 2026-11-11 — Command Mode (beta): rewrite the selection by voice

Select text, hold the Command Mode shortcut, say what to do, release: the embedded Qwen model rewrites the selection and Rhino pastes the result over it (one ⌘V, so one ⌘Z undoes it). Off by default, labelled Beta in Settings → Dictation.

Choices: the default shortcut is ⌃⌥⌘C, a key combination rather than a bare modifier. A modifier tap would fire on every ordinary use of that modifier, and the capture may itself send ⌘C. ⌃⌥⌘C avoids Fn (dictation), Rectangle's ⌃⌥ letters and Finder's ⌥⌘C. The field accepts combinations only. If the same combination is also a dictation trigger, dictation wins and Command Mode stays disabled. The selection is read through Accessibility first (kAXSelectedTextAttribute); if that comes back empty, Rhino ends any pending clipboard borrow, snapshots the clipboard, sends ⌘C, waits up to 0.35 s for a change, and restores the clipboard. If nothing changes, nothing is restored, because nothing was touched. The replacement goes through the borrowed-clipboard paste, so UserPasteWatcher still protects the user's clipboard. Before pasting, Rhino checks that the same app is frontmost and (for AX captures) that the selection hasn't changed. Output that is empty, a refusal, leaked prompt, too long, or identical to the input is not pasted; the bubble says why. Command takes are not saved to history, not counted toward words, and not gated by the paywall. There is no hands-free lock in v1: tap to start / tap to stop works, but double-tap lock does not apply. Rejected: a dedicated "Unreleased" changelog entry (the changelog is staged at release).

Review fixes (same day): the sanitizer only strips a preamble, label, trailing note or fence when it did not come from the selection (and skips the preamble/trailer strip entirely when the selection has such a line of its own), so selected emails, step lists and code survive. ⌘C is used only when Accessibility can't be read at all; an AX answer of "" is trusted, because VS Code / JetBrains / Sublime copy the whole line on ⌘C with no selection. A ⌘C that lands after the 0.35 s timeout is watched for 2 s more and the user's clipboard put back. Before pasting, Rhino checks the app, the focused element (CFEqual on the AX element) and re-reads the selection the way it was captured (a re-copy for ⌘C captures; nothing copied blocks). The shortcut has its own gesture state (`CommandGesture`), hold vs tap decided by key-down time at release; a release reported while the key is physically down (hidSystemState, e.g. the synthetic ⌘C's C key-up) is ignored and the key polled until it really comes up; a release during capture is remembered (held → no recording, tapped → tap-to-stop). Command presses during a dictation and dictation presses during a command take are ignored.

Second review fixes (same day): (1) The late-copy watch only undoes the late synthetic ⌘C. A dictation borrow (`ClipboardUtil.borrowForPaste`) or the user's own ⌘C / ⌘X (seen by `UserPasteWatcher`'s tap, which now also runs while the watch does) stops it without restoring, so a copy the user makes right after "Select text first", or a quick dictation's borrow, is never reverted. (2) Command presses are ignored, with a "Still working on the last command" note, while a capture, re-copy or rewrite+paste is in flight (`SelectionCapture.isBusy`, held for `userPasteGrace` after the paste), so two ⌘C round-trips never snapshot each other's selection as the user's clipboard. (3) A hold released before a slow capture finished shows "Hold the shortcut while you speak" instead of vanishing. Not tap-to-start: the user held and spoke, and the dictation trigger also treats a held-and-released key as a finished take, never as a start. (4) Reverses the "trust AX \"\"" choice above for browsers and Electron apps (bundle list, or Electron Framework inside the app bundle): their web fields answer "" with text selected, so "" means "try ⌘C" there; native apps still trust "". The whole-line problem is handled where it happens instead: in VS Code, Cursor, Windsurf, JetBrains IDEs, Android Studio, Sublime and Zed (by bundle id), a ⌘C copy that is exactly one line ending in a newline counts as no selection. Cost: a deliberately selected full line including its newline is refused there; selecting it without the newline works. (5) Trailer stripping is per paragraph: a trailer-like paragraph stays if it is verbatim in the selection, or if it is within the selection's paragraph count and the selection ends with such a paragraph (reworded sign-offs); a paragraph beyond the selection's count goes. A "This is…" line elsewhere in the selection no longer disables stripping for the whole rewrite.

## 2026-11-12 — A Command Mode take stops the auto-learn watcher

Command Mode (#122) replaces selected text with the model's rewrite. If that selection is the
dictation auto-learn is still watching, the rewrite would look like the user's edit and a word the
model changed could become a dictionary rule. Starting a command take stops the watcher; only
edits the user types count as evidence.

## 2026-11-13 — Auto-learn learns any misspelling the user corrects, not just names

Noah: "can it just update anything you correct, not just capitalized words." `DictionaryLearner` no longer needs a capital in the new word. Lowercase fixes (kubernets → kubernetes, slak → slack) are learned with the same rule + "Learned" notice + Undo, and so are real-word mishearings that differ only in sound-alike opening consonants (shatter → chatter).

Review of the first cut (PR #131) showed "anything" learned grammar and meaning edits as global rules, so these stay skipped: a join into an ordinary word (any way → anyway breaks "is there any way"; may be, every day, in to, all ready); a real word into a non-word (going → goin, daily → dialy); an ordinary word into a name (mark → Marc); and a real → real swap unless both are the same length, differ only before the first vowel, and sound alike there (`onlyOnsetDiffers`), which rules out ran → run, write → wrote, man → men, form → from, quite → quiet, angel → angle, advice → advise, three → tree, fast → last. Short grammar words (`neverRewritten`: the/they, their/there, then/than...) are never a trigger. Jon → John is not learned: two real names, likely a different person.

Casing: an ordinary word fixed at a sentence start is saved lowercase ("Shatter" → "Chatter" teaches shatter → chatter). Names are saved as typed: `SystemWordList.isCommonWord` checks the word list case-sensitively ("John" is only a name, "mark" is ordinary). `CustomDictionary.fittingCase` (exact rules and sound-alikes) capitalizes an all-lowercase replacement where the replaced text starts a sentence and was capitalized; a "." counts only when a space follows and not after e.g./i.e./vs./cf. Replacements with a capital are written verbatim. An all-lowercase ordinary word is never a sound-alike fuzzy term, so a learned "chatter" only rewrites "shatter". Known gap: a non-word fixed at a sentence start (Kubernets → Kubernetes) keeps its capital.
## 2026-11-13 — Chord key-downs are matched to presses by timestamp, not arrival order

0.1.48 felt glitchy: on quick Fn taps the bubble flashed off and on and nothing pasted. The unified log showed "trigger chord → discard take" ~0.4–0.6 s after nearly every take start, then a new take 1–50 ms later. Both event taps (flagsChanged and the chord keyDown tap) are serviced on the main run loop from separate mach ports, and each take start blocks main ~400 ms (audio engine setup, media pause). Events queued during the stall come out of order across the two ports, so a key-down from the second tap was handled while `pressedKey` still pointed at the first press and discarded its take.

Fix: the key tap's mask also includes flagsChanged, so its own port carries trigger edges and key-downs in order (it is still enabled only while a trigger is held, per 2026-11-11). Both taps record press/release timestamps per trigger key (`TriggerEdges`), and a key-down is charged to the press that was held at its timestamp: the current press, the next press if the flags tap hasn't handled it yet (it is marked chorded when it lands, after its onKeyDown), or nobody. A release seen before a key-down means that key-down isn't the earlier press's chord. The flag check on the key-down is only a cheap filter: with Fn as the trigger, macOS sets the Fn flag on arrows, Home/End/Page keys, forward delete and F-keys even when Fn is up. Modifier sides use device-dependent bits (NX_DEVICE*KEYMASK) for both the trigger state and the key-down check, so left ⌘ never reads as a held right-⌘ trigger; events with no device bits fall back to the generic flag. Globe (179) key-downs are never chords. The exact phantom key was not captured on Noah's machine.

## 2026-11-13 — A modifier trigger's bubble waits out the chord settle hidden; the mic doesn't

Noah, on 0.1.49: "i hit fn and up arrow. still shows." Fn+↑ discarded the take correctly, but the bubble had already appeared on the Fn press. Now a take started by a modifier trigger (Fn, right ⌘, any ModifierKeyMonitor trigger, since all of them can chord) starts the mic at once as before, but `IndicatorWindowManager.show(chordSettle:)` keeps the bubble laid out and hidden for `chordSettleDelay`, then reveals it. A chord inside that window discards the take and the reveal is cancelled, so nothing shows. The reveal is cancelled by any hide (discard, stop, Esc) and by the next take's `show()`; releasing the trigger reveals at once, since no chord can land after a release, so a quick tap doesn't wait the full window. The settle and the caret lookup (cursor placement, 100 ms) overlap rather than add; `BubbleRevealGate` is the pure state for both. Key-combination triggers and Command Mode show at once as before: no key can chord them. If a previous take is still decoding when a chord discards the new one, its decoding bubble is put back straight away instead of after the window.

Window: 200 ms, up from 150 ms, and it is one constant for the bubble, start chime, media pause and paywall so they never disagree. Chords in Noah's 0.1.48 logs that are plausibly real landed 20–120 ms after the press (the 0.37–0.63 s cluster was mostly the event-ordering bug fixed the same day, so it was not fitted). 200 ms covers the real ones with margin and stays below the ~250 ms at which a late bubble starts to read as lag; in cursor placement it is only ~100 ms beyond the existing caret wait. A chord slower than 200 ms (deliberate, one finger at a time) still flashes the bubble briefly, then discards as before. Rejected: delaying the mic too (loses the first syllable of real dictation), and a per-key adaptive window (no data to fit it to yet).

Review follow-up (same day): the settle timer runs on main, and so does the chord tap, so after a take-start stall a ↑ pressed 60 ms in could still be queued in the tap's port when the timer fired, and the bubble flashed before the discard. Before revealing, Rhino now asks the window server (`CGEventSource.secondsSinceLastEventType(.hidSystemState, .keyDown)`, independent of main) whether a key went down since the press. If one did, the reveal waits up to 3 × 30 ms for the chord to arrive (its discard cancels the reveal). It is capped because that key may not be a chord (Esc, autorepeat, a Globe key-down), and then the bubble is just up to 90 ms late. The press time is backdated the same way (last modifier change, at most 1 s), so a late handler still counts keys pressed during its stall. Also: a bubble already on screen (previous take decoding, a notice) now stays up during the new take's settle instead of blinking off; the reveal swaps the content in. Not done: on a quick tap the start chime still waits its full 200 ms rather than playing at the release-time reveal (cosmetic).

## 2026-11-13 — Auto-learn watches long fields (Terminal) through a fixed tail window, and logs why each watch ends

"Learn from my fixes" never fired in Terminal: its text area exposes the whole scrollback (~135k characters), over the 20k limit, so every watch stopped at the first read. Now, for a field over the limit, the baseline read takes the last `tailWindow` (8,000) characters with `kAXStringForRangeParameterizedAttribute`, and every later poll reads from that same start offset to the end. The start never moves, so the words line up exactly as in a whole-field read and the existing anchor check (every word before the dictation an exact prefix, every word after it an exact suffix) is unchanged. Output printed after the dictation, a status line or spinner redrawing, scrollback trimmed off the top (shifts text under the fixed offset), a cleared terminal (field shorter than the offset) or more than `maxWindowSpan` (16k) of new text all break the alignment or stop the watch: a missed learn, never a wrong one. Rejected: re-taking a fresh tail each poll and aligning on the nearest words (the window's cut point moves with every edit and with output, so anchors would need fuzzy matching). A field read whole at baseline that grows past the limit stops rather than switching to a window. An element without the range attribute behaves as before (skipped).

Every watch now logs why it ended to the unified log (subsystem com.noahkagan.rhino, category autolearn, info level): not started (setting/Accessibility), app bundle id + AX role + characters read at baseline, dictation not found, field unreadable/too big/secure/focus moved/shrank, each change of poll outcome (text around the dictation changed, `DictionaryLearner.Rejection` reason, not stable yet), timeout with the last outcome, replaced by a new dictation or a Command Mode take, and the learned pair. Field text is never logged; only the learned word pair. `log show --predicate 'subsystem == "com.noahkagan.rhino" AND category == "autolearn"' --last 10m --info`.

## 2026-11-17 — AppSumo buyers are asked for their code in the app, not only on the site

Buyers redeem at /appsumo, download, and never type the code into Rhino. The free first week hides it until the weekly limit hits, and then the purchase looks broken. Four changes: (1) on the /appsumo success screen, Unlock looks secondary until Download is clicked (still clickable) with "Install Rhino first, then click Unlock."; (2) the paywall puts "Already bought it, or have an AppSumo code?" and the field above the $20/invite options, and the placeholder covers both formats (`RH-XXXX-XXXX-XXXX` AppSumo, `RHINO-XXXX-XXXX` purchase code from /thanks); the old `RHINO-XXXX-XXXX` placeholder made AppSumo codes look wrong; (3) a one-time "Bought Rhino on AppSumo?" prompt for installs that are not unlocked, shown only once onboarding is complete (1 s after onboarding finishes on a fresh install, or 1.5 s after launch for installs that already finished it), and it never takes key focus or auto-focuses its field, because launches happen in the background (login item, update relaunch) while the user types elsewhere (`usage.codePromptShown`; grandfathered installs are unlocked, so they never see it; a rhinovoice://unlock link marks it shown). Existing free users who update see it once too, on purpose: that population includes buyers who never entered the code. Skipped under XCTest and RHINO_PREFS_SUITE gate runs; (4) the menu bar gets "Enter AppSumo code…" for free users (opens the panel focused on the field) and "Rhino Unlimited ✓" for unlocked users (opens the thank-you panel). Rejected: showing it during onboarding (it covered the setup window). "Not now" dismisses it for good.

## 2026-11-18 — Chord cancel window 1 s → 0.3 s, timed from the key; chord discards are logged and counted in release

Sylvain (0.1.51, M4 Air): since about the time chords shipped, pressing Fn turns capture "briefly on, then off" in every app and he has to press again. A chord discard is the only path added in that period that ends a live take, and it matches: the bubble hides, nothing is typed, the release is ignored. Not confirmed on his Mac: release builds logged nothing about it, and the key is never recorded. Candidates are another app's synthetic key (remapper, text expander, a second dictation app on Fn), a real key of his own in the first second, or a system key-down that comes with Fn under a code other than 179.

Choices: `chordCancelWindow` is 0.3 s, down from 1 s. Real Fn+↑ chords landed 20–120 ms after the press; the 1 s was partly cover for main-thread stalls, because both ends were handler times. Now the press is the backdated physical time (as the bubble gate already used) and the key is backdated by the window server's last-key-down age (`physicalKeyTime`), falling back to handler time when that age predates the press (a synthetic key doesn't move the hardware clock). The press backdate cap stays 1 s under its own name (`pressBackdateLimit`). A deliberate, slow Fn+↑ (over 0.3 s) now records and behaves like a hold, as before chords existed. Every chord discard is written to the unified log in all builds and counted in defaults (`diag.chordDiscardCount`, last time, delay after the press; never the key). The feedback email appends that count under the typed text, where the user sees it before sending. Rejected: a key whitelist (Globe+letter shortcuts make it long, and the unknown key may be on it) and a setting to turn chords off (wait for the count to say whether it is needed). Not verified by hand; this session had no Mac, CI is the gate.

## 2026-11-20 — Rhino Wrapped: stats computed from history on-device, shared as an image with the invite link

Home shows a "Your Rhino Wrapped" card (Noah-approved mockup) under the stats strip, hidden below 10
completed dictations. Stats are computed off the main thread from three columns of completed rows and
recomputed only when a cheap SQL fingerprint (count, newest timestamp, total text length) changes,
because recordingsDidUpdate fires many times per dictation. The model is a shared singleton so tab
switches (which rebuild Home) don't recompute. "Your word" drops stopwords, fillers, numbers and words
of two letters or fewer; its phrase is the top bigram containing that word ("think" → "I think"), not
the top bigram overall, which is always "of the"-style glue. Share renders a PNG with ImageRenderer
(no dynamic NSColors, so the image matches the user's light/dark mode) and opens
NSSharingServicePicker with "Copy Image" added first. The footer uses the existing referral invite
link (ReferralLink, generated on first use like Share Rhino does), so friends from a shared Wrapped
count toward the 2-friend unlock; nothing is sent until the user shares. The image carries only the
stats, never transcript text beyond the top word and phrase.

## 2026-11-20 — Rhino Wrapped review fixes: NLTokenizer words, 20-char cap, "like" heuristic, no "just"

Review of PR #139. Words come from NLTokenizer(.word), not whitespace/punctuation splitting: Chinese,
Japanese and Thai have no spaces, so whole clauses became "words" and could reach the shared PNG. As a
backstop, a token over 20 characters never counts as "Your word" or in its phrase. "just" is no longer
a filler (it is nearly always a real word and won for everyone), and "like" right after I/you/we/
would/looks/feel… is the verb or a comparison, so it isn't counted. Copy Image writes one PNG item
(two items pasted twice in some apps). The cache key includes the time zone.

## 2026-11-20 — Rhino Wrapped: shown locked from day one, moved above History

Noah tried the card in Rhino Dev and approved a follow-up mockup (newuser-after). The card now sits
directly above History, after the "Dictate fn anywhere" row, because above that row it pushed the core
instruction down. Under 10 dictations it no longer hides: it shows "N of 10" with a progress bar, a
"Try one now" row using the user's own dictation key and a sample phrase (rotates with each dictation),
and the 8 tiles greyed with "K more to unlock", with no Share button. Hiding it gave new users nothing
to aim at. Weak values got kinder notes: no fillers = "clean talker", 0 weekend = "weekdays only", a
1-day streak = "come back tomorrow". The model now also publishes the counted-dictation number (same
rule as compute: completed, non-empty) so the locked count and the unlock agree.

## 2026-11-24 — History and Stats tabs; Home gets "This week" (Bet #151)

Approved mockups (Main/History/Stats). The sidebar is Home, History, Stats, Dictionary, Snippets; History
and Stats wear a "NEW" badge until first opened. Home keeps the strip and Dictate row and drops the full
list and the all-time Wrapped: it shows "This week" (clicks through to Stats) or the locked "N of 10" card,
then the last 3 dictations. Ranges: Week = the last 7 days including today vs the 7 days before (rolling, so
Monday isn't always "down 90%"); Month = this calendar month so far vs the same number of days of last
month (clamped to that month's end), for the same reason; Year (calendar year to date) and All time have
no fair comparison, so their KPI cards show context lines instead (since, workdays, active days, × a
40 wpm typist). Wrapped now takes an interval and Stats uses minimum 1 inside a range; the unlock still
needs 10 dictations all time, so the share card can't be from one dictation for a brand-new user. Stats is
computed in a detached task from one read of the local GRDB store, cached per range by the history
fingerprint + time zone + today's date. Zero network: everything reads RecordingStore.

## 2026-11-24 — Stats/History refresh: DayClock + content-hash signature
- `DayClock` (day-change, clock-change, zone-change notifications, plus window-becomes-key as a sleep-through-midnight fallback) is the one day signal for Stats, Home "This week"/"Recent" and History day headers.
- The stats cache signature hashes every completed row (id, text, time, app, duration) inside SQLite with a 32-bit FNV-1a scalar function summed over rows: no overflow, order-independent, catches same-length edits. Chosen over an in-memory revision counter so edits from another process on the same DB still invalidate.
- History refresh re-reads the already-loaded rows (rounded to whole pages) with the current search/app filter and swaps them in without clearing, so SwiftUI diffs by id and keeps scroll.

## 2026-12-09 — The level meter's audio engine starts off the main thread; bubble delay is measured in release

Scott Rivers: "I hold function and have to wait three or 4 seconds for it to pop up." The mic starts on the press (recorder queue) and the bubble is due 0.2 s later, but the reveal timer, the caret reply and both event taps run on main, and `SpectrumAnalyzer.start()` built and started an `AVAudioEngine` there right after `record()` returned (the ~400 ms take-start stall noted in the 0.1.48 chord entry, on an M4 with the built-in mic). On a Bluetooth or slow USB input that call can take seconds, and the bubble waits behind it. This is the likely cause, not a confirmed one: no version, Mac or mic from Scott yet, and no Mac in this session.

Choices: the engine moved to a serial queue inside a small `MeterTap`; main keeps only "meter wanted", which also drops buffers that land after a stop. Start and stop stay ordered on that queue, as the recorder's are on its own. `BubbleDelays` keeps four numbers in defaults (takes, takes over 1 s, last, slowest; press-to-reveal in ms), logs slow ones to the unified log in all builds, and adds one line to the feedback email, next to the chord count. Not done: the live-preview engine (opt-in, off by default) and the media pause still run on main; a Bluetooth mic's own link warm-up (the "Connecting" state) is physics this does not change.

Follow-up (same day): Noah, on the reply: "faster or appear faster." `chordSettleDelay` goes 200 ms → 150 ms, the floor `BubbleRevealGateTests` allows. It is the only deliberate wait before the bubble and the start chime. Measured Fn+↑ chords landed 20–120 ms after the press, and a key the window server has already seen still holds the reveal (up to 3 × 30 ms). Not lower: under ~120 ms the Fn+↑ flash Noah reported on 0.1.49 comes back.

Code review (2026-12-10): the delay tally counted things that are not a dictation bubble (a decoding bubble put back after a chord discard, Command Mode takes at ~0 ms) and capped a pre-handler stall at the chord logic's 1 s backdate. Now only the dictation path is tallied, the tally is cleared on hide and when a take ends unrevealed, and it backdates the press up to 10 s on its own clock (the chord logic keeps its 1 s). The meter drops buffers from a previous take's engine by generation. Left as is: a chord 150–300 ms after the press now shows the bubble before the discard (was 200–300 ms), to be judged by hand in Rhino Dev; the tally is all-time, not per version.

## 2026-12-08 — Cohere Transcribe 2.0 Nano as an opt-in third engine (Bet #154)

- **FluidAudio 0.15.4 → 0.18.6** for `CoherePipeline`. The rescorer patch is the same one-line change
  re-targeted (the tie-break moved into `arbitratePendingReplacements`). Parakeet gate numbers are
  unchanged after the bump. 0.18.x also pulls a prebuilt NemoTextProcessing (Rust) xcframework through
  its default trait. We don't call it, and an Xcode package dependency can't turn the trait off.
- **Separate engine id `cohere`**, not a `fluidAudioModelVersion`. Several paths map any version
  that isn't "v2" to v3, so a third Parakeet value would quietly load the wrong model.
- **Nano only.** The full 2.0 model is FP16-only (3.7 GB encoder) and too slow for hold-to-talk.
- **Verbatim mode.** Rhino's filler toggle, dictionary, LLM cleanup (fidelity guard) and spoken edits
  all expect what was said. Clean mode drops fillers and self-corrections inside the decoder, which
  would override the user's filler setting and remove the corrections cleanup resolves.
- **CPU + GPU, not the ANE.** The files 0.18.6 downloads use an fp16 `pow` in RMSNorm that decodes
  garbage on some Neural Engines (FluidAudio #1242). On this M4 / macOS 15.8 every clip came out as
  251 dots. The fixed re-exports (`cohere_encoder_v3`, `cohere_decoder_cache_external_v4`) are loaded
  only by FluidAudio after 0.18.6 (#1243). Hand-swapped onto the ANE here, they cut inference by ~30%.
  Move Nano to the ANE once that release ships.
- **Never downloads on select.** `CohereEngine.initialize` throws if the files are missing. The
  download in Settings is the only network call.
- Bench (accent set, 248 Common Voice clips, raw ASR): overall WER is level with Parakeet v2
  (-0.7 pts, within noise). Nano is better only on India/South Asia (-2.6 pts) and is ~8x slower
  (~400 ms vs ~47 ms a clip). It stays opt-in and the default stays Parakeet v2.

## 2026-12-09 — Cohere Nano review fixes: strict install check, Parakeet fallback, idle release

- **"Installed" means ready to load.** `ModelHub.download` makes the `.mlmodelc` folders before the
  weights land, so a cancelled download used to read as installed, and loading it can segfault
  (FluidAudio #1147). `CohereModelStore.isReadyToLoad` reimplements 0.18.6's internal
  `ModelCache.isCacheComplete`: coremldata.bin, a `model.mil` that ends with `}`, non-empty
  `@model_path/` files, and no `*.partial` file anywhere.
- **Cohere selected but not loadable → dictate on Parakeet**, only when the selected Parakeet
  version is already on disk (loading it otherwise downloads). This covers a partial download, a
  failed load, and the file rename FluidAudio #1243 will bring. A notice in the main window and
  Settings → Models says to download Nano again. The preference stays "cohere", so a re-download
  switches back.
- **Nano is freed after idle, like Whisper.** It runs on CPU+GPU, so it would stay in app memory
  all session. Parakeet still isn't freed (ANE weights, shared with live preview).
- **Download only after Download.** No throwaway load (it doubled peak memory next to Parakeet);
  the engine loads Nano on the next recording's prewarm. Progress is rescaled from FluidAudio's
  0–0.5 download share to 0–1.
- **Download generation token** for the Parakeet and Cohere rows: a cancelled download that is
  still unwinding can't overwrite or reset the next download's progress.
- Long clips on Parakeet v2 (FluidAudio 0.18.6 adds a seam-repair pass over 15 s): identical text
  to master on 22–33 s clips; inference went 150→120 ms and 180→130 ms on two synthetic clips and
  130→190 ms on a 22 s real-voice clip (JFK x2). Fine for dictation.

## 2026-12-11 — Mouse+Rhino Sync: the one exception to zero-cloud (Bet #155)

**Exception to the 2026-08-10 HARD CONSTRAINT.** Rhino may send data off the Mac in exactly one
case: the user turns on Settings → Sync (the $5/month Mouse+Rhino Sync subscription shared with
MeetMouse). Rules, all enforced by tests/hygiene or tests/sync:
- Off by default. With it off, the only Sync code that runs queues explicit deletes locally; no
  socket is opened. The dynamic egress check still transcribes with zero non-loopback sockets.
- Text only: each completed dictation's text plus date, duration, source app name, word count and
  model. Never audio, never window titles or URLs (they can carry document names and private links).
- End to end encrypted with the account key before upload; the server stores sealed bytes.
- One host: meetmouse.com (the Worker in the MeetMouse repo), via `OpenSuperWhisper/Sync/SyncService.swift`,
  the only networking file besides the model managers.
Privacy copy that says nothing leaves the Mac now says "unless you turn on Sync" (homepage; other
marketing pages listed in HANDOFF.md).

**Ported, not reinvented.** SyncCore's crypto is MeetMouse's verbatim, labels included ("meetmouse-sync-…"):
one account key and one format, so MeetMouse and the web app can read Rhino items. tests/sync pins
MeetMouse's vectors byte for byte. SyncManager carries MeetMouse's review fixes: envelope
fingerprint beside the key (a key from before Start over is dropped), the unconfirmed recovery key
persisted until "I saved it", the cursor only advancing past handled items, deletes queued while
off, and a change-skip on scan.

**One item per dictation, named by its UUID.** item id = itemID(accountKey, "rhino", uuidString). Noah's
history is ~270 dictations averaging ~550 characters, far under the per-account item cap. Only
completed dictations with non-empty text sync. The scan's change-skip is `completedHistorySignature`
(Rhino's analog of MeetMouse's mtime/size): unchanged signature, no rows read.

**Explicit deletes propagate; retention does not.** Deleting a row or Clear all posts
`userDidDeleteRecordingsNotification` and queues a server delete (even while off). Rows removed by
the Retention setting are only forgotten locally (and remembered as known so restore doesn't bring
them back): retention is per Mac, and a small limit on a new Mac must not wipe the account.

**Restore only adds.** Rows come down with the same UUID, status completed and no audio
(`fileName` "synced-<uuid>.wav", never written). Never overwrites or deletes a local row; remote
tombstones are not applied (same as MeetMouse).

**Unlock is recovery key only, sign-in is code only.** MeetMouse's one-time pairing seals the items
key, not the account key, so it can't unlock a second app (item ids need the account key). The
Worker's returnUrl allowlist doesn't include `rhinovoice://`, so Rhino skips the magic link and asks
for the 6-digit code.

## 2026-12-11 — Sync review fixes (PR #148)

- **A delete during an in-flight first upload is kept.** The ledger marks the upload on the wire
  (`uploading`, not saved); a delete then stays queued and runs after the upload lands. Without it
  the row went to knownRemote and stayed on the server forever. (MeetMouse self-heals: its scan
  queues deletes for tracked files gone from disk. Rhino's scan can't tell a delete from retention.)
- **No envelope = wait, never create.** A missing envelope mid-sync is usually another device's
  Start over between its delete and its put. Rhino stops (stage `.resetElsewhere`, persisted flag
  `syncResetElsewhere`) and only makes a new envelope on "Set up again from this Mac". A changed
  envelope goes straight to the recovery key step. MeetMouse has the same race (not fixed there).
- **Only user deletes reach the server.** `deleteRecording(_:userInitiated:)` defaults to false;
  the History row delete passes true. cleanupMissingFiles (a requeued completed row whose audio
  vanished) only removes it locally.
- **Restore respects this Mac's history settings.** With "Save transcription history" off nothing
  is written (the cursor still moves past it). After a pull that wrote rows, the Retention policy
  runs; its removals never post the user-delete notification, so they stay on the server.
- **Restored rows have no audio.** Play and Regenerate are hidden for `synced-` rows, and
  Regenerate on any completed row whose audio is gone keeps its text instead of overwriting it
  with "Cannot regenerate".
- `completedHistorySignature` includes `modelUsed` (it's in the payload).

## 2026-12-14 — Preserve meaning and isolate work in the dictation pipeline

- Compare ordered numbers and English negations against the text **after** accepted
  spoken edits, including short messages. The cleanup model dropped "not $50"
  from short requests and reduced an already corrected sentence to just "$50."
  Allow equivalent units and numbered list markers. Keep the pre-cleanup text
  whenever the proposed cleanup fails the check.
- Load installed Parakeet models through FluidAudio's local-only loader. Other
  loaders can fetch missing files or attempt automatic recovery. Only explicit
  setup and Settings actions may download. Removed the unused preview vocabulary
  path because it could fetch an additional CTC model.
- Each dictation or file job owns its task. Only the job holding the engine
  permit can request a Whisper abort. Check cancellation after work that can
  suspend, and skip delayed Return when the process or focused field cannot be
  confirmed. This prevents discarded text from showing up after cleanup and
  avoids sending a message in a newly focused field.
- Snapshot the formatting preferences and run recognition output formatting off
  the main actor. Scan idioms and neighboring words once per pass and build the
  result forward in the original UTF-16 coordinates. Repeated full-text scans
  made long imports take seconds even after inference had finished.

## 2026-12-15 — Long Whisper dictations, format only and Italian Settings

Whisper previously received no_timestamps for plain text. That forces a 30-second
seek even when the last phrase is incomplete. On the same synthetic Italian
recording, removing 9.69 seconds from the beginning moved the loss to a whole
sentence about a train. Enable timestamp tokens when the actual post-VAD input
exceeds one window. Only imports requesting timestamps get time labels. Join
ordinary segment text using Whisper's own spacing so internal splits don't
become paragraphs. Both offsets recovered all missing words with Large v3 Turbo.
The optional tests/asr/long-italian.sh needs that local model and the Italian
system voice. The regular gate remains self-contained with the English tiny model.

Offer format only as an explicit third cleanup choice. Keep the AI preference
for backwards compatibility and leave previous opt-outs verbatim. The local
formatter recognizes English and Italian cues, keeps ordered list labels, and
checks that sentence segmentation preserves content. It can run in Claude
without passing prompts to a model. Choosing AI exposes an explicit download
button if needed. Choosing format only never loads the cleanup model.

Use catalog entries for Italian Settings, including text passed through helper
views. Localize tab names before searching them. Keep language names for the
model prompt independent of UI labels. Punctuation practice follows the
dictation language, which may differ from the interface language.

## 2026-12-18 — Purchase code goes first in the PayPal item name; paywall links lost codes to /thanks

PayPal buyers kept emailing for their unlock code (Paolo, Ryan, Frank, Nov-Dec 2026). The code was only shown on rhinovoice.app/thanks, and PayPal's buyer receipt cuts the item name off after about 20 characters ("Rhino for Mac - get..."), so the "get your unlock code at rhinovoice.app/thanks" hint never reached them. Two changes: (1) `item_name` is now "RHINO-33MY-Q56S is your Rhino for Mac unlock code", code first so it survives the truncation and every receipt carries it; (2) the paywall gets a "Bought it but lost your code? Get it here" link under the code field that opens /thanks (code plus one-click unlock), which also covers past buyers whose receipts don't change. This reverses the 2026-10 note that kept `item_name` starting with "Rhino for Mac" for reconciliation: support load outweighs that, and the name still contains "Rhino for Mac". Not a new leak: the code was already in /thanks' public HTML. Panel height 380 → 400 for the extra line. Per-buyer codes emailed on payment were considered and deferred until code sharing is a real problem.

## 2026-12-21 — Text rules only rewrite a phrase when the words around it agree

The December 21 audit found default rules damaging correctly heard text. Spoken "period" stays a word after a count and a singular unit ("two-year period"), not after a plural one: "for two years period" is the command. "Shopping" alone is not listed for the same reason, only "holiday shopping". Colon between commas before "and"/"or" is a list item; other marks also need a punctuation name before them, because "I dictated, comma, and then" is a command. "At one point N" stays words unless a unit or function word follows, since a missed decimal is readable and "1.2 people" is wrong. "At one point two million people" stays words only at the start of a sentence. Default fillers keep "mm" after a number and all-caps "ER"; a custom saved pattern is not touched. Known gaps: names of eras not on the list, "twenty one on one meetings", and "missing comma, extra space".

## 2026-12-21 — A take macOS ended itself is measured from its file; missed releases need two witnesses

`AVAudioRecorder.currentTime` is 0 once the recorder has stopped, so a take ended by a lost device was judged sub-second and deleted, and a failed finish dropped the file's URL. Stop now reads the file's length, but only when the recorder was no longer running, so the normal path still never reopens the file. When the header says empty, the byte count decides: a kept file that fails to transcribe can be retried, a deleted one can't. After a tap timeout the trigger's release is synthesized only if both the modifier flags and the key state say it is up, because cutting off someone mid-sentence is worse than a take that runs on.
