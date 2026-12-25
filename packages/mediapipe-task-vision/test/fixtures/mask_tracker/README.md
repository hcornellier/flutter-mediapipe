# Mask Tracker references

Two references of one scenario, which `test/mask_tracker_test.dart` compares
the package with. The scenario is `tool/mask_tracker_scenario.py`: a
synthetic clip and the calls made on it. Both generators run it and write the
same JSON layout.

| File | From | State |
| --- | --- | --- |
| `c_api_reference.json` | Google's C API, called through ctypes without this package: `tool/generate_mask_tracker_c_api_reference.py` | Checked in. |
| `official_reference.json` | Google's Python API from its 1.5.0 wheel: `tool/generate_mask_tracker_reference.py` | **Not generated yet.** The generator has not been run, and the test that reads the file is skipped while it is absent. |

The C API reference is not a reference from Google's Python: it comes from
the same library the package loads. It shows that the package's bindings,
worker isolate and result copy add or lose nothing. Whether Google's Python
API agrees with it has not been measured.

## The clip

Six frames of 256 x 192 RGB pixels, made with integer arithmetic so that the
Python tools and the Dart test build the same bytes (the JSON records each
frame's SHA-256, which the test checks): a textured background, a red disc
moving 6 pixels right a frame, a cyan square moving 4 pixels down a frame and
a yellow rectangle that stays put. No file holds the frames. One case uses
the clip's top left 251 x 189 pixels, so that Google pads its image rows.

## The cases

Each case is one tracker; `steps` lists its calls in order, and each `track`
step holds Google's answer: every object's id, score, predicted IoU and box,
and its mask (the red channel of Google's RGBA mask, gzip-compressed and
base64-encoded, with its SHA-256), or the color-coded mask.

- `object_masks`: `supportsStrokes`; an object by a box and one by a positive
  and a negative point, followed for four frames; `updateObject`,
  `removeObject`, `addObjectFromStrokes`; then `reset`, a clip that starts at
  timestamp 0 again, and `updateObjectFromStrokes`.
- `category_mask_colors`: a frame before any object (no mask), then two
  objects in two given colors.
- `category_mask_palette`: the same objects in Google's own palette.
- `no_masks_no_roi_tracking`: `MaskTrackerMaskType.none` with
  region-of-interest tracking off.
- `odd_frame_size`: object masks on the 251 x 189 frames.

Both generators stop unless the answers show that every kind of call took
effect (`check` in the scenario: the boxes follow the disc and the square,
the update and the strokes move an object to another shape, the removed
object is gone, the reset leaves only the new object, the colors are the ones
given, and every mask covers what its box says within a pixel), so a wrapper
that dropped or misread a call could not still match.

## How `c_api_reference.json` was made

On December 25, 2026, on Linux x64 (an AMD EPYC 7B12, no GPU), from the
package folder:

```sh
dart tool/download_models.dart mask_tracker
dart test test/mask_tracker_api_test.dart   # the hook fetches Google's library
python3 -B tool/generate_mask_tracker_c_api_reference.py
```

The tool needs only Python's standard library. It refuses a library other
than the one core pins for the host
(`.dart_tool/lib/libmediapipe_tasks_vision.so`, MediaPipe 1.5.0, SHA-256
`63c66d37...`) and a model other than `VisionModels.maskTracker`
(`edgetam_S512_m2_fp16.task`, SHA-256 `7db57811...`); the JSON records both
digests in full. It creates each tracker on the CPU delegate in VIDEO mode
with zero-initialized options but for the case's settings, as the package
does. Three runs wrote the same file byte for byte, also when the options
named Flutter instead of Python as the host environment.

## Tolerances

- **On the CPU a reference was made on: none.** There the test requires every
  score, predicted IoU and box to be equal and every mask pixel to be the
  same. Measured on the machine above: the package's results were equal to
  the C API reference, bit for bit, in every run, for all five cases and for
  padded RGB, RGBA and BGRA input (the largest difference of each kind was
  0). The test recognizes the CPU by `/proc/cpuinfo`'s model name, or takes
  `MEDIAPIPE_MASK_TRACKER_REFERENCE_DIR` as a folder of references made on
  the machine that runs it.
- **On another CPU: coarse sanity bounds, not tolerances.** Google's CPU
  inference picks its kernels by CPU, so other CPUs may give other values;
  none has run the task. Until one has, the test only checks there that the
  same objects are tracked or lost, that boxes are within 0.02 and predicted
  IoUs within 0.05, and that masks overlap the reference's with an
  intersection over union of at least 0.95, and it prints the largest
  differences. Replace these bounds with measured ones once CI has numbers.
- **On every host:** each mask covers what Google's box for the object says,
  within one pixel. The reference's own masks and boxes differ by 0.37
  pixels at most.
- **Against Google's Python API: not measured.** The same rules apply to
  `official_reference.json` once it exists. If Google's Python and the C
  library differ on the same CPU, the test fails and prints by how much;
  that number, not a guess, should then decide the tolerance.
