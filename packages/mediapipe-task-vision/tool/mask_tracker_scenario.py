"""The Mask Tracker reference scenario: a synthetic clip and the calls made on
it, shared by the two reference generators so that both record the same thing.

generate_mask_tracker_reference.py runs it through Google's Python API and
generate_mask_tracker_c_api_reference.py through Google's C API;
test/mask_tracker_test.dart makes the same frames and the same calls and
compares every value. Standard library only.

The clip is 256 x 192 RGB, made with integer arithmetic so every language
builds the same bytes: a textured background, a red disc that moves 6 pixels
right a frame, a cyan square that moves 4 pixels down a frame and a yellow
rectangle that stays put.
"""
import base64
import gzip
import hashlib

WIDTH, HEIGHT, FRAMES = 256, 192, 6
MODEL = 'edgetam_S512_m2_fp16.task'


def frame(index, width=WIDTH, height=HEIGHT):
    """Frame `index` of the clip as RGB bytes: the whole frame, or its top
    left `width` by `height` pixels."""
    pixels = bytearray(width * height * 3)
    disc_x, square_top = 70 + 6 * index, 100 + 4 * index
    for y in range(height):
        for x in range(width):
            dx, dy = x - disc_x, y - 80
            if dx * dx + dy * dy < 900:
                color = (230, 60, 40)
            elif 170 <= x < 220 and square_top <= y < square_top + 50:
                color = (30, 200, 240)
            elif 110 <= x < 150 and 130 <= y < 175:
                color = (240, 220, 40)
            else:
                color = (40 + (x * 3 + y) % 32, 60 + (x + y * 2) % 32,
                         80 + (x * 2 + y * 3) % 32)
            pixels[(y * width + x) * 3:(y * width + x) * 3 + 3] = bytes(color)
    return bytes(pixels)


def _track(index, timestamp):
    return {'call': 'track', 'frame': index, 'timestamp': timestamp}


# Each case is one tracker, created with the case's options, and the calls
# made on it in order, on frames of the case's `frame_size`. Coordinates are
# normalized to the frame. The generators add what Google answered: `result`
# to each track call and `supported` to supportsStrokes.
CASES = [
    {
        'name': 'object_masks',
        'mask_type': 'objectMasks',
        'mask_colors': [],
        'enable_roi_tracking': True,
        'frame_size': [WIDTH, HEIGHT],
        'steps': [
            {'call': 'supportsStrokes'},
            # The disc by a box that is not centered on it, so a box whose
            # edges were passed in another order selects something else.
            {'call': 'addObject', 'id': 1, 'positive': [], 'negative': [],
             'box': {'left': 0.14, 'top': 0.24, 'right': 0.42, 'bottom': 0.60}},
            # The square by a point on it and a point on the background.
            {'call': 'addObject', 'id': 2, 'positive': [[0.76, 0.65]],
             'negative': [[0.9, 0.1]], 'box': None},
            _track(0, 0), _track(1, 33), _track(2, 66), _track(3, 100),
            # Object 2 moves to the yellow rectangle; object 1 stops.
            {'call': 'updateObject', 'id': 2, 'positive': [[0.51, 0.8]],
             'negative': [], 'box': None},
            {'call': 'removeObject', 'id': 1},
            _track(4, 133),
            # The square again, by a stroke down its middle.
            {'call': 'addObjectFromStrokes', 'id': 5,
             'positive_strokes': [[[0.76, 0.66], [0.76, 0.72], [0.76, 0.78]]],
             'negative_strokes': []},
            _track(5, 166),
            # A new clip: the timestamps start again, with one new object.
            {'call': 'reset'},
            {'call': 'addObject', 'id': 9, 'positive': [[0.27, 0.42]],
             'negative': [], 'box': None},
            _track(0, 0),
            # The disc's object moves to the yellow rectangle by a stroke.
            {'call': 'updateObjectFromStrokes', 'id': 9,
             'positive_strokes': [[[0.47, 0.8], [0.55, 0.8]]],
             'negative_strokes': [[[0.9, 0.1]]]},
            _track(1, 40),
        ],
    },
    {
        'name': 'category_mask_colors',
        'mask_type': 'categoryMask',
        'mask_colors': [[1.0, 0.5, 0.0, 1.0], [0.0, 0.25, 1.0, 0.5]],
        'enable_roi_tracking': True,
        'frame_size': [WIDTH, HEIGHT],
        'steps': [
            # No object yet: Google returns no mask.
            _track(0, 0),
            {'call': 'addObject', 'id': 3, 'positive': [[0.27, 0.42]],
             'negative': [], 'box': None},
            {'call': 'addObject', 'id': 4, 'positive': [[0.76, 0.65]],
             'negative': [], 'box': None},
            _track(1, 33), _track(2, 66),
        ],
    },
    {
        'name': 'category_mask_palette',
        'mask_type': 'categoryMask',
        'mask_colors': [],
        'enable_roi_tracking': True,
        'frame_size': [WIDTH, HEIGHT],
        'steps': [
            {'call': 'addObject', 'id': 3, 'positive': [[0.27, 0.42]],
             'negative': [], 'box': None},
            {'call': 'addObject', 'id': 4, 'positive': [[0.76, 0.65]],
             'negative': [], 'box': None},
            _track(0, 0),
        ],
    },
    {
        'name': 'no_masks_no_roi_tracking',
        'mask_type': 'none',
        'mask_colors': [],
        'enable_roi_tracking': False,
        'frame_size': [WIDTH, HEIGHT],
        'steps': [
            {'call': 'addObject', 'id': 1, 'positive': [], 'negative': [],
             'box': {'left': 0.14, 'top': 0.24, 'right': 0.42, 'bottom': 0.60}},
            _track(0, 0), _track(1, 33),
        ],
    },
    {
        # A frame whose rows are not a multiple of any alignment: the clip's
        # top left 251 by 189 pixels, so Google pads the rows of its images.
        'name': 'odd_frame_size',
        'mask_type': 'objectMasks',
        'mask_colors': [],
        'enable_roi_tracking': True,
        'frame_size': [251, 189],
        'steps': [
            {'call': 'addObject', 'id': 1, 'positive': [[0.28, 0.42]],
             'negative': [], 'box': None},
            {'call': 'addObject', 'id': 2, 'positive': [[0.52, 0.8]],
             'negative': [], 'box': None},
            _track(0, 0), _track(1, 33),
        ],
    },
]


