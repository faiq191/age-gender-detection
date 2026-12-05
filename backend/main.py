"""FastAPI backend for the FaceScan Flutter app.

Contract (see lib/services/prediction_service.dart):

    POST /predict   multipart field `file` (a photo)
    ->  {"face_detected": true, "gender": "Male", "age_class": 2}

`age_class` indexes the app's kAgeRanges list:
    0 = 0-12, 1 = 13-24, 2 = 25-29, 3 = 30-39, 4 = 40+

Run:
    cd backend
    pip install -r requirements.txt
    uvicorn main:app --host 0.0.0.0 --port 8000
"""

from __future__ import annotations

import io
import logging
import os
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from PIL import Image

from face_detect import crop_faces

log = logging.getLogger("facescan")
logging.basicConfig(level=logging.INFO)

BACKEND_DIR = Path(__file__).resolve().parent
MODEL_PATH = os.environ.get(
    "FACESCAN_MODEL",
    str(BACKEND_DIR / "face_model_v3.joblib"),
)
MAX_UPLOAD_BYTES = 10 * 1024 * 1024

_model: object | None = None


def _build_model(path: Path):
    """Pick the pipeline that matches the bundle format.

    v3 (.joblib) needs dlib landmarks and per-block PCA; the older v2 (.pkl)
    uses a single global PCA. Keeping both means you can fall back without
    touching code: FACESCAN_MODEL=face_model_v2.pkl
    """
    if path.suffix == ".joblib":
        from pipeline_v3 import FaceModelV3

        return FaceModelV3(path)

    from pipeline import FaceModel

    return FaceModel(path)


def get_model():
    global _model
    if _model is None:
        _model = _build_model(Path(MODEL_PATH))
    return _model


@asynccontextmanager
async def lifespan(_app: FastAPI):
    """Load the bundle once so the first request is not slow."""
    try:
        get_model()
        log.info("Model loaded from %s", MODEL_PATH)
    except Exception:  # noqa: BLE001 - keep serving so /health can explain
        log.exception("Could not load the model bundle")
    yield


app = FastAPI(title="FaceScan", version="1.0.0", lifespan=lifespan)

# The Flutter web build runs on a different origin; allow it during development.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict[str, object]:
    try:
        get_model()
    except Exception as exc:  # noqa: BLE001
        return {"status": "degraded", "error": str(exc)}
    return {"status": "ok", "model": Path(MODEL_PATH).name}


@app.post("/predict")
async def predict(file: UploadFile = File(...)) -> dict[str, object]:
    raw = await file.read()
    if not raw:
        raise HTTPException(status_code=400, detail="Empty upload.")
    if len(raw) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail="Image too large (max 10 MB).")

    # Normalise orientation/format via Pillow, then hand raw bytes to OpenCV.
    # PNG keeps the pixels lossless — a JPEG re-encode shifts pixels enough to
    # change what the Haar cascade finds.
    try:
        with Image.open(io.BytesIO(raw)) as im:
            im = im.convert("RGB")
            buf = io.BytesIO()
            im.save(buf, format="PNG")
            normalised = buf.getvalue()
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=400, detail="Unreadable image.") from exc

    faces = crop_faces(normalised)
    if not faces:
        return {"face_detected": False, "gender": None, "age_class": None}

    try:
        result = get_model().predict_faces(faces)
    except Exception as exc:  # noqa: BLE001
        log.exception("Inference failed")
        raise HTTPException(status_code=500, detail="Inference failed.") from exc

    return {
        "face_detected": True,
        "gender": result["gender"],
        "age_class": result["age_class"],
        # Extra fields the current app ignores but are handy while debugging.
        "age_range": result["age_range"],
        "approx_age": result["approx_age"],
        "gender_confidence": result["gender_confidence"],
        "age_confidence": result["age_confidence"],
    }
