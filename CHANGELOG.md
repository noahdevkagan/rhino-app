# Changelog

User-facing notes, newest first. A release tag `vX.Y.Z` cannot be pushed
without a `## X.Y.Z` section here (enforced by scripts/githooks/pre-push).

## 0.1.59 — 2026-12-22

- "Press Esc to cancel" is no longer cut off in the recording bubble.
- Rhino no longer deletes real words like "period" in "two-year period" or "colon" in "stomach, colon, and liver".
- Numbers are more accurate: "at one point two people left" stays as words, and "one point five million" becomes 1.5 million.
- Removing filler words no longer deletes the "mm" in measurements like 5 mm.
- If macOS ends a recording early, for example when a mic is unplugged, what you said before that is kept.
- Fixed a case where a recording could keep going after you let go of your shortcut.
- Bought Rhino but lost your unlock code? The unlock screen now links to it.

## 0.1.58 — 2026-12-15

- Long dictations with Whisper no longer drop phrases past the 30-second mark.
- Settings → Output → Text cleanup now has three choices: Verbatim, Format only, and Clean up with AI. Format only adds punctuation, quotes, lists and paragraphs on your Mac without the AI model (English and Italian).
- Rhino now speaks Italian: settings, menus, stats and the dictionary are translated, and Italian spoken punctuation works in AI apps.
- AI cleanup can no longer change your numbers or drop a "not". If it tries, Rhino keeps your original words.
- Auto-submit only presses Return if you're still in the same app and field. Discarding a take now cancels just that take.
- Formatting long text is much faster and no longer freezes the app.

## 0.1.57 — 2026-12-10

- The recording bubble appears sooner after you press your shortcut, and no longer waits on the level meter starting up.
- New, experimental: Cohere Nano, an on-device speech model that detects the language on its own. Find it under Settings → Models. Parakeet stays the default and is faster for most people.
- Settings → Models no longer lists the Hebrew model. If you already downloaded it, it keeps working.

## 0.1.56 — 2026-11-24

- History and Stats now have their own tabs. Stats shows your words, time saved, streak, top apps and your Wrapped for this week, this month, this year or all time, compared with the period before, and you can share any of them.
- Home is simpler: a This week card and your last 3 dictations. History has app filters and groups dictations by day.

## 0.1.55 — 2026-11-23

- New on Home: Your Rhino Wrapped. Your most-used word, favorite app, filler word, best streak, peak hour and more, with a Share button that makes an image with your invite link. New users see it fill up over their first 10 dictations.
- Silent recordings no longer type stock phrases like "Vielen Dank." or "Gracias." in German, Spanish, French, Portuguese, Italian or Dutch.

## 0.1.54 — 2026-11-18

- Fixed dictation sometimes turning on and then off when you press Fn. A key now only counts as an Fn shortcut (like Fn+↑) if it lands right after the press.
- The feedback email now includes a count of dictations cancelled as key shortcuts, so reports like this are quicker to pin down.

## 0.1.53 — 2026-11-18

- The code prompt and menu now say "Have an unlock code?" and "Enter unlock code…", so they work for your $20 purchase code as well as AppSumo codes.

## 0.1.52 — 2026-11-17

- Bought Rhino on AppSumo? Rhino now asks for your code once after setup, and "Enter AppSumo code…" is in the menu bar. The code box is first in the unlock window, and the menu shows "Rhino Unlimited ✓" once you're unlocked.

## 0.1.51 — 2026-11-13

- Rhino now learns your spelling fixes in Terminal too, not just in normal text boxes.

## 0.1.50 — 2026-11-13

- Fn+arrow keys (Page Up, Home and friends) no longer flash the recording bubble.

## 0.1.49 — 2026-11-13

- Fixed dictation sometimes flashing on and off without typing anything when you press Fn.
- Rhino now learns any word you fix, not just names. Correct a misspelling like kubernets → kubernetes and it goes in your dictionary, with an Undo.

## 0.1.48 — 2026-11-12

- Fixed Rhino getting stuck after you let go of Fn, which made double-tap Fn feel glitchy and Rhino slow to respond.

## 0.1.47 — 2026-11-12

