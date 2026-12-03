"""Face detection + 48x48 framing, matching the notebook's input contract.

Classical CV only: Haar cascades (Viola-Jones), no deep learning.

A single frontal cascade is loose — it happily "finds" faces in logos, anime
and cat photos. Two cheap checks cut that down:

1. **Consensus between two cascades**: `frontalface_alt2` and
   `frontalface_alt` must both see a box in the same place (IoU > 0.3).
   A false positive rarely fools both, while a real face passes easily.
2. **Eye verification**: a frontal face has visible eyes in the upper half.
   If the eye cascade finds none, the box is rejected.

Profile faces get their own cascade, but they still need at least one eye.
The crop is then squared with a 10% margin, like UTKFace's framing.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np

FACE_SIZE = 48

_DATA = Path(cv2.data.haarcascades)


def _load(name: str) -> cv2.CascadeClassifier:
    cascade = cv2.CascadeClassifier(str(_DATA / name))
    if cascade.empty():
        raise RuntimeError(f"Could not load Haar cascade: {name}")
    return cascade


_FRONTAL_A = _load("haarcascade_frontalface_alt2.xml")
_FRONTAL_B = _load("haarcascade_frontalface_alt.xml")
_PROFILE = _load("haarcascade_profileface.xml")
_EYES = [
    _load("haarcascade_eye.xml"),
    _load("haarcascade_eye_tree_eyeglasses.xml"),
]

_MIN_FACE = 48
_DETECT_KW = dict(scaleFactor=1.1, minNeighbors=6, minSize=(_MIN_FACE, _MIN_FACE))


@dataclass(frozen=True)
class FaceBox:
    x: int
    y: int
    w: int
    h: int
    eyes: int
    frontal: bool

    @property
    def area(self) -> int:
        return self.w * self.h


def _iou(a: tuple[int, int, int, int], b: tuple[int, int, int, int]) -> float:
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    x0, y0 = max(ax, bx), max(ay, by)
    x1, y1 = min(ax + aw, bx + bw), min(ay + ah, by + bh)
    if x1 <= x0 or y1 <= y0:
        return 0.0
    inter = (x1 - x0) * (y1 - y0)
    union = aw * ah + bw * bh - inter
    return inter / union if union else 0.0


def _count_eyes(gray: np.ndarray, x: int, y: int, w: int, h: int) -> int:
    """Eyes found in the upper 60% of the box.

    Small faces are upscaled first: the eye cascade was trained on faces of a
    certain pixel size and misses eyes on a 70px face without the boost.
    """
    x, y = max(0, x), max(0, y)
    roi = gray[y : y + int(h * 0.6), x : x + w]
    if roi.size == 0:
        return 0

    up = 1.0
    if w < 160:
        up = min(3.0, 160 / max(w, 1))
        roi = cv2.resize(roi, None, fx=up, fy=up, interpolation=cv2.INTER_CUBIC)

    min_eye = max(9, int(w * 0.10 * up))
    found = 0
    for cascade in _EYES:
        eyes = cascade.detectMultiScale(
            roi,
            scaleFactor=1.08,
            minNeighbors=3,
            minSize=(min_eye, min_eye),
            maxSize=(int(w * 0.55 * up), int(h * 0.55 * up)),
        )
        found = max(found, len(eyes))
        if found >= 2:
            break
    return found


def _prepare(gray: np.ndarray) -> tuple[np.ndarray, float]:
    """Downscale huge photos and boost local contrast."""
    scale = 1.0
    if max(gray.shape) > 1024:
        scale = 1024 / max(gray.shape)
        gray = cv2.resize(gray, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
    work = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8)).apply(gray)
    return work, scale


def detect(gray: np.ndarray) -> FaceBox | None:
    """Best face in a grayscale image, or None."""
    if gray.ndim != 2:
        gray = cv2.cvtColor(gray, cv2.COLOR_BGR2GRAY)

    work, scale = _prepare(gray)

    boxes_a = [tuple(int(v) for v in b) for b in _FRONTAL_A.detectMultiScale(work, **_DETECT_KW)]
    boxes_b = [tuple(int(v) for v in b) for b in _FRONTAL_B.detectMultiScale(work, **_DETECT_KW)]

    candidates: list[FaceBox] = [
        FaceBox(x, y, w, h, _count_eyes(work, x, y, w, h), True)
        for (x, y, w, h) in boxes_a
        if any(_iou((x, y, w, h), other) > 0.3 for other in boxes_b)
    ]

    if not candidates:
        for (x, y, w, h) in _PROFILE.detectMultiScale(work, **_DETECT_KW):
            x, y, w, h = int(x), int(y), int(w), int(h)
            candidates.append(FaceBox(x, y, w, h, _count_eyes(work, x, y, w, h), False))

    # Require at least one visible eye. This is what rejects logos and art.
    verified = [c for c in candidates if c.eyes > 0]
    if not verified:
        return None

    best = max(verified, key=lambda c: (c.eyes, c.area))

    if scale != 1.0:
        best = FaceBox(
            int(round(best.x / scale)),
            int(round(best.y / scale)),
            int(round(best.w / scale)),
            int(round(best.h / scale)),
            best.eyes,
            best.frontal,
        )
    return best


def crop_face(image_bytes: bytes) -> np.ndarray | None:
    """Return a 48x48 uint8 grayscale face, or None when nothing is found."""
    faces = crop_faces(image_bytes)
    return faces[0] if faces else None


def crop_faces(
    image_bytes: bytes,
    pads: tuple[float, ...] = (1.0, 1.1, 1.2),
) -> list[np.ndarray]:
    """Several 48x48 framings of the same face, tightest first.

    Averaging predictions over these margins removes most of the model's
    sensitivity to how the face happens to be cropped.
    """
    buf = np.frombuffer(image_bytes, dtype=np.uint8)
    color = cv2.imdecode(buf, cv2.IMREAD_COLOR)
    if color is None:
        return []
    gray = cv2.cvtColor(color, cv2.COLOR_BGR2GRAY)

    box = detect(gray)
    if box is None:
        return []

    out: list[np.ndarray] = []
    for pad in pads:
        face = _crop_with_pad(gray, box, pad)
        if face is not None:
            out.append(face)
    return out


def _crop_with_pad(gray: np.ndarray, box: FaceBox, pad: float) -> np.ndarray | None:
    """Square the box around its centre, pad, then resize to 48x48."""
    cx, cy = box.x + box.w / 2, box.y + box.h / 2
    side = max(box.w, box.h) * pad
    x0 = int(round(cx - side / 2))
    y0 = int(round(cy - side / 2))
    x1 = int(round(cx + side / 2))
    y1 = int(round(cy + side / 2))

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
