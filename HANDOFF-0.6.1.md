# 0.6.1 handoff (for landing google3 first)

Branches on hcornellier/flutter-mediapipe, both on Google main add173ba (= tag v0.6.0). Author Hugo Cornellier <cornellier@google.com>.

- `0.6.1` = a794958: everything for 0.6.1 except the threads change.
- `0.6.1-threads` = d204fda: `0.6.1` + the CPU threads default (4 commits). Use this one only if Sebastian approves the threads plan (Android/iOS leave it to MediaPipe, desktop half the cores, max 4).

## Commits on 0.6.1

| sha | commit |
|---|---|
| 9d1bce7 | fix(core): report 1.3.0 as the native runtime version |
| c1f8183 | docs: name the 1.3.0 native libraries 0.6.0 bundles |
| b5c22f7 | chore: date the "no 1.3.0 wheel" notes in tests and tools |
| 91aee70 | web: MediaPipe 1.3.0 runtime |
| 1169530 | test: give the hook tests that download Google's libraries 5 minutes |
| 6130034 | ci: serve the hook tests' libraries from a cache |
| 86f0f38 | docs(samples): add the Prepare input data samples to the repo |
| c39209a | changelog: 0.6.1 |
| 8e3dabc | Read MpChunkingMode from whichever retrieval header defines it |
| f862297 | Download the C API GPU reference library from the pinned archive's folder |
| a794958 | chore: set every package to 0.6.1 |

Extra on 0.6.1-threads:

| sha | commit |
|---|---|
| 58f64ca | Leave the CPU thread count to Google's runtime on Android and iOS |
| b5dd4e8 | Accept cpuNumThreads -1 as Google's runtime default |
| 44f1728 | Run Image Segmenter on several CPU threads on desktop |
| d204fda | Document the CPU thread default in mediapipe_core.md |

What they are: runtimeVersion bug fix (reported 1.2.3 though 1.3.0 is bundled; pin tool now moves it, check_repository fails on a mismatch), web to npm 1.3.0 (outputs bit-identical to 1.2.3), Linux arm64 hook-test flake fix (5 min timeout + sha256-checked lib cache in CI, 40/40), vision "prepare input data" guide + samples, 0.6.1 changelogs, two nightly-tooling fixes (retrieval abi_test reads MpChunkingMode from either header, for the 1.3.1 header split; GPU reference lib URL), and the version bump to 0.6.1 (done with `tool/ci/publish_packages.py --prepare --version 0.6.1`; versions are set in google3 first, as 0.6.0 did).

## google3 vs GitHub-only

Copybara exports everything under `packages/` (minus the exclude list in copy.bara.sky, ~56 files; check none of the changed files are on it). So:

- google3 CL: every changed file under `packages/` (47 files on 0.6.1, 55 on 0.6.1-threads). `git diff --name-only add173ba <branch> -- packages/`
- GitHub-only PR: everything else:

- .github/actions/hook-runtimes/action.yml
- .github/workflows/builder.yaml
- .github/workflows/flutter-floor.yaml
- .github/workflows/linux-arm64.yaml
- .github/workflows/windows-arm64.yaml
- README.md
- doc/guides/vision/input.md
- doc/guides/vision/object_detector.md
- doc/mediapipe_core.md
- doc/privacy_and_licenses.md
- gallery/tool/browser/test_browser.mjs
- gallery/tool/browser/test_gallery_journey.mjs
- gallery/tool/browser/test_task_models.mjs
- gallery/tool/web_speech_probe.dart
- samples/README.md
- samples/vision/hand_landmarker/input_image.dart
- samples/vision/hand_landmarker/input_live_stream.dart
- samples/vision/hand_landmarker/input_video.dart
- tool/api_parity/snapshots/core/platform_interface.txt
- tool/api_parity/snapshots/core/platform_interface.web.txt
- tool/check_docs.py
- tool/check_repository.py

(the two tool/api_parity snapshot files are on 0.6.1-threads only).

Must land together: the .github/ hook-runtimes action and workflows call `packages/mediapipe-core/tool/prefill_runtimes.dart`; the root README.md must stay identical to packages/mediapipe-core/README.md (check_repository.py); check_docs.py registers doc/guides/vision/input.md. Either half alone turns main red, as on Dec 3.

Suggested landing: CL in google3 first; pending-CL export as a GitHub PR; push the GitHub-only files onto that PR; CI green on the PR; CL carries COPYBARA_INTEGRATE_REVIEW=<PR url> so the export lands both halves as one commit (needs integrates = [git.integrate(ignore_errors = False)] in the export config). If that is not set up yet: export, then merge the GitHub-only PR immediately after, as with 0.6.0 and #101.

## Testing

- combo061 (first 8 commits, same shas): full sandbox CI 18/18, changed tests 10x on 5 runner kinds.
- threads commits: 10x 50/50, full sandbox CI 18/18 on their own.
- Full sandbox CI on these exact heads (hugocornellier/mediapipe_flutter, Dec 4):
  - `0.6.1` (a794958, PR #181): **18 of 18 workflows green.** Ready to land.
  - `0.6.1-threads` (d204fda, PR #182): 16 of 18 green on attempt 1. The 2 reds are one infra stall: in
    "Android emulator CPU tasks" (run 47408540515), sdk_all_test passed 42/42, then
    face_landmarker_still_image_test never started (flutter test installed the app and heard nothing more;
    no test line after `loading`, killed at its 300 s limit). "Task coverage gate" is red only because it reads
    that job. Rerun of the failed job alone: green (attempt 2, 16:36 CST), then the gate: green (16:39 CST).
    **18 of 18 green.** Ready to land if the threads change is wanted.
  - Gap found (main has it too, not caused by 0.6.1): the unstarted-suite retry (tool/ci/retry_unstarted_suite.py)
    covers sdk_all_test only, not the still-image or modern-text launches in gallery/tool/test_android_sdk_tasks.sh.