- Rhino learns your spellings. Dictate a name it gets wrong, fix it right there (Apsumo → AppSumo), and Rhino adds the fix to your dictionary, with an Undo. Turn it off in Settings with “Learn from my fixes”.
- Snippets: save a phrase like “my calendar link” and say it to drop in the full text, exactly as you saved it.
- Command Mode (beta): select text, press ⌃⌥⌘C and say what to change (“make this shorter”). Turn it on in Settings.
- Spoken corrections work mid-sentence: “Ship it Monday, actually no, make that Tuesday” types “Ship it Tuesday.”
- Cleanup keeps your exact words on short dictations instead of rewording them.
- With Fn as your trigger, Fn+arrow keys (Page Up, Home and friends) no longer start a dictation.
- Setup downloads the speech model in one click, then lets you try a first dictation.

## 0.1.46 — 2026-11-10

- Copy something, dictate, then press ⌘V and you get what you copied, not your dictation a second time. Rhino now puts your clipboard back the moment you paste, without making you wait 5 seconds first.
- Long dictated messages are split into a greeting line, paragraphs and a sign-off instead of landing as one block.

## 0.1.45 — 2026-11-05

- Dictating into text boxes in Chrome, like a GitHub comment box, no longer stops working after the first dictation. Rhino now writes your words to the clipboard right away and puts your previous clipboard back 5 seconds later, so a ⌘V of your own in those 5 seconds pastes the dictation.

## 0.1.44 — 2026-11-04

- Rhino uses much less memory when you're not dictating. Whisper models now leave memory after 5 idle minutes and reload when you start recording, and the AI cleanup model waits for your first recording instead of loading at launch.
- With "Pause media during recording" on, YouTube in Chrome now picks back up after you dictate instead of staying paused. It stays paused, as before, if two tabs were playing, if Music or Spotify was also playing, or if Chrome isn't in English.

## 0.1.43 — 2026-10-29

- Dictating into Chrome works every time again. Since 0.1.41, a busy page such as claude.ai could take the paste after Rhino had already put your previous clipboard back, so your old clipboard got pasted instead of your words. Rhino now waits until the app has taken your words before it puts the clipboard back.

## 0.1.42 — 2026-10-28

- New: Settings → Output → Capitals → Sentence case. Turn it off and dictations go in lowercase without a closing period, ready to drop into the middle of a sentence, including in Gmail, Google Docs and other web apps where Rhino can't see the text around your cursor. Names, "I" and questions keep their capitals and question marks, and saying "period" still adds one.
- Brit mode: turn on Settings → Output → Language → Brit mode and English dictations come out as colour, organise, centre and travelled instead of color, organize, center and traveled, and "Hi, Steve" or "Thanks, Steve" become "Hi Steve" and "Thanks Steve". Names like Pearl Harbor stay as they are, and so do your dictionary words. It's on already if your Mac's region is the UK, Ireland, Australia, New Zealand or South Africa.

## 0.1.41 — 2026-10-27

- Dictating into the middle of a sentence now fits in: Rhino lowercases the first word (names, "I" and acronyms keep their capitals), skips the period the speech engine adds, and fixes the spacing at the join. Short dictations of one to three words at the start of a field or line, like a number or a name in a spreadsheet cell, no longer get a period either. Say "period" if you want one. This works in apps that let Rhino read the text around the cursor; elsewhere nothing changes.
- Dictating no longer replaces what you copied. Rhino pastes your words, then puts your previous clipboard back, and clipboard managers like Maccy, Paste and Raycast skip the dictation so it stays out of your history. To keep each dictation on the clipboard instead, turn on Settings > Output > Delivery > Copy to clipboard. If you turned it on yourself before, it stays on.

## 0.1.40 — 2026-10-21

- AI cleanup is now on by default, and Settings → Output → Cleanup is down to three simple controls. After a few dictations, or the first time you dictate a list or an email, Home offers a one-click download of the cleanup model.
- Double-tapping the dictation key no longer makes the bubble pop up, vanish and reappear. A quick double-tap now locks hands-free dictation on the same take.
- Clicking Download on the cleanup model twice, or leaving Home mid-download, no longer starts a second 1 GB download or shows a false error after a good install.
- Invite links now send friends straight to the free download.

## 0.1.39 — 2026-10-18

- Transcripts of imported audio and video files can now include timestamps.
  Turn on Settings → Output → Imported files → Include timestamps, and each
  line starts with its time range in the recording. It's off by default, and
  dictation is unchanged.

## 0.1.38 — 2026-10-13

