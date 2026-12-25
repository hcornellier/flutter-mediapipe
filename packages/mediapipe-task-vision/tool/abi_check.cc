// The C ABI sizes the vision bindings assume, checked against the vendored
// headers in mediapipe_core/native/include. `make test_vision` compiles it.
#include "components/containers/category.h"
#include "components/containers/keypoint.h"
#include "vision/core/image_processing_options.h"
#include "vision/face_detector/face_detector.h"
#include "vision/face_landmarker/face_landmarker.h"
#include "vision/interactive_segmenter/interactive_segmenter.h"
#include "vision/mask_tracker/mask_tracker.h"

static_assert(sizeof(MpStatus) == 4);
static_assert(sizeof(MpImageFormat) == 4);
static_assert(sizeof(MpRunningMode) == 4);
static_assert(sizeof(MpBaseOptions) == 144);
static_assert(sizeof(MpFaceDetectorOptions) == 176);
static_assert(sizeof(MpDetectionResult) == 16);
static_assert(sizeof(MpDetection) == 48);
static_assert(sizeof(MpCategory) == 24);
static_assert(sizeof(MpNormalizedKeypoint) == 24);
static_assert(sizeof(MpImageProcessingOptions) == 24);
static_assert(sizeof(MpFaceLandmarkerOptions) == 184);
static_assert(sizeof(MpFaceLandmarkerResult) == 48);
static_assert(sizeof(MpNormalizedLandmark) == 40);
static_assert(sizeof(MpNormalizedLandmarks) == 16);
static_assert(sizeof(MpMatrix) == 16);
static_assert(sizeof(MpBrushMode) == 4);
static_assert(sizeof(MpInteractiveSegmenterOptions) == 144);
static_assert(sizeof(MpStrokePoint) == 8);
static_assert(sizeof(MpStroke) == 24);
static_assert(sizeof(MpStrokes) == 16);
static_assert(sizeof(MpRectF) == 16);
static_assert(sizeof(MpMaskTrackerMaskType) == 4);
static_assert(sizeof(MpMaskTrackerMaskColor) == 16);
static_assert(sizeof(MpMaskTrackerTrackedObject) == 28);
static_assert(sizeof(MpMaskTrackerResult) == 72);
static_assert(sizeof(MpMaskTrackerObjectSelection) == 48);
static_assert(sizeof(MpMaskTrackerStroke) == 16);
static_assert(sizeof(MpMaskTrackerStrokeSelection) == 32);
static_assert(sizeof(MpMaskTrackerOptions) == 192);
