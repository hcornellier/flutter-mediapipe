// Multi-task probe for Google's prebuilt Linux vision library (1.3.0 headers).
// usage: probe_tasks <task> <model> <image> <delegate 1=cpu 2=gpu> <gpu_backend 0=default 1=opengl 2=opencl>
// Prints one RESULT line: task, status of create and of the first inference, and a short result summary.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "mediapipe_tasks_vision.h"
#include "core/mp_logging.h"

static void on_log(int severity, const char* message, void* user_data) {
  (void)user_data;
  if (severity >= 2) fprintf(stdout, "  [mp log sev=%d] %.300s\n", severity, message);
}
static double now_ms(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1000.0 + t.tv_nsec / 1e6;
}
static void base(struct MpBaseOptions* b, char** argv) {
  b->model_asset_path = argv[2];
  b->file_descriptor = -1;
  b->delegate = (enum MpDelegate)atoi(argv[4]);
  b->gpu_backend = (enum MpGpuBackend)atoi(argv[5]);
}
static const char* T;
static int fail(const char* step, MpStatus s, char* err) {
  char e[260] = "";
  if (err) {
    const char* p = strstr(err, "failed: ");
    snprintf(e, sizeof e, "%.250s", p ? p : err);
    for (char* c = e; *c; c++) if (*c == '\n') *c = ' ';
  }
  printf("RESULT task=%s step=%s status=%d FAIL %s\n", T, step, (int)s, e);
  return 10;
}
#define RUN(Type, Opts, Create, Infer, CloseRes, ResultT, SETUP, SUMMARY)                  \
  {                                                                                        \
    Opts o; memset(&o, 0, sizeof o); base(&o.base_options, argv);                          \
    SETUP;                                                                                 \
    Type h = NULL; double t0 = now_ms();                                                   \
    MpStatus s = Create(&o, &h, &err);                                                     \
    double tc = now_ms() - t0;                                                             \
    if (s != kMpOk) return fail("create", s, err);                                         \
    ResultT r; memset(&r, 0, sizeof r); t0 = now_ms();                                     \
    s = Infer(h, img, NULL, &r, &err);                                                     \
    double t1 = now_ms() - t0;                                                             \
    if (s != kMpOk) return fail("infer", s, err);                                          \
    char sum[200]; SUMMARY; CloseRes(&r);                                                  \
    t0 = now_ms(); int ok = 0;                                                             \
    for (int i = 0; i < 5; i++) { memset(&r, 0, sizeof r);                                 \
      if (Infer(h, img, NULL, &r, &err) == kMpOk) { ok++; CloseRes(&r); } }                \
    printf("RESULT task=%s status=0 OK create=%.0fms first=%.0fms next=%.0fms(x%d) %s\n",  \
           T, tc, t1, (now_ms() - t0) / 5, ok, sum);                                       \
    return 0;                                                                              \
  }

