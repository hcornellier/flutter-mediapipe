"""Generate the Mask Tracker reference through Google's unmodified Python API.

It runs Google's release wheel pinned for this host (core's
`releaseReferenceWheels`, MediaPipe 1.5.0, through tool/official_wheels.py)
on the scenario in mask_tracker_scenario.py: a synthetic six-frame clip, on
which objects are added by box, points and strokes, updated, removed and
reset, with each mask type. It writes
test/fixtures/mask_tracker/official_reference.json, which
test/mask_tracker_test.dart compares the package with; that test is skipped
while the file is absent.

Run it in a Python environment that holds the pinned wheel, after
`dart tool/download_models.dart mask_tracker`:

    python3 -B tool/generate_mask_tracker_reference.py

--python-package-root may point at an extracted, checksum-verified copy of the
wheel instead. The tool refuses another native library or model than the
pinned ones. Ordinary Dart tests need neither Python nor network access.
"""
import argparse
import hashlib
import os
from pathlib import Path
import platform
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'mediapipe-core/tool'))
from official_wheels import host_runtime, host_target  # noqa: E402
from model_pins import model_sha256  # noqa: E402
from tool_helpers import reference_json  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mask_tracker_scenario as scenario  # noqa: E402

WHEELS = 'releaseReferenceWheels'
PACKAGE = Path(__file__).resolve().parents[1]
# The model pin the package itself uses (VisionModels.maskTracker).
MODEL_SHA256 = model_sha256(scenario.MODEL)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def cpu_model():
    """The host CPU's name: XNNPACK picks its kernels by CPU, so the test
    holds another CPU to this reference less strictly."""
    cpuinfo = Path('/proc/cpuinfo')
    if cpuinfo.is_file():
        for line in cpuinfo.read_text().splitlines():
            if line.startswith('model name'):
                return line.split(':', 1)[1].strip()
    return platform.processor() or platform.machine()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--python-package-root', type=Path)
    parser.add_argument('--output', type=Path,
                        default=PACKAGE / 'test/fixtures/mask_tracker/official_reference.json')
    args = parser.parse_args()
    if args.python_package_root:
        sys.path.insert(0, str(args.python_package_root.resolve()))
    os.environ.setdefault('MPLCONFIGDIR', str(PACKAGE / 'build/matplotlib'))
    import mediapipe as mp
    import numpy as np
    from mediapipe.tasks.python.components.containers import keypoint as keypoint_module
    from mediapipe.tasks.python.components.containers import rect as rect_module
    from mediapipe.tasks.python.vision import mask_tracker as api

    runtime = host_runtime(WHEELS)
    assert mp.__version__ == runtime['version'], mp.__version__
    library = Path(mp.__file__).parent / 'tasks/c' / runtime['library']
    assert digest(library.read_bytes()) == runtime['library_sha256']
    model = PACKAGE / 'models' / scenario.MODEL
    assert digest(model.read_bytes()) == MODEL_SHA256

    def images(case):
        width, height = case['frame_size']
        return [mp.Image(image_format=mp.ImageFormat.SRGB,
                         data=np.frombuffer(rgb, dtype=np.uint8).reshape(
                             height, width, 3).copy())
                for rgb in scenario.frame_images(case)]

    mask_types = {'none': api.MaskTrackerMaskType.NONE,
                  'objectMasks': api.MaskTrackerMaskType.OBJECT_MASKS,
                  'categoryMask': api.MaskTrackerMaskType.CATEGORY_MASK}

    def points(values):
        return [keypoint_module.NormalizedKeypoint(x=x, y=y) for x, y in values]

    def object_selection(step):
        box = step['box']
        return api.ObjectSelection(
            positive_points=points(step['positive']),
            negative_points=points(step['negative']),
            box=None if box is None else rect_module.RectF(
                left=box['left'], top=box['top'], right=box['right'], bottom=box['bottom']))

    def stroke_selection(step):
        return api.StrokeSelection(
            positive_strokes=[api.Stroke(points=points(s)) for s in step['positive_strokes']],
            negative_strokes=[api.Stroke(points=points(s)) for s in step['negative_strokes']])

    def rgba(image):
        pixels = np.ascontiguousarray(image.numpy_view())
        assert pixels.dtype == np.uint8 and pixels.ndim == 3 and pixels.shape[2] == 4, (
            pixels.dtype, pixels.shape)
        return pixels

    def track(tracker, case, frames, step):
        width, height = case['frame_size']
        result = tracker.track_for_video(frames[step['frame']], step['timestamp'])
        per_object = case['mask_type'] == 'objectMasks'
        if per_object:
            assert len(result.masks) == len(result.objects)
        elif case['mask_type'] == 'none':
            assert len(result.masks) == 0
        objects = []
        for index, tracked in enumerate(result.objects):
            mask = None
            if per_object:
                pixels = rgba(result.masks[index])
                # Google documents the red channel as the mask; the fixture
                # keeps only that, after checking the image is what the
                # header says: opaque, gray, 0 or 255.
                red = pixels[:, :, 0]
                assert (pixels[:, :, 1] == red).all() and (pixels[:, :, 2] == red).all()
                assert (pixels[:, :, 3] == 255).all() and np.isin(red, (0, 255)).all()
                mask = {'width': int(pixels.shape[1]), 'height': int(pixels.shape[0]),
                        'foreground': int((red == 255).sum()),
                        **scenario.packed(red.tobytes())}
            box = tracked.bounding_box
            objects.append({
                'id': int(tracked.id), 'score': float(tracked.score),
                'iou_prediction': float(tracked.iou_prediction),
                'bounding_box': {'left': float(box.left), 'top': float(box.top),
                                 'right': float(box.right), 'bottom': float(box.bottom)},
                'mask': mask})
        category = None
        if case['mask_type'] == 'categoryMask' and result.masks:
            assert len(result.masks) == 1
            pixels = rgba(result.masks[0])
            category = {'width': int(pixels.shape[1]), 'height': int(pixels.shape[0]),
                        **scenario.packed(pixels.tobytes())}
        return {'timestamp': int(result.timestamp_ms), 'width': width, 'height': height,
                'objects': objects, 'category_mask': category}

    def run_case(case):
        # Google's Python defaults to VIDEO mode, the only one the package
        # uses.
        options = api.MaskTrackerOptions(
            base_options=mp.tasks.BaseOptions(
                model_asset_path=str(model), delegate=mp.tasks.BaseOptions.Delegate.CPU),
            mask_type=mask_types[case['mask_type']],
            mask_colors=[tuple(color) for color in case['mask_colors']],
            enable_roi_tracking=case['enable_roi_tracking'])
        tracker = api.MaskTracker.create_from_options(options)
        frames = images(case)
        steps = []
        try:
            for step in case['steps']:
                step = dict(step)
                call = step['call']
                if call == 'addObject':
                    tracker.add_object(step['id'], object_selection(step))
                elif call == 'updateObject':
                    tracker.update_object(step['id'], object_selection(step))
                elif call == 'addObjectFromStrokes':
                    tracker.add_object_from_strokes(step['id'], stroke_selection(step))
                elif call == 'updateObjectFromStrokes':
                    tracker.update_object_from_strokes(step['id'], stroke_selection(step))
                elif call == 'removeObject':
                    tracker.remove_object(step['id'])
                elif call == 'reset':
                    tracker.reset()
                elif call == 'supportsStrokes':
                    step['supported'] = bool(tracker.supports_strokes())
                elif call == 'track':
                    step['result'] = track(tracker, case, frames, step)
                else:
                    raise ValueError(call)
                steps.append(step)
                print(case['name'], call, flush=True)
        finally:
            tracker.close()
        return {**case, 'steps': steps}

    cases = [run_case(case) for case in scenario.CASES]
    scenario.check(cases)
    report = {
        'source': "Google's Python API (mediapipe.tasks.python.vision.mask_tracker)",
        'runtime': 'mediapipe==' + runtime['version'],
        'library_sha256': runtime['library_sha256'],
        'model': scenario.MODEL,
        'model_sha256': MODEL_SHA256,
        'delegate': 'CPU',
        'host': {'target': host_target(), 'cpu': cpu_model()},
        'frames': scenario.frames_report(),
        'cases': cases,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(reference_json(report) + '\n')
    print(f'Wrote {args.output}')


if __name__ == '__main__':
    main()
