"""Uji unit untuk matematika vektor L2, deteksi wajah, dan utilitas citra."""

import base64
from types import SimpleNamespace

import cv2
import numpy as np
import pytest

from app.core.config import Settings
from app.core.errors import AiServiceError, ErrorCode
from app.services.face_engine import FaceEngine
from app.utils.image import crop_fas_context, decode_base64_image


class _FakeAnalyzer:
    """Mock sederhana untuk InsightFace FaceAnalysis._app."""

    def __init__(self, faces: list[object]) -> None:
        self._faces = faces

    def get(self, image: np.ndarray) -> list[object]:
        return self._faces


def test_l2_normalize_valid_vector() -> None:
    vec = np.array([3.0, 4.0] + [0.0] * 510, dtype=np.float32)
    normed = FaceEngine.l2_normalize(vec)
    assert np.isclose(np.linalg.norm(normed), 1.0, atol=1e-6)


@pytest.mark.parametrize(
    "bad_vec",
    [
        np.array([np.nan, 1.0], dtype=np.float32),
        np.array([np.inf, 1.0], dtype=np.float32),
        np.zeros(512, dtype=np.float32),
    ],
)
def test_l2_normalize_rejects_invalid_vectors(bad_vec: np.ndarray) -> None:
    with pytest.raises(AiServiceError) as exc_info:
        FaceEngine.l2_normalize(bad_vec, request_id="req-norm")
    assert exc_info.value.status_code == 422
    assert exc_info.value.error_code == ErrorCode.EMBEDDING_NORM_INVALID.value


def test_compute_centroid_produces_unit_norm() -> None:
    v1 = np.array([1.0, 0.0] + [0.0] * 510, dtype=np.float32)
    v2 = np.array([0.0, 1.0] + [0.0] * 510, dtype=np.float32)
    centroid = FaceEngine.compute_centroid([v1, v2])
    assert centroid.shape == (512,)
    assert np.isclose(np.linalg.norm(centroid), 1.0, atol=1e-6)


def test_detect_and_embed_zero_and_multiple_faces() -> None:
    settings = Settings(internal_api_token="tok")
    engine = FaceEngine(settings)
    img = np.zeros((240, 240, 3), dtype=np.uint8)

    engine._app = _FakeAnalyzer([])  # type: ignore[assignment]
    with pytest.raises(AiServiceError) as exc_zero:
        engine.detect_and_embed(img, min_det_score=0.65, request_id="req-0")
    assert exc_zero.value.status_code == 422
    assert exc_zero.value.error_code == ErrorCode.NO_FACE_DETECTED.value

    face_stub = SimpleNamespace(det_score=0.9)
    engine._app = _FakeAnalyzer([face_stub, face_stub])  # type: ignore[assignment]
    with pytest.raises(AiServiceError) as exc_multi:
        engine.detect_and_embed(img, min_det_score=0.65, request_id="req-2")
    assert exc_multi.value.status_code == 422
    assert exc_multi.value.error_code == ErrorCode.MULTIPLE_FACES.value


def test_detect_and_embed_low_quality() -> None:
    settings = Settings(internal_api_token="tok")
    engine = FaceEngine(settings)
    img = np.zeros((240, 240, 3), dtype=np.uint8)

    low_face = SimpleNamespace(det_score=0.40)
    engine._app = _FakeAnalyzer([low_face])  # type: ignore[assignment]
    with pytest.raises(AiServiceError) as exc_low:
        engine.detect_and_embed(img, min_det_score=0.65, request_id="req-low")
    assert exc_low.value.status_code == 422
    assert exc_low.value.error_code == ErrorCode.LOW_FACE_QUALITY.value


def test_decode_base64_image_validation_and_fas_edge_crop() -> None:
    settings = Settings(internal_api_token="tok", min_image_dimension=64, max_image_dimension=640)

    with pytest.raises(AiServiceError) as exc_bad:
        decode_base64_image("not-valid-base64!!!", settings=settings)
    assert exc_bad.value.error_code == ErrorCode.INVALID_IMAGE.value

    tiny = np.zeros((32, 32, 3), dtype=np.uint8)
    _, tiny_buf = cv2.imencode(".jpg", tiny)
    tiny_b64 = base64.b64encode(tiny_buf.tobytes()).decode("ascii")
    with pytest.raises(AiServiceError) as exc_dim:
        decode_base64_image(tiny_b64, settings=settings)
    assert exc_dim.value.error_code == ErrorCode.INVALID_IMAGE.value

    # Uji crop konteks dekat tepi gambar tidak error dan menghasilkan ukuran (80, 80, 3).
    valid_img = np.zeros((240, 240, 3), dtype=np.uint8)
    crop = crop_fas_context(valid_img, bbox=[0.0, 0.0, 60.0, 80.0], scale=2.7, out_size=80)
    assert crop.shape == (80, 80, 3)
