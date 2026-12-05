"""Smoke-test the detector (and optionally the model) on a folder of images.

Usage:
    python check_images.py "C:\\path\\to\\photos"
    python check_images.py "C:\\path\\to\\photos" --predict

With --predict it loads the model bundle too, so you can see the full result
without starting the HTTP server.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

from face_detect import crop_faces

EXTS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}


def main() -> None:
    # Windows consoles default to cp1252 and blow up on non-ASCII filenames.
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # noqa: BLE001 - older Pythons
        pass

    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("--predict", action="store_true", help="also run the model")
    ap.add_argument("--model", default="face_model_v3.joblib")
    args = ap.parse_args()

    model = None
    if args.predict:
        from pathlib import Path as _P

        model_path = _P(__file__).with_name(args.model)
        if model_path.suffix == ".joblib":
            from pipeline_v3 import FaceModelV3 as _Model
        else:
            from pipeline import FaceModel as _Model

        model = _Model(model_path)

    files = sorted(p for p in args.folder.rglob("*") if p.suffix.lower() in EXTS)
    if not files:
        print(f"No images in {args.folder}")
        return

    hits = 0
    for path in files:
        t = time.time()
        faces = crop_faces(path.read_bytes())
        dt = time.time() - t
        if not faces:
            print(f"{path.name:50s} no face            {dt:5.2f}s")
            continue

        hits += 1
        if model is None:
            print(f"{path.name:50s} face {faces[0].shape}   {dt:5.2f}s")
        else:
            r = model.predict_faces(faces)
            print(
                f"{path.name:50s} {r['gender']:6s} {r['age_range']:6s} "
                f"~{r['approx_age']:5.1f}y  "
                f"(g {r['gender_confidence']:.2f} / a {r['age_confidence']:.2f})  {dt:5.2f}s"
            )

    print(f"\n{hits}/{len(files)} images had a detected face")


if __name__ == "__main__":
    main()
    sys.exit(0)