- Numbers → Prefer digits now covers spoken times ("ten thirty" → 10:30),
  years ("twenty twenty five" → 2025), phone-number digit runs, "a hundred
  people" → 100 people, "fifteen hundred" → 1500, and date ordinals ("the
  twenty-first of October" → the 21st of October). Smart is unchanged.
- Live dictation captions expand correctly instead of appearing cropped inside
  a small black box. Larger text also keeps the Stop and Cancel buttons visible.
- Dictionary sound-alike matching catches more split brand names, such as
  "ads viser" for "Adzviser". Taught spellings also tolerate spacing changes.
- Add dictionary words in bulk: paste a list or two spreadsheet columns, review
  the spellings and optional mishearings, and save them together. Existing
  corrections are kept and duplicate entries are skipped.

## 0.1.37 — 2026-10-08

- The dictation bubble stays near the mouse when an app reports an invalid text
  cursor location, instead of appearing at a screen corner.

## 0.1.36 — 2026-10-06

- The dictation bubble opens at its final size instead of flashing a wide empty
  bar. Cursor placement settles before it appears, so a slow caret lookup no
  longer makes it jump across the screen.
- Saying "period" at the end of a sentence now ends it, even without a pause:
  "I had salmon for dinner period" types "I had salmon for dinner." instead
  of "dinner, period." Phrases like "billing period" or "the Jurassic period"
  keep the word.

## 0.1.35 — 2026-10-06

- Get Rhino Unlimited free by inviting 2 friends. Click "Get Unlimited free"
  in the sidebar or "Get Rhino Unlimited for free" in the menu bar (also
  offered when your free words run out), and send your personal link. When 2
  friends get Rhino through it, your invite page gives you a one-click
  unlock. Friends can get Rhino free on AppSumo or download the free version.
- The share popup no longer appears on its own after a few dictations.

## 0.1.34 — 2026-10-05

- Faster dictation with cleanup on: ordinary sentences are now inserted as soon
  as they're recognized. The cleanup model runs only when there is something to
  format — an email or message, a list, or "new line" / "new paragraph". Turn
  this off under Settings → Output → Cleanup to clean up every dictation
  (English; other languages are unchanged).
- Cleanup can no longer silently delete a sentence or replace your words with
  a drafted reply: when its output drops or invents too much, Rhino keeps the
  transcript as spoken.
- "Thanks a million" and "Million Dollar Weekend" stay as words instead of
  becoming 1,000,000.
- Parakeet no longer uses dictionary "Boost recognition", which could drop
  whole sentences. The dictionary still fixes your names and terms. The toggle
  remains for Whisper.
- Dictations into Conductor are inserted as spoken, like Claude and ChatGPT.
- Fix missed spoken "period" commands after common sentence endings, such as
  "see you there period" and "thanks for reporting this period", with Smart
  formatting on. Spaced or repeated punctuation around a command is consumed
  once, preventing extra full stops. Literal phrases such as "billing period"
  stay intact.
- Drop MP4 videos into Rhino to transcribe their audio entirely on-device.
  History keeps the extracted audio, without storing a copy of the video.
- Fixed a launch crash loop after an audio import was interrupted. Interrupted
  recordings now show a failure with a manual retry option in History.
- Hardened Parakeet audio imports so unreadable files report an error instead
  of using the conversion path implicated in M4A crashes.
- The Rhino Unlimited window is easier to read: the "Get Unlimited" button is
  always highlighted, even while you're working in another app, and the
  window is more compact.

## 0.1.33 — 2026-10-05

- One-click unlock. After buying Rhino or redeeming an AppSumo code, click
  Unlock Rhino on the website and Rhino opens already unlimited. No code to
  copy or type.

## 0.1.32 — 2026-10-04

- Rhino is now free to download. New installs get unlimited dictation for
  their first week, then 2,000 words a week free, every week. Unlimited is
  $20 once: choose Get Rhino Unlimited in the menu bar and enter the code
  from your purchase or your AppSumo code.
- Already using Rhino? Nothing changes for you. Every install set up before
  this version stays unlimited automatically.

## 0.1.31 — 2026-10-02

- Dictate punctuation the way you do on your phone. With Smart formatting
  on, saying "period", "comma", "question mark", "exclamation point",
  "colon", "new line" or "new paragraph" (with a short pause around it)
  types the mark or the break instead of the word. Sentences that just
  mention the words, like "a grace period" or "the word comma", are left
  alone.