int main(int argc, char** argv) {
  if (argc < 6) return 2;
  setvbuf(stdout, NULL, _IOLBF, 0);
  MpSetLoggingCallback(on_log, NULL);
  T = argv[1];
  char* err = NULL;
  MpImagePtr img = NULL;
  MpStatus si = MpImageCreateFromFile(argv[3], &img, &err);
  if (si != kMpOk) return fail("image", si, err);

  if (!strcmp(T, "image_classifier"))
    RUN(MpImageClassifierPtr, struct MpImageClassifierOptions, MpImageClassifierCreate, MpImageClassifierClassifyImage,
        MpImageClassifierCloseResult, MpImageClassifierResult,
        (o.running_mode = MP_RUNNING_MODE_IMAGE, o.classifier_options.max_results = 1),
        snprintf(sum, sizeof sum, "top=%s %.3f", r.classifications_count && r.classifications[0].categories_count ? r.classifications[0].categories[0].category_name : "-",
                 r.classifications_count && r.classifications[0].categories_count ? r.classifications[0].categories[0].score : 0.f))
  if (!strcmp(T, "image_embedder"))
    RUN(MpImageEmbedderPtr, MpImageEmbedderOptions, MpImageEmbedderCreate, MpImageEmbedderEmbedImage,
        MpImageEmbedderCloseResult, MpImageEmbedderResult, (o.running_mode = MP_RUNNING_MODE_IMAGE),
        snprintf(sum, sizeof sum, "embeddings=%u dims=%u v0=%.4f v1=%.4f", r.embeddings_count, r.embeddings_count ? r.embeddings[0].values_count : 0,
                 r.embeddings_count && r.embeddings[0].float_embedding ? r.embeddings[0].float_embedding[0] : 0.f,
                 r.embeddings_count && r.embeddings[0].float_embedding ? r.embeddings[0].float_embedding[1] : 0.f))
  if (!strcmp(T, "face_detector"))
    RUN(MpFaceDetectorPtr, struct MpFaceDetectorOptions, MpFaceDetectorCreate, MpFaceDetectorDetectImage,
        MpFaceDetectorCloseResult, MpFaceDetectorResult, (o.running_mode = MP_RUNNING_MODE_IMAGE, o.min_detection_confidence = 0.5f, o.min_suppression_threshold = 0.3f),
        snprintf(sum, sizeof sum, "faces=%u score=%.3f", r.detections_count, r.detections_count && r.detections[0].categories_count ? r.detections[0].categories[0].score : 0.f))
  if (!strcmp(T, "object_detector"))
    RUN(MpObjectDetectorPtr, struct MpObjectDetectorOptions, MpObjectDetectorCreate, MpObjectDetectorDetectImage,
        MpObjectDetectorCloseResult, MpObjectDetectorResult, (o.running_mode = MP_RUNNING_MODE_IMAGE, o.max_results = 5, o.score_threshold = 0.3f),
        snprintf(sum, sizeof sum, "objects=%u top=%s %.3f", r.detections_count, r.detections_count && r.detections[0].categories_count ? r.detections[0].categories[0].category_name : "-",
                 r.detections_count && r.detections[0].categories_count ? r.detections[0].categories[0].score : 0.f))
  if (!strcmp(T, "image_segmenter"))
    RUN(MpImageSegmenterPtr, struct MpImageSegmenterOptions, MpImageSegmenterCreate, MpImageSegmenterSegmentImage,
        MpImageSegmenterCloseResult, MpImageSegmenterResult, (o.running_mode = MP_RUNNING_MODE_IMAGE, o.display_names_locale = "en", o.output_confidence_masks = true, o.output_category_mask = true),
        snprintf(sum, sizeof sum, "confidence_masks=%u category_mask=%u", r.confidence_masks_count, r.has_category_mask))
  if (!strcmp(T, "face_landmarker"))
    RUN(MpFaceLandmarkerPtr, struct MpFaceLandmarkerOptions, MpFaceLandmarkerCreate, MpFaceLandmarkerDetectImage,
        MpFaceLandmarkerCloseResult, MpFaceLandmarkerResult,
        (o.running_mode = MP_RUNNING_MODE_IMAGE, o.num_faces = 1, o.min_face_detection_confidence = 0.5f, o.min_face_presence_confidence = 0.5f, o.min_tracking_confidence = 0.5f),
        snprintf(sum, sizeof sum, "faces=%u landmarks=%u", r.face_landmarks_count, r.face_landmarks_count ? r.face_landmarks[0].landmarks_count : 0))
  if (!strcmp(T, "hand_landmarker"))
    RUN(MpHandLandmarkerPtr, MpHandLandmarkerOptions, MpHandLandmarkerCreate, MpHandLandmarkerDetectImage,
        MpHandLandmarkerCloseResult, MpHandLandmarkerResult,
        (o.running_mode = MP_RUNNING_MODE_IMAGE, o.num_hands = 2, o.min_hand_detection_confidence = 0.5f, o.min_hand_presence_confidence = 0.5f, o.min_tracking_confidence = 0.5f),
        snprintf(sum, sizeof sum, "hands=%u landmarks=%u", r.hand_landmarks_count, r.hand_landmarks_count ? r.hand_landmarks[0].landmarks_count : 0))
  if (!strcmp(T, "pose_landmarker"))
    RUN(MpPoseLandmarkerPtr, MpPoseLandmarkerOptions, MpPoseLandmarkerCreate, MpPoseLandmarkerDetectImage,
        MpPoseLandmarkerCloseResult, MpPoseLandmarkerResult,
        (o.running_mode = MP_RUNNING_MODE_IMAGE, o.num_poses = 1, o.min_pose_detection_confidence = 0.5f, o.min_pose_presence_confidence = 0.5f, o.min_tracking_confidence = 0.5f),
        snprintf(sum, sizeof sum, "poses=%u landmarks=%u", r.pose_landmarks_count, r.pose_landmarks_count ? r.pose_landmarks[0].landmarks_count : 0))
  if (!strcmp(T, "gesture_recognizer"))
    RUN(MpGestureRecognizerPtr, struct MpGestureRecognizerOptions, MpGestureRecognizerCreate, MpGestureRecognizerRecognizeImage,
        MpGestureRecognizerCloseResult, MpGestureRecognizerResult,
        (o.running_mode = MP_RUNNING_MODE_IMAGE, o.num_hands = 1, o.min_hand_detection_confidence = 0.5f, o.min_hand_presence_confidence = 0.5f, o.min_tracking_confidence = 0.5f,
         o.canned_gestures_classifier_options.max_results = -1, o.custom_gestures_classifier_options.max_results = -1),
        snprintf(sum, sizeof sum, "hands=%u gesture=%s", r.hand_landmarks_count,
                 r.gestures_count && r.gestures[0].categories_count ? r.gestures[0].categories[0].category_name : "-"))
  if (!strcmp(T, "holistic_landmarker"))
    RUN(MpHolisticLandmarkerPtr, struct MpHolisticLandmarkerOptions, MpHolisticLandmarkerCreate, MpHolisticLandmarkerDetectImage,
        MpHolisticLandmarkerCloseResult, MpHolisticLandmarkerResult,
        (o.running_mode = MP_RUNNING_MODE_IMAGE, o.min_face_detection_confidence = 0.5f, o.min_face_suppression_threshold = 0.3f, o.min_face_presence_confidence = 0.5f,
         o.min_hand_landmarks_confidence = 0.5f, o.min_pose_detection_confidence = 0.5f, o.min_pose_suppression_threshold = 0.3f, o.min_pose_presence_confidence = 0.5f),
        snprintf(sum, sizeof sum, "face=%u pose=%u left_hand=%u right_hand=%u", r.face_landmarks.landmarks_count, r.pose_landmarks.landmarks_count,
                 r.left_hand_landmarks.landmarks_count, r.right_hand_landmarks.landmarks_count))
  printf("RESULT task=%s unknown task\n", T);
  return 2;
}
