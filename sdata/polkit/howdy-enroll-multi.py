#!/usr/bin/env python3
"""Guided multi-angle Howdy face enrollment helper.

Captures 3 verified angles (center, slightly left, slightly right) using
dlib 5-point landmark yaw estimation so each step waits until the user
actually turns their head, then stores all 3 128-D face encodings inside a
single model entry in Howdy's user `.dat` file.

Intended to be installed root-owned (0755) at /usr/local/bin/howdy-enroll-multi.py
and invoked by /usr/local/bin/howdy-manager.

Emits unbuffered machine-readable progress lines on stdout:
  STEP:<center|left|right>
  HINT:<message>
  CAPTURED:<center|left|right>
  DONE:<model_id>
  ERR:<message>
"""

import configparser
import json
import os
import sys
import tempfile
import time

HOWDY_LIB = "/usr/lib/howdy"
if HOWDY_LIB not in sys.path:
    sys.path.insert(0, HOWDY_LIB)

STEPS = [
    ("center", 150),
    ("left", 180),
    ("right", 180),
]

CENTER_MAX_YAW = 0.14
TURN_MIN_DELTA = 0.14


def emit(line: str) -> None:
    print(line, flush=True)


def fail(msg: str) -> None:
    emit(f"ERR:{msg}")
    sys.exit(1)


def compute_yaw_ratio(landmarks) -> float | None:
    """Estimate normalized horizontal head yaw from dlib's 5-point landmarks.

    Positive values mean the nose shifted right in the image (user turned left
    on a standard unmirrored webcam); negative values mean the user turned right.
    """
    eye_a_x = (landmarks.part(0).x + landmarks.part(1).x) / 2.0
    eye_b_x = (landmarks.part(2).x + landmarks.part(3).x) / 2.0
    eye_span = abs(eye_b_x - eye_a_x)
    if eye_span < 10.0:
        return None
    eye_mid_x = (eye_a_x + eye_b_x) / 2.0
    nose_x = float(landmarks.part(4).x)
    return (nose_x - eye_mid_x) / eye_span