def packed(data):
    """`data` as the fixture stores a mask: its SHA-256 and the bytes
    themselves, gzip-compressed and base64-encoded."""
    return {'sha256': hashlib.sha256(data).hexdigest(),
            'gzip_base64': base64.b64encode(gzip.compress(data, mtime=0)).decode('ascii')}


def frames_report():
    """The clip as the fixture records it: its size and each frame's digest,
    which the Dart test checks its own frames against."""
    return {'width': WIDTH, 'height': HEIGHT,
            'sha256': [hashlib.sha256(frame(i)).hexdigest() for i in range(FRAMES)]}


def frame_images(case):
    """Every frame of the clip at `case`'s frame size."""
    width, height = case['frame_size']
    return [frame(index, width, height) for index in range(FRAMES)]


def mask_extent(mask):
    """The box around a packed object mask's pixels, normalized like
    Google's boxes, or None for an empty mask."""
    data = gzip.decompress(base64.b64decode(mask['gzip_base64']))
    width, height = mask['width'], mask['height']
    rows = [y for y in range(height) if any(data[y * width:(y + 1) * width])]
    columns = [x for x in range(width) if any(data[x::width])]
    if not rows:
        return None
    return {'left': columns[0] / width, 'top': rows[0] / height,
            'right': (columns[-1] + 1) / width, 'bottom': (rows[-1] + 1) / height}


def colors(mask):
    """The distinct RGBA colors of a packed category mask."""
    data = gzip.decompress(base64.b64decode(mask['gzip_base64']))
    return {tuple(data[i:i + 4]) for i in range(0, len(data), 4)}


def check(cases):
    """Fails unless the answers show that every kind of call took effect, so
    a wrapper that dropped or misread one could not still match them."""
    def results(name):
        case = next(c for c in cases if c['name'] == name)
        return [step['result'] for step in case['steps'] if step['call'] == 'track']

    def box(result, object_id):
        return next(o for o in result['objects'] if o['id'] == object_id)['bounding_box']

    first, second, third, fourth, updated, stroked, restarted, restroked = results(
        'object_masks')
    assert [o['id'] for o in first['objects']] == [1, 2], first
    # The disc moves 6 of 256 pixels right a frame and the square 4 of 192
    # down: the boxes follow.
    assert 0.05 < box(fourth, 1)['left'] - box(first, 1)['left'] < 0.09
    assert 0.04 < box(fourth, 2)['top'] - box(first, 2)['top'] < 0.085
    assert all(o['score'] > 0 for r in (first, second, third, fourth) for o in r['objects'])
    # After the update object 2 is the rectangle, left of the square, and
    # object 1 is gone.
    assert [o['id'] for o in updated['objects']] == [2], updated
    assert box(updated, 2)['right'] < 0.62 < box(fourth, 2)['left']
    # The stroke adds the square as object 5.
    assert [o['id'] for o in stroked['objects']] == [2, 5], stroked
    assert box(stroked, 5)['left'] > 0.62
    # After the reset only the new object is tracked, at timestamp 0 again.
    assert [o['id'] for o in restarted['objects']] == [9] and restarted['timestamp'] == 0
    assert box(restarted, 9)['right'] < 0.45
    assert box(restroked, 9)['top'] > 0.6, restroked
    empty, colored, _ = results('category_mask_colors')
    assert empty['objects'] == [] and empty['category_mask'] is None
    # The background is opaque black. The case's two colors, in the order the
    # objects were added, come out as 8-bit values rounded down; without
    # colors Google's palette starts with white and red.
    assert colors(colored['category_mask']) == {
        (0, 0, 0, 255), (255, 127, 0, 255), (0, 63, 255, 127)}
    assert colors(results('category_mask_palette')[0]['category_mask']) == {
        (0, 0, 0, 255), (255, 255, 255, 255), (255, 0, 0, 255)}
    assert all('mask' not in o or o['mask'] is None
               for r in results('no_masks_no_roi_tracking') for o in r['objects'])
    # Every mask is the size of its frame and covers what its box says,
    # within a pixel: a mask read with the wrong row length would not. The
    # largest difference seen was 0.37 pixels (Google's C API, Linux x64).
    for case in cases:
        width, height = case['frame_size']
        for result in results(case['name']):
            assert (result['width'], result['height']) == (width, height)
            for tracked in result['objects']:
                mask = tracked['mask']
                if mask is None:
                    continue
                assert (mask['width'], mask['height']) == (width, height)
                extent, reported = mask_extent(mask), tracked['bounding_box']
                assert extent is not None, tracked['id']
                for edge, size in (('left', width), ('top', height),
                                   ('right', width), ('bottom', height)):
                    assert abs(extent[edge] - reported[edge]) * size <= 1, (
                        case['name'], tracked['id'], edge, extent, reported)
    odd = results('odd_frame_size')
    assert [o['id'] for o in odd[0]['objects']] == [1, 2]
    assert all(o['score'] > 0 for r in odd for o in r['objects'])
