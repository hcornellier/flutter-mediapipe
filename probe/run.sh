#!/bin/bash
# Download Google's prebuilt vision library and headers for $ARCH, build the probe, and run every task on CPU and GPU.
set -u
B=https://storage.googleapis.com/mediapipe-assets
P=prebuilts/mediapipe_tasks_c/${VERSION:-1.3.0}
ARCH=${ARCH:-linux_x86_64}
mkdir -p work/include work/lib work/data work/logs && cd work || exit 1

python3 - "$P" <<'EOF' || exit 1
import json, os, sys, urllib.parse, urllib.request
prefix = sys.argv[1] + '/vision/include/'
url = 'https://storage.googleapis.com/storage/v1/b/mediapipe-assets/o?' + urllib.parse.urlencode(
    {'prefix': prefix, 'maxResults': '1000', 'fields': 'items(name)'})
for i in json.load(urllib.request.urlopen(url, timeout=60))['items']:
    dst = os.path.join('include', i['name'][len(prefix):])
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    urllib.request.urlretrieve('https://storage.googleapis.com/mediapipe-assets/' + urllib.parse.quote(i['name']), dst)
EOF
curl -sSf -o lib/libmediapipe_tasks_vision.so $B/$P/vision/$ARCH/libmediapipe_tasks_vision.so || exit 1
echo "arch: $ARCH ($(uname -m))"
echo "library: sha256 $(sha256sum lib/libmediapipe_tasks_vision.so | cut -c1-16), $(stat -c %s lib/libmediapipe_tasks_vision.so) bytes"
echo "uploaded: $(curl -sS "https://storage.googleapis.com/storage/v1/b/mediapipe-assets/o/$(python3 -c "import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1], safe=''))" "$P/vision/$ARCH/libmediapipe_tasks_vision.so")?fields=updated" | tr -d ' \n{}')"
grep "Source revision" include/mediapipe_tasks_vision.h

TASKS="image_classifier|mobilenet_v2_1.0_224.tflite|burger.jpg
image_embedder|mobilenet_v3_small_100_224_embedder.tflite|burger.jpg
face_detector|face_detection_short_range_with_metadata.tflite|portrait.jpg
object_detector|coco_ssd_mobilenet_v1_1.0_quant_2018_06_29.tflite|cats_and_dogs.jpg
object_detector_float|efficientdet_lite0_fp16_no_nms.tflite|cats_and_dogs.jpg
image_segmenter|deeplabv3.tflite|cat.jpg
image_segmenter_selfie|selfie_segmentation.tflite|portrait.jpg
face_landmarker|face_landmarker_v2.task|portrait.jpg
hand_landmarker|hand_landmarker.task|left_hands.jpg
pose_landmarker|pose_landmarker.task|pose.jpg
gesture_recognizer|gesture_recognizer.task|fist.jpg
holistic_landmarker|holistic_landmarker.task|male_full_height_hands.jpg"
for f in $(echo "$TASKS" | cut -d'|' -f2,3 | tr '|' '\n' | sort -u); do curl -sSf -o data/$f $B/$f || echo "download failed: $f"; done

gcc -O1 -w -o probe_tasks ../probe/probe_tasks.c -I include -L lib -lmediapipe_tasks_vision -Wl,-rpath,'$ORIGIN/lib' || exit 1
echo "GL renderer override: ${force_gl_renderer:-none}; EGL_PLATFORM=${EGL_PLATFORM:-unset}"
echo
fails=0
while IFS='|' read -r name model image; do
  task=${name%_float}; task=${task%_selfie}
  for cfg in "1 cpu" "2 gpu"; do
    set -- $cfg
    out=logs/${name}_$2.txt
    timeout 900 ./probe_tasks $task data/$model data/$image $1 0 > $out 2>&1 < /dev/null
    rc=$?
    line=$(grep -m1 "^RESULT" $out | sed -E "s/^RESULT task=[a-z_]+ //" | sed -E 's/for node "[^"]*"/for node <inference>/' | cut -c1-200)
    [ -n "$line" ] || line="NO RESULT (exit $rc: $(grep -vE '^\s*$|^INFO' $out | tail -1 | cut -c1-150))"
    path=""
    if [ "$2" = gpu ]; then
      grep -q "Using OpenGL instead" $out && path=" [LiteRT OpenGL]"
      grep -q "GPU emulation detected" $out && path="$path [emulation refused]"
      grep -q "Unable to initialize EGL" $out && path="$path [EGL init failed]"
    fi
    printf '%-24s %-3s %s%s\n' "$name" "$2" "$line" "$path"
    case "$line" in *"status=0 OK"*) ;; *) [ "$2" = gpu ] && fails=$((fails + 1));; esac
  done
done <<< "$TASKS"
echo
echo "GPU runs that did not pass: $fails of 12"