- English numbers format automatically: “zero point seven two five” becomes
  “0.725,” and “seven items” becomes “7 items.” No cleanup model or Smart
  formatting toggle required. Choose Smart, Prefer digits, or Keep as spoken
  in Settings → Output → Numbers. Everyday phrases stay words: "at that
  point two people left", "one day", "one more thing", "the one".

## 0.1.30 — 2026-09-25

- Teaching Rhino a word is easier. Rule editing now opens right inside the
  Dictionary card instead of a popup that could get cut off, asks for the
  correct spelling first, and makes the "Rhino hears it as" spelling
  optional. Empty rules are cleaned up automatically.
- New "Fix sound-alikes" setting (on by default): a word you add also fixes
  near-miss spellings of it — add "Klaviyo" and "Clavio" or "Claviyo" get
  fixed too, without listing them. Real words are never changed, so "Stripe"
  won't touch "strip".
- Your dictionary now runs again after AI cleanup, so cleanup can no longer
  undo a spelling you fixed.
- "Fix a word" in History: pick a misheard word in a past transcript and
  teach Rhino the right spelling on the spot.

## 0.1.29 — 2026-09-25

- With "Pause media during recording" on, Rhino no longer starts music or
  videos you had paused yourself. It used to guess what was playing from
  background audio activity, which could restart a paused browser tab or
  Music after you finished dictating. Rhino now resumes playback only when
  it actually paused Music or Spotify for that recording.
- Browser media (YouTube and similar) still pauses while you dictate, but no
  longer resumes on its own afterward — press play when you're ready.

## 0.1.28 — 2026-09-24

- Rhino finishes faster after you stop talking. The AI cleanup pass used to
  re-type your transcript one word-piece at a time; it now guesses ahead
  from what you said and checks many pieces at once, keeping only what it
  would have written anyway. In a local benchmark a 77-word dictation
  dropped from 1.3 seconds to 0.44 and a 249-word one from 4.3 seconds to
  0.74. The first dictation after Rhino has been idle is quicker too. The
  wording of your transcripts is unchanged.
- With "Pause media during recording" on, Rhino no longer starts music you
  had paused yourself. Some apps keep a silent audio stream open in the
  background, which Rhino mistook for playing media and then "resumed" after
  dictating. Rhino now only resumes known media apps like browsers and
  music, podcast and video players.

## 0.1.27 — 2026-09-23

- Happy Rhino Day! Give three friends Rhino Voice for free through AppSumo
  with coupon `rhinofree`. Open “Give 3 friends Rhino for free…” in the menu
  bar to copy the link and coupon or a ready-to-send invitation.
- A one-time sharing popup appears after five successful dictations, once
  Rhino is idle. It leaves your typing focus alone and disappears when you
  start another recording.

## 0.1.26 — 2026-09-22

- If you run a clipboard manager like Maccy, your dictations no longer pile
  up in its history. With "Copy to clipboard" off, Rhino only borrows the
  clipboard for about a second to paste, and fast clipboard managers could
  grab the text in that window. The borrowed text is now marked as
  temporary, the standard signal clipboard managers use to skip an entry.
  Anything you copy yourself still shows up in history as before.

## 0.1.25 — 2026-09-22

- Dictation comes back faster when you use spoken corrections and smart
  formatting together. Rhino runs those as two AI passes, and each one used
  to evict the other's warmed-up instructions, so every dictation re-read
  several hundred tokens of setup after you stopped speaking. Both passes now
  stay warm at once: in a local benchmark that path dropped from about 2.2
  seconds to 0.5. The wording of your transcripts is unchanged.

## 0.1.24 — 2026-09-17

- Starting a recording no longer waits on the app you're dictating into.
  Whatever you've bound — Fn, a custom shortcut, hold-to-record or the
  double-tap hands-free start — it begins right away, even when that app is
  slow to answer. Rhino used to ask the app where your
  text cursor was before it began, so an app with a busy Accessibility
  server could hold up the start of a recording. Those lookups now happen
  in the background: the recording bubble appears immediately at your
  pointer and moves to the text cursor once the app replies. The bubble's
  entrance is also quicker and less bouncy.

## 0.1.23 — 2026-09-16

- Long dictations no longer come back cut off mid-sentence. Rhino's AI
  cleanup pass could truncate transcripts past roughly four minutes of
  speech; it now skips cleanup on very long recordings and throws away any
  cleaned-up text that came back incomplete, so you always keep the full
  transcript.
