"""Inference for the v3 model bundle (`face_model_v3.joblib`).

Everything here is transcribed from `age_gender_v3.ipynb`. v3 is not a drop-in
replacement for v2: it needs dlib landmarks, eye alignment, BIF features and a
per-block PCA, so the whole scoring path lives here instead of `pipeline.py`.

Still classical ML only: dlib's ERT landmark predictor, HOG/LBP/Gabor/BIF
hand-crafted features, SVM / LDA / LightGBM, and a stacking meta-learner.
"""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any

import cv2
import dlib
import joblib
import numpy as np
from scipy.signal import fftconvolve
from skimage.exposure import equalize_adapthist
from skimage.feature import hog, local_binary_pattern
from skimage.filters import gabor_kernel
from skimage.transform import resize

FACE_SIZE = 48

GENDER_NAMES = {0: "Male", 1: "Female"}  # UTKFace encoding

# --- feature definitions (verbatim from the notebook) -----------------------

GABOR_KERNELS = [
    gabor_kernel(frequency=f, theta=t)
    for f in (0.08, 0.15, 0.25)
    for t in np.arange(4) * np.pi / 4
]

BIF_BANDS = [(0.25, 0.21), (0.17, 0.14), (0.12, 0.10), (0.085, 0.07)]
BIF_KERNELS = [
    [
        (gabor_kernel(f1, theta=t), gabor_kernel(f2, theta=t))
        for t in np.arange(8) * np.pi / 8
    ]
    for f1, f2 in BIF_BANDS
]

GEO_IDX = [0, 4, 8, 12, 16, 17, 21, 22, 26, 27, 30, 31, 35, 36, 39, 42, 45, 48, 51, 54, 57]
GEO_IU = np.triu_indices(len(GEO_IDX), 1)

LM_UPSCALE = 192  # the predictor works best near the resolution it was trained on


def _grid_hist(codes: np.ndarray, n_bins: int, grid: int) -> np.ndarray:
    step = codes.shape[0] // grid
    feats = []
    for r in range(grid):
        for c in range(grid):
            patch = codes[r * step : (r + 1) * step, c * step : (c + 1) * step]
            h, _ = np.histogram(patch, bins=n_bins, range=(0, n_bins))
            feats.append(h / max(h.sum(), 1))
    return np.sqrt(np.concatenate(feats))  # Hellinger normalization


def _grid_blocks(resp: np.ndarray, grid: int) -> np.ndarray:
    step = resp.shape[0] // grid
    b = resp[: grid * step, : grid * step].reshape(grid, step, grid, step).swapaxes(1, 2)
    return b.reshape(grid * grid, -1)


def _gabor_mag(img: np.ndarray, k: np.ndarray) -> np.ndarray:
    return np.abs(fftconvolve(img, k, mode="same"))


def _bif(img: np.ndarray, grid: int = 6) -> np.ndarray:
    out = []
    for band in BIF_KERNELS:
        for k1, k2 in band:
            c1 = _grid_blocks(np.maximum(_gabor_mag(img, k1), _gabor_mag(img, k2)), grid)
            out += [c1.max(1), c1.std(1)]
    return np.concatenate(out)  # 4 x 8 x 36 x 2 = 2304


def feature_blocks(img_uint8: np.ndarray) -> dict[str, np.ndarray]:
    img = equalize_adapthist(img_uint8, clip_limit=0.02)  # float [0,1], CLAHE
    img8 = (img * 255).astype(np.uint8)
    hog_kw = dict(
        cells_per_block=(2, 2),
        block_norm="L2-Hys",
        transform_sqrt=True,
        feature_vector=True,
    )

    gab = []
    for k in GABOR_KERNELS:
        b = _grid_blocks(_gabor_mag(img, k), 4)
        gab += [b.mean(1), b.std(1)]

    return {
        "hog6": hog(img, orientations=9, pixels_per_cell=(6, 6), **hog_kw),
        "hog8": hog(img, orientations=12, pixels_per_cell=(8, 8), **hog_kw),
        "hog12": hog(img, orientations=9, pixels_per_cell=(12, 12), **hog_kw),
        "lbp1": _grid_hist(local_binary_pattern(img8, P=8, R=1, method="uniform"), 10, grid=6),
        "lbp2": _grid_hist(local_binary_pattern(img8, P=16, R=2, method="uniform"), 18, grid=4),
        "gabor": np.concatenate(gab),
        "pix": resize(img, (24, 24), anti_aliasing=True).ravel(),
        "bif": _bif(img),
    }


