# Model & backend

Two folders, two jobs:

| Folder | Contents | Purpose |
| --- | --- | --- |
| `model/` | `train.ipynb` | Training notebook v2 (Colab). Produces `face_model_v2.pkl`. |
| `backend/` | `main.py`, `pipeline.py`, `pipeline_v3.py`, `face_detect.py` | FastAPI server that loads a bundle and answers `/predict`. |

## Versions

| Bundle | Pipeline module | Needs | Notes |
| --- | --- | --- | --- |
| `face_model_v2.pkl` | `pipeline.py` | none | one global PCA(350), 6 base models |
| `face_model_v3.joblib` | `pipeline_v3.py` | dlib + `shape_predictor_68_face_landmarks.dat` | landmarks, alignment, BIF, per-block PCA, 11 base models |

`backend/main.py` picks the module by file extension, and the active bundle is
chosen with `FACESCAN_MODEL` (default `face_model_v3.joblib`):

```powershell
uvicorn main:app --port 8000                           # v3
$env:FACESCAN_MODEL="face_model_v2.pkl"; uvicorn main:app --port 8000   # fallback
```

## v3 — what changed

Still classical CV, no CNN. The gains come from better *inputs*, not a bigger
network:

1. **dlib landmarks** (`shape_predictor_68_face_landmarks.dat`, ERT — regression
   trees, not a neural net) at 192 px, scaled back to the 48×48 crop.
2. **Eye alignment**: an affine transform puts the eyes where they sat in the
   training median. Absurd transforms (scale outside 0.8–1.25, rotation > 20°)
   are skipped and the original crop is used.
3. **BIF features**: 4 frequency bands × 8 orientations, max-pooled over two
   scales, then max/std per 6×6 cell → 2304 dims. Total image features 7200.
4. **Geometry features**: 210 landmark distance ratios normalised by the
   inter-ocular distance.
5. **Per-block PCA**: each block (hog6/8/12, lbp1/2, gabor, pix, bif, geo) has
   its own StandardScaler + PCA, scaled so the component count acts as a block
   weight.
6. **Ordinal age** (`ord_lgb`: four "age > k?" binary models) and **per-gender
   age SVR** combined into `svr_mix` using P(female).

`svr_mix` is what `approx_age` reports, so the number is consistent with the
gender branch rather than a gender-blind regression.

### Extra files for v3 (not in git — 537 MB)

```
backend/face_model_v3.joblib                    439 MB
backend/shape_predictor_68_face_landmarks.dat    100 MB
```

Download the landmark file once:

```powershell
python -c "import bz2,urllib.request as u,shutil; r=u.urlopen('http://dlib.net/files/shape_predictor_68_face_landmarks.dat.bz2'); open('t.bz2','wb').write(r.read()); shutil.copyfileobj(bz2.open('t.bz2','rb'), open('shape_predictor_68_face_landmarks.dat','wb'))"
```

Or point at an existing copy with `FACESCAN_LANDMARKS`.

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