def main() -> None:
    if len(sys.argv) < 2 or not sys.argv[1].strip():
        fail("Missing target username")
    user = sys.argv[1].strip()

    try:
        import dlib
        import numpy as np
        import paths_factory
        from recorders.video_capture import VideoCapture
        from rotation import rotate_frame
    except ImportError as err:
        fail(f"Failed to import Howdy modules: {err}")

    # OpenCV must be imported after dlib (same as /usr/lib/howdy/cli/add.py)
    import cv2

    if not os.path.isfile(paths_factory.shape_predictor_5_face_landmarks_path()):
        fail("Howdy dlib data files are missing")

    config = configparser.ConfigParser()
    config.read(paths_factory.config_file_path())

    use_cnn = config.getboolean("core", "use_cnn", fallback=False)
    if use_cnn:
        face_detector = dlib.cnn_face_detection_model_v1(paths_factory.mmod_human_face_detector_path())
    else:
        face_detector = dlib.get_frontal_face_detector()

    pose_predictor = dlib.shape_predictor(paths_factory.shape_predictor_5_face_landmarks_path())
    face_encoder = dlib.face_recognition_model_v1(paths_factory.dlib_face_recognition_resnet_model_v1_path())

    models_dir = str(paths_factory.user_models_dir_path())
    os.makedirs(models_dir, exist_ok=True)
    enc_file = paths_factory.user_model_path(user)

    try:
        with open(enc_file, "r", encoding="utf-8") as f:
            encodings = json.load(f)
        if not isinstance(encodings, list):
            encodings = []
    except FileNotFoundError:
        encodings = []
    except Exception as err:
        fail(f"Could not read existing models: {err}")

    next_id = (int(encodings[-1]["id"]) + 1) if encodings else 0
    dark_threshold = config.getfloat("video", "dark_threshold", fallback=60)
    exposure = config.getint("video", "exposure", fallback=-1)
    rotate = config.getint("video", "rotate", fallback=0)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))

    video_capture = VideoCapture(config)
    captured_vectors = []
    center_yaw = 0.0

    try:
        for step_idx, (step_name, max_frames) in enumerate(STEPS):
            emit(f"STEP:{step_name}")
            # Brief settle pause; actual capture waits for the real head angle
            time.sleep(0.45 if step_idx > 0 else 0.55)
            for _ in range(3):
                try:
                    video_capture.read_frame()
                except Exception:
                    pass

            frames = 0
            valid_frames = 0
            dark_tries = 0
            multi_face_seen = False
            wrong_angle_seen = False
            found_vec = None
            last_hint_at = 0.0

            while frames < max_frames:
                frames += 1
                if exposure != -1:
                    video_capture.internal.set(cv2.CAP_PROP_AUTO_EXPOSURE, 1.0)
                    video_capture.internal.set(cv2.CAP_PROP_EXPOSURE, float(exposure))

                frame, _gs = video_capture.read_frame()
                frame = rotate_frame(frame, rotate, frames)
                gsframe = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
                gsframe = clahe.apply(gsframe)

                hist = cv2.calcHist([gsframe], [0], None, [8], [0, 256])
                hist_total = np.sum(hist)
                darkness = (hist[0] / hist_total * 100) if hist_total > 0 else 100
                if hist_total == 0 or darkness == 100:
                    continue

                valid_frames += 1
                if darkness > dark_threshold:
                    dark_tries += 1
                    continue

                face_locations = face_detector(gsframe, 1)
                if not face_locations:
                    now = time.monotonic()
                    if now - last_hint_at > 1.2:
                        emit("HINT:Keep your face visible to the camera")
                        last_hint_at = now
                    continue
                if len(face_locations) > 1:
                    multi_face_seen = True
                    continue

                face_location = face_locations[0].rect if use_cnn else face_locations[0]
                landmarks = pose_predictor(frame, face_location)
                yaw = compute_yaw_ratio(landmarks)
                if yaw is None:
                    continue

                now = time.monotonic()
                if step_name == "center":
                    if abs(yaw) > CENTER_MAX_YAW:
                        wrong_angle_seen = True
                        if now - last_hint_at > 0.7:
                            emit("HINT:Look straight at the camera")
                            last_hint_at = now
                        continue
                    center_yaw = yaw
                elif step_name == "left":
                    delta = yaw - center_yaw
                    if delta < TURN_MIN_DELTA:
                        wrong_angle_seen = True
                        if now - last_hint_at > 0.7:
                            emit("HINT:Turn slightly more to your left...")
                            last_hint_at = now
                        continue
                elif step_name == "right":
                    delta = yaw - center_yaw
                    if delta > -TURN_MIN_DELTA:
                        wrong_angle_seen = True
                        if now - last_hint_at > 0.7:
                            emit("HINT:Turn slightly more to your right...")
                            last_hint_at = now
                        continue

                vec = np.array(face_encoder.compute_face_descriptor(frame, landmarks, 1))
                found_vec = vec.tolist()
                break

            if found_vec is None:
                if valid_frames == 0:
                    fail("Camera saw only black frames")
                if valid_frames == dark_tries:
                    fail(f"Too dark during '{step_name}' scan")
                if multi_face_seen:
                    fail("Multiple faces detected, please scan alone")
                if wrong_angle_seen:
                    fail(f"Timed out waiting for '{step_name}' head angle")
                fail(f"Could not detect face during '{step_name}' scan (try a smaller turn)")

            captured_vectors.append(found_vec)
            emit(f"CAPTURED:{step_name}")
    finally:
        try:
            video_capture.release()
        except Exception:
            pass

    insert_model = {
        "time": int(time.time()),
        "label": f"Face #{next_id}",
        "id": next_id,
        "data": captured_vectors,
    }
    encodings.append(insert_model)

    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=models_dir, prefix=".model-", suffix=".tmp", delete=False
        ) as tmp:
            tmp_path = tmp.name
            json.dump(encodings, tmp)
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, enc_file)
    except Exception as err:
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        fail(f"Failed to save face model: {err}")

    emit(f"DONE:{next_id}")


if __name__ == "__main__":
    main()
