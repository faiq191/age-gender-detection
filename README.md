# FaceScan — Age & Gender Estimation

Flutter client for the PCVK Group 4 pipeline: capture or pick a face photo,
send it to the FastAPI backend, show the predicted **gender** and **age
range**.

Built from the approved UI mockup (`mockups/facescan_v2.png`): clinical light
theme + low-light dark theme, one calm teal accent, no gradients.

## Project layout

```
age_gender_app/
├── lib/                     Flutter app (UI, camera, HTTP client)
├── backend/                 FastAPI server + face detection + feature extraction
│   ├── main.py              POST /predict, GET /health
│   ├── pipeline.py          feature extraction + model scoring (mirrors the notebook)
│   ├── face_detect.py       Haar cascades, classical CV only
│   ├── check_images.py      batch smoke test over a folder of photos
│   └── face_model_v2.pkl    trained bundle (git-ignored, copy manually)
└── model/
    ├── train.ipynb          training notebook (Colab)
    └── README.md            model details, training and deployment notes
```

## Run

Two processes: the backend first, then the app.

**1. Backend**

```powershell
cd backend
py -3.13 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

Check it: <http://127.0.0.1:8000/health>
→ `{"status": "ok", "model": "face_model_v2.pkl"}`

**2. App**

```bash
flutter pub get
flutter run -d chrome
```

The web build asks for camera access. On desktop browsers the app renders
inside a phone-sized frame so the layout is reviewed at its real size.

## Screens

| Screen | File | Notes |
| --- | --- | --- |
| Home | `lib/screens/home_screen.dart` | Take Photo / Choose from Gallery, theme toggle |
| Capture | `lib/screens/capture_screen.dart` | Live camera, face oval, dimming veil, rotating readiness arc, permission-denied and no-camera states |
| Processing | `lib/screens/processing_screen.dart` | Runs the request while showing the real pipeline stages (face → HOG+LBP → predict) |
| Result | `lib/screens/result_screen.dart` | Gender + age range only, with the 5-class indicator |
| No face | `lib/screens/no_face_screen.dart` | Haar cascade found nothing |
| Server error | `lib/screens/server_error_screen.dart` | Backend unreachable |

Long-press the logo on the home screen to preview the result/no-face/server
states without a live backend.

## API contract

`lib/app_state.dart` holds the switch:

```dart
const String kApiBaseUrl = 'http://127.0.0.1:8000';
const bool kUseMockService = false;   // true = demo without a backend
```

The app POSTs the photo to `{kApiBaseUrl}/predict` as multipart field `file`:

```json
{ "face_detected": true, "gender": "Male", "age_class": 2,
  "age_range": "25-29", "approx_age": 27.4,
  "gender_confidence": 0.81, "age_confidence": 0.44 }
```

`age_class` is an index into `kAgeRanges` (`0–12`, `13–24`, `25–29`, `30–39`,
`40+`). `face_detected: false` drives the "no face" screen. The app ignores
the extra fields (`age_range`, `approx_age`, `*_confidence`); they exist for
debugging.

With `kUseMockService = true` the app returns sample labels after a short
delay so the whole flow can be demoed without a backend. **Mock values are not
predictions** — do not present them as measurements.

### Platform URLs

| Target | `kApiBaseUrl` |
| --- | --- |
| Chrome / desktop | `http://127.0.0.1:8000` |
| Android emulator | `http://10.0.2.2:8000` |
| Physical device | `http://<your-LAN-IP>:8000` (run uvicorn with `--host 0.0.0.0`) |

## The model

Classical ML, **no CNN / deep learning** anywhere in the pipeline:

```
Haar face detection
  → CLAHE
  → HOG (3 scales) + LBP (2 radii) + Gabor bank + 24×24 pixels   (4896 dims)
  → StandardScaler → PCA (350)
  → 6 base models (SVC / LogReg / LightGBM for gender, SVC / SVR / LightGBM for age)
  → stacked by a LogReg meta-learner
```

Validation accuracy: **gender 0.910**, **age group 0.621**. Full details in
[`model/README.md`](model/README.md).

`backend/pipeline.py` reproduces the notebook's feature extraction line for
line. If you change the notebook, change the backend too — otherwise the
model receives a different distribution than it was trained on and accuracy
collapses silently.

## Backend behaviour worth knowing

- **Detection is deliberately strict.** Two frontal cascades must agree on a
  face box and at least one eye must be visible. This removed every false
  positive found in testing (logos, anime, cat photos, comics), at the cost of
  occasionally rejecting a very dark or blurry face.
- **Predictions average over three crop framings.** The model is sensitive to
  how tightly the face is framed; averaging removes most of that jitter.
- **Images are normalised to PNG, not JPEG.** A lossy re-encode shifts pixels
  enough to change what the cascade finds.
- **Latency** is roughly 0.3–1.1 s per photo on CPU, plus ~3 s once at
  startup to load the 229 MB bundle.

## Limitations

- Age is a 5-class problem at ~62% accuracy; neighbouring buckets are often
  confused, and the `0–12` bucket is the least reliable.
- Haar detection fails on profile-heavy, occluded, very dark, or very small
  faces.
- `age_confidence` below ~0.40 usually means the prediction is close to a
  class boundary — treat it with suspicion.

## Design tokens

`lib/theme/app_theme.dart` defines both palettes as a `ThemeExtension`
(`AppPalette`), accessible via `context.palette`.

| Token | Light | Dark |
| --- | --- | --- |
| `bg` | `#F5F7F8` | `#0F1417` |
| `surface` | `#FFFFFF` | `#171E22` |
| `border` | `#DDE3E5` | `#2A3439` |
| `textPrimary` | `#16232A` | `#EAF0F1` |
| `accent` | `#0F766E` | `#5EEAD4` |
| `onAccent` | `#FFFFFF` | `#08201E` |

## Dependencies

**App**

- `camera` — live viewfinder (web via `camera_web`)
- `image_picker` — gallery selection
- `http` — multipart request to FastAPI
- Poppins, bundled in `assets/fonts` so the UI never depends on a font CDN

**Backend** (`backend/requirements.txt`)

- `fastapi` + `uvicorn` + `python-multipart` — the HTTP layer
- `scikit-learn==1.6.1` — pinned to the version that produced the pickle
- `scikit-image` — HOG, LBP, Gabor, CLAHE
- `lightgbm` — two of the six base models
- `opencv-python<5` — Haar cascades (OpenCV 5 removed `CascadeClassifier`)
- `numpy`, `scipy`, `pillow`

## Checking the backend without the app

```powershell
cd backend
.\.venv\Scripts\python.exe check_images.py "C:\path\to\photos" --predict
```

Prints `no face` or the full prediction with confidences for every image in
the folder — handy for tuning detection thresholds on your own photos.

