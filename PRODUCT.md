# Product principles

Draft written Dec 29, 2026 from what the owner has said and from AGENTS.md. He edits this file. When a request conflicts with a line here, say so before building. This repo is public: keep this file free of customer details and private numbers.

## What Rhino is

Hold a hotkey, speak, release, and the text lands in whatever app has focus. Everything runs on the Mac. (AGENTS.md)

## Rules for what gets built

1. All-local, zero cloud. On-device speech recognition and an embedded LLM for cleanup. The only network calls are update checks to our own appcast and model downloads the user starts. Anything else is a bug. (AGENTS.md)
2. Simplify before adding. No random features. (Owner, Oct 2026)
3. Score a request as weight x users / effort. Build it only at about 4 or higher. Weigh higher anything that makes the app more viral, more popular or more different from the alternatives. (Owner, Oct 2026)
4. Accuracy and latency are measured, not felt. A change that makes dictation slower or less accurate needs a reason. (bench/, tests/latency)
5. Site copy claims only what the app does. No invented anecdotes and no compliance claims. (SITE-PLAYBOOK.md)

## How feedback is handled

User emails are batched and reviewed once a week as critical bugs and improvements, each with a score from rule 3. Nothing is built as it arrives. (Owner, Oct 2026)

## How a change is checked

Run the `verify` skill (`.claude/skills/verify/SKILL.md`). The scorecard in `bench/history.jsonl` says whether accuracy, cleanup and latency moved.

## Open questions for the owner

1. Which single number says Rhino is working: downloads, daily dictations, or word error rate against the alternatives?
2. What counts as "more viral" here?
