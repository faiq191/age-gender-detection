"""Feature extraction + inference for the PCVK age/gender model.

Every function below is copied from `model/train.ipynb` so that the features
fed to the model at request time are byte-identical to the ones used during
training. Do not "tidy" them: the order of the concatenated blocks, the bin
ranges and the Hellinger normalisation all affect the output.

The notebook expects a face that is already cropped and aligned like UTKFace
(grayscale, 48x48, uint8). `crop_face` reproduces that framing from an
arbitrary photo.
"""

from __future__ import annotations

import os
import pickle
from pathlib import Path
from typing import Any

import numpy as np
from scipy.signal import fftconvolve
from skimage.exposure import equalize_adapthist
from skimage.feature import hog, local_binary_pattern
from skimage.filters import gabor_kernel
from skimage.transform import resize

# --- constants mirrored from the notebook -----------------------------------

AGE_NAMES = ["0-12", "13-24", "25-29", "30-39", "40+"]
AGE_EDGES = np.array([12.5, 24.5, 29.5, 39.5])

# UTKFace encodes gender as 0 = male, 1 = female.
GENDER_NAMES = {0: "Male", 1: "Female"}

FACE_SIZE = 48

GABOR_KERNELS = [
    gabor_kernel(frequency=f, theta=t)
    for f in (0.08, 0.15, 0.25)
    for t in np.arange(4) * np.pi / 4
]


def grid_hist(codes: np.ndarray, n_bins: int, grid: int) -> np.ndarray:
    step = codes.shape[0] // grid
    feats = []
    for r in range(grid):
        for c in range(grid):
            patch = codes[r * step : (r + 1) * step, c * step : (c + 1) * step]
            h, _ = np.histogram(patch, bins=n_bins, range=(0, n_bins))
            feats.append(h / max(h.sum(), 1))
    return np.sqrt(np.concatenate(feats))  # Hellinger normalization


def grid_stats(resp: np.ndarray, grid: int = 4) -> np.ndarray:
    step = resp.shape[0] // grid
    blocks = resp[: grid * step, : grid * step].reshape(grid, step, grid, step).swapaxes(1, 2)
    blocks = blocks.reshape(grid * grid, -1)
    return np.concatenate([blocks.mean(1), blocks.std(1)])


def extract_features(img_uint8: np.ndarray) -> np.ndarray:
    """4896-dim feature vector for one 48x48 grayscale image."""
    img = equalize_adapthist(img_uint8, clip_limit=0.02)  # float [0,1], CLAHE
    img8 = (img * 255).astype(np.uint8)

    hog_kw = dict(
        cells_per_block=(2, 2),
        block_norm="L2-Hys",
        transform_sqrt=True,
        feature_vector=True,
    )
    h1 = hog(img, orientations=9, pixels_per_cell=(6, 6), **hog_kw)  # 1764
    h2 = hog(img, orientations=12, pixels_per_cell=(8, 8), **hog_kw)  # 1200
    h3 = hog(img, orientations=9, pixels_per_cell=(12, 12), **hog_kw)  # 324

    lbp1 = grid_hist(
        local_binary_pattern(img8, P=8, R=1, method="uniform"), 10, grid=6
    )  # 360
    lbp2 = grid_hist(
        local_binary_pattern(img8, P=16, R=2, method="uniform"), 18, grid=4
    )  # 288

    gab = np.concatenate(
        [
            grid_stats(np.abs(fftconvolve(img, k, mode="same")), grid=4)
            for k in GABOR_KERNELS
        ]
    )  # 384

    pix = resize(img, (24, 24), anti_aliasing=True).ravel()  # 576

    return np.concatenate([h1, h2, h3, lbp1, lbp2, gab, pix]).astype(np.float32)


def age_to_group(age: float) -> int:
    return int(np.searchsorted(AGE_EDGES, age))


