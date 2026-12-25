# Mask Tracker

`MaskTracker` wraps Google's Mask Tracker task, new in MediaPipe 1.5.0:
choose objects in a video with points, a box or strokes, then get each
object's mask, box and score for every frame. Google's models for it are
EdgeTAM bundles; the package pins `edgetam_S512_m2_fp16.task`
(`VisionModels.maskTracker`, 36.7 MB). Its model card licenses it under
Apache-2.0, and its `NOTICE` names what it derives from: Meta's EdgeTAM
checkpoint, which builds on SAM 2 and RepViT, all three under Apache-2.0. An
app that ships the model should keep that attribution.

This page says what the package offers, what was run and what was not. The
capability query, `queryMaskTrackerCapabilities()`, is the source of truth for
where the task is offered.

## What this version offers

| | |
| --- | --- |
| Targets | The CPU on Linux x64 and arm64, macOS arm64 (14+), iOS (15+) and 64-bit Android. Refused in browsers and on Windows. |
| Delegate | CPU only. |
| Mode | Video: `trackForVideo` with increasing millisecond timestamps. No live stream mode yet. |
| Selections | `addObject` and `updateObject` (points and a box), `addObjectFromStrokes` and `updateObjectFromStrokes`, `removeObject`, `reset`, `supportsStrokes`. |
| Masks | `MaskTrackerMaskType.objectMasks` (a binary mask per object, the default), `categoryMask` (one color-coded RGBA image, with optional `maskColors`) and `none`. |

```dart
final tracker = await MaskTracker.create(
  MaskTrackerOptions(model: VisionModels.maskTracker),
);
await tracker.addObject(
  1,
  ObjectSelection(box: const RectF(left: .1, top: .2, right: .4, bottom: .6)),
);
final result = await tracker.trackForVideo(frame, timestampMilliseconds: 0);
final object = result.objects.single;
if (object.score > 0) {
  // object.mask!.values: 255 where the object is, indexed y * width + x.
}
await tracker.dispose();
```

Calls run one at a time, in call order, on the task's worker isolate. An
object added, updated or removed takes effect with the next frame tracked
after the call.

## What was run, and how

Everything in this section was run on one machine: Linux x64, an AMD EPYC
7B12 without a GPU, on December 25, 2026, with Google's 1.5.0 vision library
(`libmediapipe_tasks_vision.so`, the file the hook pins) and the pinned model.

- **The package repeats Google's C API exactly.**
  `test/mask_tracker_test.dart` runs a scenario of five trackers on a
  synthetic clip (every call the API has, every mask type, an odd frame size)
  and compares every score, box and mask pixel with what Google's C functions
  answered when called without this package
  (`tool/generate_mask_tracker_c_api_reference.py`, through ctypes
  structures written from Google's header). On that machine all of them were
  equal, bit for bit, in every run, so the test allows no difference there.
  This proves the bindings, the worker isolate and the copy of the results.
  It is not a comparison with Google's Python API: both sides call the same
  library.
- **Google's own Python API has not been compared yet.**
  `tool/generate_mask_tracker_reference.py` is written for Google's 1.5.0
  wheel but has not been run, so `official_reference.json` does not exist and
  the test that reads it is skipped. See
  [the fixture notes](../test/fixtures/mask_tracker/README.md).
- **Google's behavior the package relies on**, each seen through the C API
  and, where a test is named, through the package:
  - An object's mask is an 8-bit RGBA image the size of the frame, opaque,
    with the same value (0 or 255) in red, green and blue. Its extent agrees
    with the object's box within 0.37 pixels.
  - The category mask's background is opaque black; `maskColors` come out as
    8-bit values rounded down (0.5 is 127), and without colors the palette
    starts with white, then red.
  - A lost object has a negative score, an all-zero box and an empty mask.
  - Google refuses a selection without a point or a box, with more than
    eight points (a box counting as two) and with a box that is not left to
    right and top to bottom; the package refuses these first, with an
    `ArgumentError`. Google accepts points outside the frame and a selection
    of negative points only.
  - Adding an id twice fails with status 6, and updating or removing an
    unknown id with status 5; the tracker stays usable
    (`test/mask_tracker_test.dart`).
  - At most 15 objects are tracked; the sixteenth fails with status 8.
  - A timestamp that does not increase is refused, and `reset()` lets the
    next clip start at 0.
  - EdgeTAM has no stroke inputs (`supportsStrokes()` is false): Google
    samples points along the positive strokes, and refuses strokes without a
    positive one.
  - `MpImageDataUint8` returns an image's rows without their padding, even
    when `MpImageGetWidthStep` reports padded rows (a 5-pixel-wide RGBA
    image has a 32-byte step). The result copy reads four bytes a pixel.
  - With this model and this clip, turning `enableRoiTracking` off changed
    no value, so the references do not show that the option has an effect;
    `test/mask_tracker_api_test.dart` checks that it reaches Google's
    options.
- A 256 x 192 frame with two objects took about 0.25 s there, and one with
  fifteen objects 1.5 s. These are observations, not benchmarks.

## What was not run

- **Android, iOS, macOS and Linux arm64.** The capability query offers the
  CPU there so that CI can run the task; nothing has. On a CPU other than
  the reference's, the test holds the results to coarse sanity bounds (boxes
  within 0.02, mask intersection over union of 0.95) and prints the
  differences. Those bounds are not measured tolerances: set them from CI's
  numbers.
- **Windows.** Not run, so the package refuses the task there, and the hook
  refuses `mask_tracker` in a Windows build's `tasks` list.
- **Any GPU.** No GPU has run the task, so the package offers the CPU only.
  Google's header also has an NPU delegate and a `cache_dir` for compiled
  models, which the package does not expose.
- **32-bit Android.** Not offered.

## What is left out, and why

- **Browsers.** Google's `@mediapipe/tasks-vision` 1.5.0 has a `MaskTracker`
  class, but with WebAssembly files of its own
  (`FilesetResolver.forMaskTracker`, `wasm/mask_tracker_wasm_*`), beside the
  ones its other vision tasks share. This package's browser plugin pins and
  loads only the shared ones (`assets/runtime.json`, core's
  `assets/verified_runtime.js`), so `MaskTracker.create` throws
  `RuntimeUnavailableException` in a browser, with that reason. This is the
  package's gap, not Google's.
- **Live stream mode.** The other tasks run live streams on Google's VIDEO
  calls behind the package's flow limiter. Mask Tracker's `reset()` would
  have to discard the limiter's queued frame and the frame in flight, which
  the limiter cannot do yet.
- **Mask prompts, the tracking region, packed masks and raw logits**
  (`MpMaskTrackerAddObjectFromMask`, `roi` and `prev_roi`,
  `MP_MASK_TRACKER_MASK_TYPE_PACKED_BINARY_MASKS` and `_RAW_LOGITS`).
  Google's C API has them; its JavaScript API, as its 1.5.0 type
  declarations describe it, does not. They are left out so that a browser
  backend can later serve the same API.
- **Rotation.** Google's call takes no image processing options, so
  `trackForVideo` has no `rotationDegrees`: pass frames upright.

## Regenerating the references

```sh
dart tool/download_models.dart mask_tracker
dart test test/mask_tracker_api_test.dart   # also fetches Google's library
python3 -B tool/generate_mask_tracker_c_api_reference.py
python3 -B tool/generate_mask_tracker_reference.py   # needs Google's 1.5.0 wheel
dart test test/mask_tracker_test.dart
```

`MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR` points the test at references made on
the machine that runs it (both generators take `--output`), which it then
holds to equality.
