"""Mesin passive anti-spoofing berbasis MiniFASNet ONNX (Silent-Face-Anti-Spoofing)."""

from dataclasses import dataclass
from pathlib import Path
from typing import Literal, Sequence

import numpy as np
import onnxruntime as ort

from app.core.config import Settings
from app.services.face_engine import resolve_ort_providers
from app.utils.image import crop_fas_context


@dataclass(slots=True)
class AntiSpoofResult:
    """Hasil inferensi passive anti-spoofing pada 1 frame."""

    fas_score: float
    crop_image: np.ndarray | None = None


def _softmax(logits: np.ndarray) -> np.ndarray:
    shifted = logits - np.max(logits)
    exps = np.exp(shifted)
    return exps / np.sum(exps)


class AntiSpoofEngine:
    """Pembungkus ONNXRuntime untuk model CNN MiniFASNet."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self._session: ort.InferenceSession | None = None
        self._input_name: str = ""
        self.device: Literal["cuda", "cpu"] = "cpu"
        self.is_ready: bool = False

    def warm_up(self) -> None:
        """Memuat bobot MiniFASNet ONNX sekali saat startup layanan."""
        model_path = Path(self.settings.fas_model_path)
        if not model_path.is_file():
            raise FileNotFoundError(
                f"Bobot MiniFASNet ONNX tidak ditemukan di '{model_path}'. "
                "Unduh atau mount model dari Google Drive terlebih dahulu."
            )

        providers, self.device = resolve_ort_providers(self.settings.enable_gpu)
        self._session = ort.InferenceSession(str(model_path), providers=providers)
        self._input_name = self._session.get_inputs()[0].name
        self.is_ready = True

    def predict(
        self,
        image: np.ndarray,
        bbox: Sequence[float],
        return_crop: bool = False,
    ) -> AntiSpoofResult:
        """Menghitung skor keaslian wajah (0.0=spoof .. 1.0=real) dari area konteks bbox."""
        if self._session is None:
            raise RuntimeError("AntiSpoofEngine belum di-warm_up.")

        crop = crop_fas_context(
            image=image,
            bbox=bbox,
            scale=self.settings.fas_scale,
            out_size=self.settings.fas_input_size,
        )

        # Konvensi Silent-Face-Anti-Spoofing: BGR float32 CHW (tanpa normalisasi /255).
        tensor = crop.astype(np.float32).transpose(2, 0, 1)[np.newaxis, ...]
        outputs = self._session.run(None, {self._input_name: tensor})
        logits = np.asarray(outputs[0], dtype=np.float32).reshape(-1)
        probs = _softmax(logits)

        # Model 3-kelas (spoof_print, real, spoof_screen) maupun 2-kelas memakai indeks 1 untuk 'real'.
        real_idx = 1 if probs.size >= 2 else 0
        fas_score = float(np.clip(probs[real_idx], 0.0, 1.0))

        return AntiSpoofResult(
            fas_score=fas_score,
            crop_image=crop if return_crop else None,
        )