def extract_features(img_uint8: np.ndarray) -> np.ndarray:
    """7200-dim image features (image blocks only, no `geo`)."""
    return np.concatenate(list(feature_blocks(img_uint8).values())).astype(np.float32)


def eye_centers(pts: np.ndarray) -> np.ndarray:
    return np.float32([pts[36:42].mean(0), pts[42:48].mean(0)])


def geo(pts: np.ndarray) -> np.ndarray:
    """210 landmark distance ratios, normalised by the inter-ocular distance."""
    iod = max(float(np.linalg.norm(pts[36:42].mean(0) - pts[42:48].mean(0))), 1e-3)
    p = pts[GEO_IDX]
    d = np.linalg.norm(p[:, None] - p[None], axis=-1)
    return (d[GEO_IU] / iod).astype(np.float32)


class FaceModelV3:
    """Loads a v3 bundle and turns a 48x48 face into a prediction."""

    def __init__(self, bundle_path: str | os.PathLike[str]):
        path = Path(bundle_path)
        if not path.exists():
            raise FileNotFoundError(
                f"Model bundle not found: {path}\n"
                "Copy face_model_v3.joblib from the notebook output into backend/."
            )

        self.path = path
        bundle: dict[str, Any] = joblib.load(path)

        self.procs: dict[str, tuple] = bundle["procs"]
        self.blocks: dict[str, tuple[int, int]] = bundle["blocks"]
        self.models: dict[str, Any] = bundle["models"]
        self.kind: dict[str, str] = bundle["kind"]
        self.meta: dict[str, Any] = bundle["meta"]
        self.meta_order: list[str] = bundle["meta_order"]
        self.age_names: list[str] = bundle["age_names"]
        self.age_edges: np.ndarray = bundle["age_edges"]
        self.eye_target: np.ndarray = np.asarray(bundle["eye_target"], np.float32)
        self.gamma_scale = float(bundle["gamma_scale"])

        cfg = bundle.get("config", {})
        self.use_align = bool(cfg.get("USE_ALIGN", True))
        self.use_geo = bool(cfg.get("USE_GEO", True))
        self.lm_margin = float(cfg.get("LM_BOX_MARGIN", 0.0))

        # The bundle only stores the Colab path; resolve the predictor next to
        # the bundle instead (or via FACESCAN_LANDMARKS).
        lm_env = os.environ.get("FACESCAN_LANDMARKS")
        candidates = [
            Path(lm_env) if lm_env else None,
            path.parent / "shape_predictor_68_face_landmarks.dat",
            Path(bundle.get("config", {}).get("LM_PATH", "")),
        ]
        self.lm_path = next((c for c in candidates if c and c.exists()), None)
        if self.use_align or self.use_geo:
            if self.lm_path is None:
                raise FileNotFoundError(
                    "shape_predictor_68_face_landmarks.dat not found. Put it in "
                    "backend/ or set FACESCAN_LANDMARKS."
                )
            self._predictor = dlib.shape_predictor(str(self.lm_path))
            m = int(round(self.lm_margin * LM_UPSCALE))
            self._lm_rect = dlib.rectangle(m, m, LM_UPSCALE - 1 - m, LM_UPSCALE - 1 - m)

    # -- geometry helpers ----------------------------------------------------

    def landmarks(self, img48: np.ndarray) -> np.ndarray:
        big = cv2.resize(
            np.ascontiguousarray(img48), (LM_UPSCALE, LM_UPSCALE),
            interpolation=cv2.INTER_CUBIC,
        )
        shape = self._predictor(big, self._lm_rect)
        return np.array([[p.x, p.y] for p in shape.parts()], np.float32) * (
            FACE_SIZE / LM_UPSCALE
        )

    def align(self, img: np.ndarray, pts: np.ndarray) -> np.ndarray:
        """Rotate/scale so the eyes sit where they did in the training median."""
        M, _ = cv2.estimateAffinePartial2D(eye_centers(pts), self.eye_target)
        if M is None:
            return img
        scale = float(np.hypot(M[0, 0], M[1, 0]))
        angle = float(np.degrees(np.arctan2(M[1, 0], M[0, 0])))
        if not (0.8 < scale < 1.25 and abs(angle) < 20):
            return img  # absurd transform: keep the original, as in training
        return cv2.warpAffine(
            img, M, (FACE_SIZE, FACE_SIZE),
            flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE,
        )

    # -- scoring -------------------------------------------------------------

    def _project(self, feats: np.ndarray) -> np.ndarray:
        parts = [
            p.transform(sc.transform(feats[:, a:b])) * w
            for a, b, sc, p, w in self.procs.values()
        ]
        return np.hstack(parts).astype(np.float32)

    @staticmethod
    def _dec(m: Any, x: np.ndarray) -> np.ndarray:
        if isinstance(m, list):
            return np.column_stack(
                [np.asarray(mm.decision_function(x)).ravel() for mm in m]
            )
        return np.asarray(m.decision_function(x)).reshape(len(x), -1)

    def _model_scores(self, name: str, x: np.ndarray) -> np.ndarray:
        m, kind = self.models[name], self.kind[name]
        if kind in ("dec", "ord_dec"):
            return self._dec(m, x)
        if kind == "reg":
            return np.asarray(m.predict(x)).reshape(-1, 1)
        if kind == "ord_proba":
            return np.column_stack([mm.predict_proba(x)[:, 1] for mm in m])
        p = m.predict_proba(x)
        return p[:, 1:] if p.shape[1] == 2 else p

    def _scores(self, z_orig: np.ndarray, z_flip: np.ndarray) -> dict[str, np.ndarray]:
        s = {
            n: (self._model_scores(n, z_orig) + self._model_scores(n, z_flip)) / 2
            for n in self.models
        }
        lr = self.models["lr_gender"]
        p_female = (
            lr.predict_proba(z_orig)[:, 1:] + lr.predict_proba(z_flip)[:, 1:]
        ) / 2
        s["svr_mix"] = (1 - p_female) * s["svr_age_m"] + p_female * s["svr_age_f"]
        return s

    def _features(self, img48: np.ndarray) -> np.ndarray:
        pts = self.landmarks(img48)
        aligned = self.align(img48, pts) if self.use_align else img48
        f = extract_features(aligned)
        return np.concatenate([f, geo(pts)]) if self.use_geo else f

    # -- public --------------------------------------------------------------

    def predict_faces(self, faces: list[np.ndarray]) -> dict[str, Any]:
        """Average predictions over several crops of the same face."""
        if not faces:
            raise ValueError("No faces supplied")

        feats = []
        for face in faces:
            img = np.ascontiguousarray(np.asarray(face, dtype=np.uint8))
            if img.shape != (FACE_SIZE, FACE_SIZE):
                raise ValueError(f"Expected {FACE_SIZE}x{FACE_SIZE}, got {img.shape}")
            feats.append(self._features(img))
            feats.append(self._features(np.ascontiguousarray(img[:, ::-1])))
        z = self._project(np.stack(feats))

        scores = self._scores(z[0::2], z[1::2])
        meta_x = np.hstack([scores[n] for n in self.meta_order])

        genders, ages, probs_g, probs_a = [], [], [], []
        for meta_name, sink, prob_sink in (
            ("gender", genders, probs_g),
            ("age_group", ages, probs_a),
        ):
            learner = self.meta[meta_name]
            sink.append(learner.predict(meta_x).astype(int))
            if hasattr(learner, "predict_proba"):
                prob_sink.append(learner.predict_proba(meta_x))

        gender_class = int(np.bincount(np.concatenate(genders)).argmax())
        age_class = int(np.bincount(np.concatenate(ages)).argmax())

        gender_conf = None
        age_conf = None
        if probs_g and probs_a:
            # predict_proba columns follow learner.classes_; average across
            # crops, then map the winning column back to its class label.
            classes_g = self.meta["gender"].classes_
            classes_a = self.meta["age_group"].classes_
            mean_g = np.mean(np.vstack(probs_g), axis=0)
            mean_a = np.mean(np.vstack(probs_a), axis=0)
            gender_class = int(classes_g[int(mean_g.argmax())])
            age_class = int(classes_a[int(mean_a.argmax())])
            gender_conf = round(float(mean_g.max()), 3)
            age_conf = round(float(mean_a.max()), 3)

        approx_age = float(np.expm1(scores["svr_mix"][:, 0]).mean())

        return {
            "gender": GENDER_NAMES.get(gender_class, "Unknown"),
            "age_class": age_class,
            "age_range": self.age_names[age_class],
            "approx_age": round(approx_age, 1),
            "gender_confidence": gender_conf,
            "age_confidence": age_conf,
        }

    def predict_face(self, face48: np.ndarray) -> dict[str, Any]:
        return self.predict_faces([face48])