- Dictating in another language with Language set to Auto-detect no longer
  turns your words into English. Rhino now identifies the language on your
  Mac before the cleanup pass and holds it there, and discards the cleanup
  result outright if it switches languages anyway.

## 0.1.22 — 2026-09-13

- The recording bubble can no longer get stuck on screen. If a transcription never finishes, the bubble dismisses itself after two minutes, and pressing Esc now closes it in every state instead of only while recording, so you no longer have to quit Rhino to get rid of it.
- Dictating into Claude, ChatGPT, or a terminal (Terminal, iTerm2, Warp, WezTerm, kitty, Ghostty, Hyper) now inserts your words verbatim. Rhino skips its AI cleanup pass for those apps so instructions meant for the assistant are passed through instead of being acted on. Toggle under Settings → Advanced → Safeguards.
- Recordings of five minutes or longer are copied to your clipboard and flagged ("Long recording — copied, press ⌘V to paste") instead of being pasted automatically, so a forgotten recording can't dump a wall of text into whatever you had open. History still saves the transcript. Toggle under Settings → Advanced → Safeguards.

## 0.1.21 — 2026-09-05

- Dictating with AirPods no longer gets stuck on "Connecting…". Rhino now
  opens a fresh audio connection for every dictation, so AirPods that
  reconnected since your last one are picked up correctly instead of freezing
  the app until you quit it.
- If AirPods (or any headset mic) disconnect between dictations, Rhino falls
  back to your Mac's microphone within a few seconds instead of waiting
  forever.
- If the live preview can't start, the dictation still records and transcribes
  normally; only the on-screen preview is skipped.

## 0.1.20 — 2026-09-04

- Dictation no longer pastes twice when two copies of Rhino are running.
  Launching Rhino now takes over from any older copy still open — the stuck
  instance left behind by an update, or a second copy started from Downloads
  or a mounted disk image — instead of both of them typing your words.
- Onboarding no longer asks you to download a speech model you already have:
  if Parakeet v3 is on your Mac, it's offered as a choice and Finish works
  right away.
- The main window can be resized freely again; dragging its edge no longer
  snaps it back to a narrow width that clipped the layout.

## 0.1.19 — 2026-09-03

- Finishing a dictation no longer starts music you had paused. Rhino now
  checks whether media was actually playing (Spotify and Music tell it
  directly) instead of guessing from whether anything was using the speakers
  — so a paused song, a Zoom call, or Rhino's own start chime no longer
  trigger a resume.
- No more phantom "Thank you." typed when you said nothing. Whisper's stock
  silence hallucinations are filtered only when the audio agrees there was no
  speech — a real "Thank you." you dictate still comes through.
- Hands-free start chime no longer stutters when you double- or triple-tap the
  dictate key.
- Failed dictations in History now show the exact error, in selectable text
  you can paste into a support report.
- New envelope button in the sidebar footer opens Send Feedback in one click.
- The version number in the sidebar is now clickable and opens What's New.
  Also fixed: Home's "Get a model" banner sometimes opened Settings on the
  wrong tab.

## 0.1.18 — 2026-08-31

- Dictation lands noticeably faster. AI cleanup no longer re-reads its full
  instructions on every dictation — they're prepared once and warmed up while
  you're still speaking — roughly halving cleanup time per dictation, and
  cutting it ~6× with smart formatting on. The speech model also runs a
  warm-up at launch, so the first dictation of the day is as fast as the tenth.
- Custom dictionary's "boost recognition" no longer rebuilds its vocabulary on
  every dictation — boosted dictations are up to ~3× faster.
- Slow-dictation reports can now pinpoint the cause: every dictation logs
  where its time went (reading audio, transcription, cleanup).

## 0.1.17 — 2026-08-31

- New: hide the menu bar icon (Settings → Advanced → App). Dictation keeps
  working with it hidden; open Rhino again from Applications or Spotlight to
  bring the window back.
- Picking Fn as your dictate key in Settings now also switches off the Mac's
  own press-🌐-for-emoji shortcut, so the emoji picker stops popping up in
  the middle of dictating. Setup already did this — switching to Fn
  afterwards didn't. Emoji stays available on ⌃⌘Space, and you can undo it
  in System Settings → Keyboard.

## 0.1.16 — 2026-08-27

- Setup now recommends Parakeet v2 — the fastest, most accurate pick for
  English and the model behind our published accuracy benchmark. Dictating
  in another language? Pick Whisper Large v3 Turbo in setup, or Parakeet
  v3 (multilingual) any time in Settings → Models.

