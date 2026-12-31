#!/usr/bin/env python3
"""
One-time offline export helper for JOHANNES02/kasaASR-mobile-tiny.

Converts your Whisper / CTranslate2 Kasa ASR model into quantized int8 ONNX
files ready for 100% on-device Android inference with sherpa-onnx (zero API):
  - encoder.int8.onnx
  - decoder.int8.onnx
  - tokens.txt

Usage:
  pip install "huggingface_hub>=0.25" "transformers>=4.44" "torch>=2.2" "onnx>=1.16" "onnxruntime>=1.19" "ctranslate2>=4.4"
  python3 scripts/export-kasa-asr-onnx.py --model-dir ./path-to-hf-whisper-checkpoint --out-dir ./kasa-asr-onnx

Note:
  If you only have the CTranslate2 `model.bin` (from JOHANNES02/kasaASR-mobile-tiny),
  export from your original fine-tuned PyTorch/Hugging Face Whisper checkpoint directly
  using sherpa-onnx's official export script:
    https://github.com/k2-fsa/sherpa-onnx/blob/master/scripts/whisper/export-onnx.py
"""

from __future__ import annotations

import argparse
import hashlib
import os
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path


SHERPA_EXPORT_URL = (
    "https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/master/scripts/whisper/export-onnx.py"
)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def ensure_export_script(cache_dir: Path) -> Path:
    cache_dir.mkdir(parents=True, exist_ok=True)
    script_path = cache_dir / "sherpa_export_whisper_onnx.py"
    if not script_path.exists():
        print(f"Downloading official sherpa-onnx Whisper exporter to {script_path}...")
        urllib.request.urlretrieve(SHERPA_EXPORT_URL, script_path)
    return script_path


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Export your Kasa Whisper checkpoint to sherpa-onnx int8 format for Android."
    )
    parser.add_argument(
        "--model",
        required=True,
        help="Path or Hugging Face repo ID of your fine-tuned PyTorch/Transformers Whisper checkpoint.",
    )
    parser.add_argument(
        "--out-dir",
        default="kasa-asr-onnx",
        help="Output folder for encoder.int8.onnx, decoder.int8.onnx, and tokens.txt.",
    )
    args = parser.parse_args()

    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    script_path = ensure_export_script(out_dir / ".cache")

    cmd = [sys.executable, str(script_path), "--model", args.model]
    print(f"Running: {' '.join(cmd)}")
    subprocess.run(cmd, cwd=str(out_dir), check=True)

    # Normalize filenames expected by KasaOfflineAsrPlugin.java
    expected = {
        "encoder.int8.onnx": next(out_dir.glob("*encoder*.int8.onnx"), None),
        "decoder.int8.onnx": next(out_dir.glob("*decoder*.int8.onnx"), None),
        "tokens.txt": next(out_dir.glob("*tokens.txt"), None),
    }

    print("\nExport summary (upload these 3 static files to your Hugging Face repo):")
    missing = []
    for target_name, found in expected.items():
        if found is None:
            missing.append(target_name)
            continue
        target_path = out_dir / target_name
        if found.resolve() != target_path.resolve():
            shutil.copy2(found, target_path)
        size_mb = target_path.stat().st_size / (1024 * 1024)
        digest = sha256_file(target_path)
        print(f"  {target_name}: {size_mb:.2f} MB | SHA-256: {digest}")

    if missing:
        print(f"\nWARNING: Missing expected files: {', '.join(missing)}", file=sys.stderr)
        return 1

    print("\nNext steps:")
    print("  1. Upload encoder.int8.onnx, decoder.int8.onnx, and tokens.txt to JOHANNES02/kasaASR-mobile-tiny.")
    print("  2. Download sherpa-onnx Android AAR into android/app/libs/ from:")
    print("     https://github.com/k2-fsa/sherpa-onnx/releases")
    print("  3. Rebuild the APK in Android Studio or with: npm run apk:debug")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
