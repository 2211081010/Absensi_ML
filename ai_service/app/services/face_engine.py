"""Mesin pengenalan wajah berbasis InsightFace buffalo_l (SCRFD + ArcFace ResNet-50)."""

from dataclasses import dataclass
from typing import Literal

import numpy as np
import onnxruntime as ort
from insightface.app import FaceAnalysis
from insightface.utils import face_align

from app.core.config import Settings
from app.core.errors import AiServiceError, ErrorCode
from app.schemas.contracts import FaceGeometry


@dataclass(slots=True)
class FaceDetectionResult:
    """Hasil deteksi tunggal + embedding L2-normalized dari SCRFD & ArcFace."""

    det_score: float
    embedding: np.ndarray
    geometry: FaceGeometry
    aligned_face: np.ndarray | None = None


def resolve_ort_providers(enable_gpu: bool) -> tuple[list[str], Literal["cuda", "cpu"]]:
    """Menentukan execution provider ONNXRuntime terbaik yang tersedia."""
    available = ort.get_available_providers()
    if enable_gpu and "CUDAExecutionProvider" in available:
        return ["CUDAExecutionProvider", "CPUExecutionProvider"], "cuda"
    return ["CPUExecutionProvider"], "cpu"


class FaceEngine:
    """Pembungkus lifecycle dan inferensi InsightFace buffalo_l."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self._app: FaceAnalysis | None = None
        self.device: Literal["cuda", "cpu"] = "cpu"
        self.is_ready: bool = False

    def warm_up(self) -> None:
        """Memuat model SCRFD + ArcFace sekali saat startup layanan."""
        providers, self.device = resolve_ort_providers(self.settings.enable_gpu)
        ctx_id = 0 if self.device == "cuda" else -1

        analyzer = FaceAnalysis(
            name=self.settings.model_pack,
            root=self.settings.model_root,
            providers=providers,
        )
        analyzer.prepare(
            ctx_id=ctx_id,
            det_size=(self.settings.det_size_width, self.settings.det_size_height),
        )
        self._app = analyzer
        self.is_ready = True

    @staticmethod
    def l2_normalize(vector: np.ndarray, request_id: str | None = None) -> np.ndarray:
        """Memvalidasi NaN/Inf/norma nol dan menormalisasi vektor ke norma L2 = 1.0."""
        arr = np.asarray(vector, dtype=np.float32).reshape(-1)
        if arr.size == 0 or not np.all(np.isfinite(arr)):
            raise AiServiceError(
                error_code=ErrorCode.EMBEDDING_NORM_INVALID,
                status_code=422,
                message="Vektor embedding mengandung NaN atau Inf.",
                request_id=request_id,
            )

        norm = float(np.linalg.norm(arr))
        if norm <= 1e-12:
            raise AiServiceError(
                error_code=ErrorCode.EMBEDDING_NORM_INVALID,
                status_code=422,
                message="Norma vektor embedding tidak valid (mendekati nol).",
                request_id=request_id,
            )

        return (arr / norm).astype(np.float32)

    @classmethod
    def compute_centroid(
        cls, embeddings: list[np.ndarray], request_id: str | None = None
    ) -> np.ndarray:
        """Menghitung rata-rata embedding L2-normalized lalu menormalisasi ulang ke norm = 1.0."""
        if not embeddings:
            raise AiServiceError(
                error_code=ErrorCode.EMBEDDING_NORM_INVALID,
                status_code=422,
                message="Daftar embedding untuk centroid kosong.",
                request_id=request_id,
            )

        stacked = np.stack([cls.l2_normalize(emb, request_id) for emb in embeddings], axis=0)
        mean_vec = np.mean(stacked, axis=0)
        return cls.l2_normalize(mean_vec, request_id)

    def detect_and_embed(
        self,
        image: np.ndarray,
        min_det_score: float,
        request_id: str | None = None,
        return_aligned_face: bool = False,
    ) -> FaceDetectionResult:
        """Mendeteksi tepat 1 wajah, memvalidasi kualitas, dan mengekstrak embedding 512-D."""
        if self._app is None:
            raise RuntimeError("FaceEngine belum di-warm_up.")

        faces = self._app.get(image)
        if len(faces) == 0:
            raise AiServiceError(
                error_code=ErrorCode.NO_FACE_DETECTED,
                status_code=422,
                message="Tidak ada wajah yang terdeteksi pada gambar.",
                request_id=request_id,
            )

        if len(faces) > 1:
            raise AiServiceError(
                error_code=ErrorCode.MULTIPLE_FACES,
                status_code=422,
                message="Terdeteksi lebih dari satu wajah pada gambar.",
                request_id=request_id,
                details={"face_count": len(faces)},
            )

        face = faces[0]
        det_score = float(getattr(face, "det_score", 0.0))
        if det_score < min_det_score:
            raise AiServiceError(
                error_code=ErrorCode.LOW_FACE_QUALITY,
                status_code=422,
                message=f"Skor deteksi wajah ({det_score:.3f}) di bawah batas minimum ({min_det_score:.3f}).",
                request_id=request_id,
                details={"det_score": round(det_score, 4), "min_det_score": min_det_score},
            )

        embedding = self.l2_normalize(face.embedding, request_id=request_id)
        if embedding.size != self.settings.embedding_dim:
            raise AiServiceError(
                error_code=ErrorCode.EMBEDDING_NORM_INVALID,
                status_code=422,
                message=f"Dimensi embedding ({embedding.size}) tidak sesuai ({self.settings.embedding_dim}).",
                request_id=request_id,
            )

        bbox = [round(float(v), 2) for v in face.bbox[:4]]
        kps = np.asarray(face.kps, dtype=np.float32)
        landmarks = [[round(float(pt[0]), 2), round(float(pt[1]), 2)] for pt in kps[:5]]

        aligned_face: np.ndarray | None = None
        if return_aligned_face:
            aligned_face = face_align.norm_crop(image, landmark=kps, image_size=112)

        return FaceDetectionResult(
            det_score=det_score,
            embedding=embedding,
            geometry=FaceGeometry(bbox=bbox, landmarks=landmarks),
            aligned_face=aligned_face,
        )
