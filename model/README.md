# Model & backend

Two folders, two jobs:

| Folder | Contents | Purpose |
| --- | --- | --- |
| `model/` | `train.ipynb` | Training notebook (Colab). Produces `face_model_v2.pkl`. |
| `backend/` | `main.py`, `pipeline.py`, `face_detect.py` | FastAPI server that loads the bundle and answers `/predict`. |

## 1. Train (or reuse) the model

`model/train.ipynb` is the improved notebook: HOG multi-scale + LBP + Gabor +
24×24 pixels → StandardScaler → PCA(350) → six base models (SVC, LogReg,
LightGBM for gender; SVC, SVR, LightGBM for age) → stacked by a LogReg
meta-learner. Validation scores: gender **0.910**, age group **0.621**.

The last cell saves everything the backend needs into one pickle bundle:

```python
bundle = {"scaler": scaler, "pca": pca, "models": MODELS, "meta": META,
          "meta_order": META_ORDER, "age_names": names, "age_edges": AGE_EDGES}

with open("face_model_v2.pkl", "wb") as f:
    pickle.dump(bundle, f)
```

Copy that file out of Colab (`CACHE_DIR` = your Drive folder) into:

```
backend/face_model_v2.pkl
```

The bundle is git-ignored — copy it manually after training.

### Converting an existing .joblib

If you already have `face_model_v2.joblib` from a previous run, no need to
retrain — just re-dump it:

```python
import joblib, pickle

bundle = joblib.load("face_model_v2.joblib")   # or f"{CACHE_DIR}/face_model_v2.joblib"
with open("face_model_v2.pkl", "wb") as f:
    pickle.dump(bundle, f)
```

### If `bundle is not defined`

That means the cell ran in a fresh runtime where the training cells never
executed. Either run the notebook top to bottom, or use the conversion snippet
above — the `.joblib` file does not need the notebook's variables.

## 2. Run the backend

```powershell
cd backend
py -3.13 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

Check it: <http://127.0.0.1:8000/health> → `{"status": "ok", "model": "face_model_v2.pkl"}`

## 3. Point the app at it

In `lib/app_state.dart`:

```dart
const String kApiBaseUrl = 'http://127.0.0.1:8000';
const bool kUseMockService = false;   // was true
```

Emulator Android tidak bisa menjangkau `127.0.0.1` mesin host — pakai
`http://10.0.2.2:8000`. Untuk perangkat fisik, pakai IP LAN mesin (mis.
`http://192.168.1.10:8000`) dan jalankan uvicorn dengan `--host 0.0.0.0`.

## API contract

```
POST /predict
Content-Type: multipart/form-data
field: file = <photo>

200 {"face_detected": true,  "gender": "Male", "age_class": 2,
     "age_range": "25-29", "approx_age": 27.4,
     "gender_confidence": 0.81, "age_confidence": 0.44}
200 {"face_detected": false, "gender": null,   "age_class": null}
400 empty / unreadable image
413 image larger than 10 MB
500 inference failure
```

`age_class` indexes `kAgeRanges` in the app:
`0 = 0-12, 1 = 13-24, 2 = 25-29, 3 = 30-39, 4 = 40+`.

The two `*_confidence` fields are optional for the app but useful when
debugging or when you want to show "umur terlalu dekat dengan batas kelas".

## Face detection (classical CV, no deep learning)

`backend/face_detect.py` uses only Haar cascades:

- **Consensus**: `frontalface_alt2` and `frontalface_alt` must both find a box
  in the same place (IoU > 0.3). One cascade alone accepts logos, anime and
  cat faces; two rarely agree on a false positive.
- **Eye verification**: the upper 60% of the box must contain at least one eye
  (small boxes are upscaled before the eye cascade runs).
- **Profile fallback**: if no frontal face survives, `profileface` is tried.

On a mixed folder of 40 real-world images this removed every false positive
(logos, anime, cats, comics) at the cost of one very dark ID-card photo.

## Multi-crop averaging

`predict_faces()` runs the model on three framings (1.0×, 1.1×, 1.2× padding)
and averages the meta-learner probabilities. The model is sensitive to crop
tightness — a single 10% shift could move the age class by one bucket — so
averaging makes results far more stable at the cost of ~3× one prediction
(still under a second).

## Checking a folder of images

```powershell
cd backend
.\.venv\Scripts\python.exe check_images.py "C:\path\to\photos" --predict
```

Prints `no face` or the full prediction with confidences, without starting the
server.

## Pipeline parity with the notebook

`backend/pipeline.py` is a line-for-line copy of the notebook's feature
extraction and scoring. If you change the notebook, update the backend too —
otherwise the model sees a different distribution than it was trained on and
accuracy silently collapses.

Input framing matters just as much: the notebook trains on UTKFace crops
(grayscale 48×48, slight margin around the face). `backend/face_detect.py`
reproduces that with a Haar cascade, a square box and 10% padding.
