# FaceScan — Age & Gender Estimation

Flutter client for the PCVK Group 4 pipeline: capture or pick a face photo,
send it to the FastAPI backend, show the predicted **gender** and **age
range**.

Built from the approved UI mockup (`mockups/facescan_v2.png`): clinical light
theme + low-light dark theme, one calm teal accent, no gradients.

## Run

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

## Backend

`lib/app_state.dart` holds the switch:

```dart
const String kApiBaseUrl = 'http://127.0.0.1:8000';
const bool kUseMockService = true;   // set to false once FastAPI is running
```

With `kUseMockService = false` the app POSTs the photo to
`POST {kApiBaseUrl}/predict` as multipart field `file` and expects:

```json
{ "face_detected": true, "gender": "Male", "age_class": 2 }
```

`age_class` is an index into `kAgeRanges` (`0–12`, `13–24`, `25–29`, `30–39`,
`40+`). Set `face_detected` to `false` when the cascade finds nothing.

The mock service returns sample labels after a short delay so the whole flow
can be demoed before the model is deployed. **Mock values are not
predictions** — do not present them as measurements.

## Model & backend

The trained model and the FastAPI server that serves it live in `model/` and
`backend/` — see [`model/README.md`](model/README.md).

```bash
# one-time: copy face_model_v2.pkl from the notebook into backend/
cd backend
pip install -r requirements.txt
uvicorn main:app --port 8000

# then set kUseMockService = false in lib/app_state.dart
```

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

- `camera` — live viewfinder (web via `camera_web`)
- `image_picker` — gallery selection
- `http` — multipart request to FastAPI
- Poppins, bundled in `assets/fonts` so the UI never depends on a font CDN
