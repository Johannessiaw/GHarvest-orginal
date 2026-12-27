from __future__ import annotations

import io
import os
import re
import threading
import numpy as np
import onnxruntime as ort
import soundfile as sf
from huggingface_hub import snapshot_download
from transformers import AutoTokenizer


class KasaTTSEngine:
    def __init__(self, repo_id: str | None = None) -> None:
        self.repo_id = repo_id or os.getenv("KASA_TTS_REPO", "Johannes2020/kasaTTS-mobile")
        self._lock = threading.Lock()
        self._tokenizer = None
        self._session: ort.InferenceSession | None = None

    def load(self) -> None:
        if self._session is not None:
            return
        with self._lock:
            if self._session is None:
                model_dir = snapshot_download(repo_id=self.repo_id)
                self._tokenizer = AutoTokenizer.from_pretrained(model_dir)
                opts = ort.SessionOptions()
                opts.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
                self._session = ort.InferenceSession(
                    os.path.join(model_dir, "model_quantized.onnx"),
                    sess_options=opts,
                    providers=["CPUExecutionProvider"],
                )

    def warmup(self) -> None:
        self.load()
        self.synthesize("Akwaaba.")

    def synthesize(self, text: str) -> bytes:
        self.load()
        clean = re.sub(r"\s+", " ", (text or "").strip()) or "Akwaaba."
        inputs = self._tokenizer(clean, return_tensors="np")
        feed = {"input_ids": inputs["input_ids"].astype(np.int64)}
        if "attention_mask" in {i.name for i in self._session.get_inputs()} and "attention_mask" in inputs:
            feed["attention_mask"] = inputs["attention_mask"].astype(np.int64)

        audio = np.squeeze(self._session.run(None, feed)[0]).astype(np.float32)
        peak = float(np.max(np.abs(audio))) if audio.size else 0.0
        if peak > 1e-5:
            audio = (audio / peak) * 0.9

        buf = io.BytesIO()
        sf.write(buf, audio, 16000, format="WAV", subtype="PCM_16")
        return buf.getvalue()
