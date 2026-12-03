"""Face detection + 48x48 framing, matching the notebook's input contract."""

from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np

FACE_SIZE = 48

# Haar cascade ships with opencv-python(-headless).
_CASCADE_PATH = Path(cv2.data.haarcascades) / "haarcascade_frontalface_default.xml"
_cascade = cv2.CascadeClassifier(str(_CASCADE_PATH))


def _decode(image_bytes: bytes) -> np.ndarray | None:
    buf = np.frombuffer(image_bytes, dtype=np.uint8)
    return cv2.imdecode(buf, cv2.IMREAD_COLOR)


def crop_face(image_bytes: bytes) -> np.ndarray | None:
    """Return a 48x48 uint8 grayscale face, or None when nothing is found.

    The boxes are squared and padded a little (UTKFace crops include some
    margin around the face), which keeps the framing close to the training
    data.
    """
    color = _decode(image_bytes)
    if color is None:
        return None

    gray = cv2.cvtColor(color, cv2.COLOR_BGR2GRAY)
    # Downscale very large photos first: Haar is slow and the extra pixels
    # add nothing at 48x48.
    scale = 1.0
    if max(gray.shape) > 1024:
        scale = 1024 / max(gray.shape)
        gray_small = cv2.resize(
            gray, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA
        )
    else:
        gray_small = gray

    faces = _cascade.detectMultiScale(
        gray_small,
        scaleFactor=1.1,
        minNeighbors=5,
        minSize=(40, 40),
    )
    if len(faces) == 0:
        return None

    # Largest face wins.
    x, y, w, h = max(faces, key=lambda r: int(r[2]) * int(r[3]))
    x, y, w, h = [int(round(v / scale)) for v in (x, y, w, h)]

    # Square the box around the face centre, then pad by 10%.
    cx, cy = x + w / 2, y + h / 2
    side = max(w, h) * 1.1
    x0 = int(round(cx - side / 2))
    y0 = int(round(cy - side / 2))
    x1 = int(round(cx + side / 2))
    y1 = int(round(cy + side / 2))

    # Pad out-of-bounds with edge pixels so we never shift the face.
    pad_l, pad_t = max(0, -x0), max(0, -y0)
    pad_r, pad_b = max(0, x1 - gray.shape[1]), max(0, y1 - gray.shape[0])
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(gray.shape[1], x1), min(gray.shape[0], y1)
    crop = gray[y0:y1, x0:x1]
    if crop.size == 0:
        return None
    if pad_l or pad_t or pad_r or pad_b:
        crop = cv2.copyMakeBorder(
            crop, pad_t, pad_b, pad_l, pad_r, cv2.BORDER_REPLICATE
        )

    face = cv2.resize(crop, (FACE_SIZE, FACE_SIZE), interpolation=cv2.INTER_AREA)
    return face.astype(np.uint8)