class FaceModel:
    """Loads the pickled training bundle and turns a 48x48 face into a prediction."""

    def __init__(self, bundle_path: str | os.PathLike[str]):
        path = Path(bundle_path)
        if not path.exists():
            raise FileNotFoundError(
                f"Model bundle not found: {path}\n"
                "Copy face_model_v2.pkl from the notebook output into backend/."
            )
        with path.open("rb") as fh:
            bundle: dict[str, Any] = pickle.load(fh)

        self.scaler = bundle["scaler"]
        self.pca = bundle["pca"]
        self.models: dict[str, Any] = bundle["models"]
        self.meta: dict[str, Any] = bundle["meta"]
        self.meta_order: list[str] = bundle["meta_order"]
        self.age_names: list[str] = bundle["age_names"]
        self.age_edges: np.ndarray = bundle["age_edges"]

    # -- internals ----------------------------------------------------------

    def _project(self, feats: np.ndarray) -> np.ndarray:
        return self.pca.transform(self.scaler.transform(feats)).astype(np.float32)

    @staticmethod
    def _model_scores(name: str, model: Any, x: np.ndarray) -> np.ndarray:
        if name.startswith("svc"):
            if isinstance(model, list):
                return np.column_stack(
                    [np.asarray(m.decision_function(x)).ravel() for m in model]
                )
            return np.asarray(model.decision_function(x)).reshape(len(x), -1)
        if name.startswith("svr"):
            return np.asarray(model.predict(x)).reshape(-1, 1)
        if name.startswith("lr"):
            return model.decision_function(x).reshape(len(x), -1)
        p = model.predict_proba(x)
        return p[:, 1:] if p.shape[1] == 2 else p

    def _tta_scores(self, name: str, z_orig: np.ndarray, z_flip: np.ndarray) -> np.ndarray:
        m = self.models[name]
        return (
            self._model_scores(name, m, z_orig)
            + self._model_scores(name, m, z_flip)
        ) / 2

    # -- public -------------------------------------------------------------

    def predict_face(self, face48: np.ndarray) -> dict[str, Any]:
        """`face48` must be a 48x48 uint8 grayscale face."""
        img = np.asarray(face48, dtype=np.uint8)
        if img.shape != (FACE_SIZE, FACE_SIZE):
            raise ValueError(f"Expected a {FACE_SIZE}x{FACE_SIZE} face, got {img.shape}")

        feats = np.stack(
            [extract_features(img), extract_features(np.ascontiguousarray(img[:, ::-1]))]
        )
        z = self._project(feats)

        scores = {n: self._tta_scores(n, z[:1], z[1:]) for n in self.meta_order}
        meta_x = np.hstack([scores[n] for n in self.meta_order])

        gender_class = int(self.meta["gender"].predict(meta_x)[0])
        age_class = int(self.meta["age_group"].predict(meta_x)[0])
        approx_age = float(np.expm1(scores["svr_age"][0, 0]))

        return {
            "gender": GENDER_NAMES.get(gender_class, "Unknown"),
            "age_class": age_class,
            "age_range": self.age_names[age_class],
            "approx_age": round(approx_age, 1),
        }

    def predict_faces(self, faces: list[np.ndarray]) -> dict[str, Any]:
        """Average predictions over several crops of the same face.

        The model is sensitive to how tightly the face is framed: a 10% change
        in crop padding can move the age class by one bucket. Averaging the
        meta-learner probabilities over a few framings is far more stable, and
        costs only a few extra feature extractions.
        """
        if not faces:
            raise ValueError("No faces supplied")

        feats = []
        for face in faces:
            img = np.asarray(face, dtype=np.uint8)
            if img.shape != (FACE_SIZE, FACE_SIZE):
                raise ValueError(f"Expected {FACE_SIZE}x{FACE_SIZE}, got {img.shape}")
            feats.append(extract_features(img))
            feats.append(extract_features(np.ascontiguousarray(img[:, ::-1])))
        z = self._project(np.stack(feats))

        # Pairwise flip TTA per crop: crop i occupies rows 2i and 2i+1.
        scores = {
            n: self._tta_scores(n, z[0::2], z[1::2]) for n in self.meta_order
        }
        meta_x = np.hstack([scores[n] for n in self.meta_order])

        gender_proba = self.meta["gender"].predict_proba(meta_x).mean(axis=0)
        age_proba = self.meta["age_group"].predict_proba(meta_x).mean(axis=0)

        gender_class = int(gender_proba.argmax())
        age_class = int(age_proba.argmax())
        approx_age = float(np.expm1(scores["svr_age"][:, 0]).mean())

        return {
            "gender": GENDER_NAMES.get(gender_class, "Unknown"),
            "age_class": age_class,
            "age_range": self.age_names[age_class],
            "approx_age": round(approx_age, 1),
            "gender_confidence": round(float(gender_proba.max()), 3),
            "age_confidence": round(float(age_proba.max()), 3),
        }