## 0.1.15 — 2026-08-27

- New: Spoken edits (Settings → Output → Cleanup). Correct yourself out
  loud — "the demo is Tuesday… wait, scrap that, it moved to Thursday" —
  and Rhino types only the corrected version. Works with "scrap that",
  "scratch that", "I mean", "actually, make that…", and "scrap all of
  that" to start over. Off by default.
- Dictated emails now format properly at real length: longer messages come
  out in short paragraphs instead of one solid block, and the sign-off name
  no longer picks up a stray period.
- Music and podcasts resume again after dictating when "pause audio while
  dictating" is on — macOS 15.4 broke the old resume check in shipped
  builds; the new one doesn't rely on the API Apple locked down.
- Dictating in German (or any non-English language) no longer comes back
  in English or Russian at times: the cleanup pass is pinned to your
  dictation language, and the Parakeet model now gets told which language
  you selected instead of guessing per phrase.
- Fixed a rare crash — and a stuck live microphone — when the dictate key
  was released almost immediately after pressing it.

## 0.1.14 — 2026-08-20

- Setup is now three numbered steps shown one at a time — Permissions →
  Dictate key → Speech model — moving forward automatically as you complete
  each, instead of one long screen that read like settings. Completed steps
  stay clickable if you want to go back.
- When an update is available, the red dot now sits on the rhino icon in the
  menu bar like a notification badge, instead of floating as a stray dot
  beside it. The icon still adapts to light and dark menu bars.
- A new "Dictionary…" item in the menu bar (⌘D while the menu is open) opens
  the main window already on the Dictionary tab, so you can add or fix a
  word immediately.

## 0.1.13 — 2026-08-20

- Smart formatting now lays dictated emails out as emails — greeting on its
  own line, a blank line between thoughts, sign-off and name on their own
  lines — instead of one long run-on line.
- Say "new line" or "new paragraph" while dictating (with smart formatting
  on) to insert real breaks. Sentences that just happen to contain those
  words are left alone.
- Memory no longer climbs dictation after dictation with Parakeet: the
  speech model is loaded once and reused, instead of being rebuilt for every
  dictation and live preview.

## 0.1.12 — 2026-08-19

- First-time setup now walks you through the two permissions Rhino needs,
  with live status — and it registers Rhino in the Accessibility list for
  you, so the toggle is right there instead of a hunt through System
  Settings.
- Setup is simpler: pick one of two speech models (Parakeet v3 is
  recommended), with punctuation cleanup as a clearly optional add-on. The
  other model variants still live in Settings → Models.
- The dictate-key choice in setup now actually applies — it silently stayed
  Fn before, whatever you picked. The alternative key is now Right ⌘.
- After setup, pressing Fn no longer pops the Mac's emoji picker
  mid-dictation. Emoji stays available with ⌃⌘Space; undo anytime in
  System Settings → Keyboard.
- Parakeet downloads show a real progress bar, plus a note while the model
  is optimized for your Mac — no more wondering if the spinner is stuck.
- Fixed a crash that could hit the next dictation after AirPods or your
  microphone changed, and a rare crash when cancelling with Esc just as a
  transcription finished.
- Dictations no longer vanish silently when the Accessibility grant has
  gone stale: the text stays on the clipboard with a notice explaining the
  one-time fix, and Settings → Dictation shows live permission status.

## 0.1.11 — 2026-08-19

- First-time setup no longer fails with a "TranscriptionError error 0" dialog
  when Parakeet was already downloaded: the checkmarked model is now the one
  Continue actually verifies, instead of the Whisper default.
- The menu bar shows a red dot and an "Install Update…" item when an update
  is ready to install; both clear once you're up to date.
- Speech-model load failures now explain what went wrong in plain words
  instead of a raw error code.

## 0.1.10 — 2026-08-18

- Home and History are now one screen: your dictation stats sit on top with
  your history and search right below.
- The active model is shown on Home, so you can always see what's doing the
  transcribing — click it to switch models.
- Settings opens inside the main window and was redesigned with Apple-style
  grouped cells.
- The recording indicator is now a compact black pill docked at the bottom of
  the screen, showing the app you're dictating into and a live waveform.
- The live transcription preview shows your words sooner and the bubble
  expands smoothly instead of snapping.
- About Rhino: thank you to Paul Stamatiou for all the feedback.

## 0.1.9 — 2026-08-18

- Same app as 0.1.8, re-issued with a new update-signing key after moving
  releases to a new machine. Installed 0.1.1–0.1.8 copies can't verify this
  update automatically — download this version once from the website and
  future updates work normally again.

## 0.1.8 — 2026-08-18

- Turning on "Clean up with an LLM" now downloads the on-device cleanup model
  automatically, so cleanup and Smart formatting work right away instead of
  silently doing nothing until the model was fetched by hand.
- Update prompts now include the matching changelog notes, so you can see
  what's new before installing each Rhino update.

## 0.1.7 — 2026-08-13

- Added a menu-bar feedback form that opens a prefilled email straight to
  Noah, including the running Rhino version.
- Added optional Smart formatting under Settings → Output → Cleanup, turning
  dictated enumerations into bulleted or numbered lists entirely on-device.
- Made finished dictations appear sooner by removing redundant audio work and
  moving history bookkeeping after text insertion.

## 0.1.6 — 2026-08-12

- Removed the oversized keyboard diagram from first-time setup so it no longer
  covers the shortcut and speech-model choices.

## 0.1.5 — 2026-08-12

- Updated Rhino's app icon with crisp high-resolution artwork that stays sharp
  at every macOS icon size.

## 0.1.4 — 2026-08-12

- Fixed the Fn shortcut getting stuck in an Input Monitoring permission loop
  even after access was enabled. Rhino now uses its existing Accessibility
  permission for both global Fn detection and typing into other apps.

## 0.1.3 — 2026-08-12

- Fixed the Fn shortcut permission flow so dictation works while other apps
  are focused, with a clear prompt for the required Input Monitoring access.
- Fixed a crash when deleting a dictionary rule while one of its text fields
  was focused.
- Fixed the Home screen showing a dash instead of the active dictation
  shortcut.

## 0.1.2 — 2026-08-11

- "Open System Settings" in the permissions banner now takes you straight
  to the exact privacy pane (Microphone, then Accessibility) instead of
  the Privacy & Security front page.

## 0.1.1 — 2026-08-11

- **Hands-free mode**: double-press your dictation shortcut to lock
  recording on — nothing to hold — and press it again to stop. On by
  default; toggle in Settings → Dictation.
- Dictation failures now say what went wrong (like "Model not loaded —
  check Settings → Models") instead of a bare "Transcription failed".
- Home shows a banner when no speech model is installed, with a button
  that takes you straight to the model downloads.
- Setup now verifies your chosen model actually loads before finishing,
  and interrupted model downloads are detected and retried instead of
  silently breaking every dictation.
- Cleanup now restores short words the engine dropped ("Schedule review"
  → "Schedule the review") when the optional cleanup model is enabled.

## 0.1.0 — 2026-08-11

- Rhino is born: new name, icon, menu-bar rhino, and a redesigned home
  with your dictation stats.
- Hold **Fn** to dictate (default), release to insert. Launch at login and
  live in the menu bar, on by default.

- Radically simplified: removed per-app rules, the SenseVoice and Apple
  Speech engines, translation, mouse/latch/submit trigger modes, the
  indicator layout editor, and the advanced decoding knobs. One shortcut,
  two engines (Parakeet + Whisper), sane defaults.
- Faster first dictation: the speech engine and cleanup model now load at
  launch instead of on your first recording.
- New Rhino app icon and a rhino menu-bar icon.
- Dictation history is on by default, stored only on this Mac; the main
  window now shows your stats (words, time saved, speed), history, and
  the dictionary.

- Silence no longer produces text: dictating nothing (or a dead mic) now
  inserts nothing, instead of an occasional hallucinated word.
- AI cleanup now always runs on the built-in on-device model; the Ollama
  server option and the post-record shell hook were removed.

- All-local, provably: removed the Remote (OpenAI-compatible/Groq)
  transcription engine and remote LLM cleanup entirely — every engine and
  cleanup model now runs on your Mac. Existing remote configurations fall
  back to Whisper / the built-in cleanup model, and stored remote API keys
  are removed from the Keychain.
- Removed the GitHub release-check ping; updates go only through the
  signed Sparkle feed, checked over HTTPS.
- Ollama cleanup connections are now restricted to this machine
  (localhost) — remote Ollama URLs are refused.
- New hygiene test gate: every push must transcribe end-to-end with zero
  non-localhost network connections.
- Initial skeleton from ~/app-template.
