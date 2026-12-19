"""Fixtures bersama untuk pengujian unit dan endpoint FastAPI ai_service."""

import base64
import sys
from pathlib import Path
from typing import Iterator

import cv2
import numpy as np
import pytest
from fastapi.testclient import TestClient

# Pastikan root ai_service ada di sys.path saat pytest dijalankan dari root workspace.
AI_SERVICE_ROOT = Path(__file__).resolve().parents[1]
if str(AI_SERVICE_ROOT) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_ROOT))

from app.core.config import get_settings
from app.main import create_app
from app.schemas.contracts import FaceGeometry
from app.services.face_engine import FaceEngine

TEST_TOKEN = "pytest-internal-secret-token"


def make_unit_vector(dim: int = 512, index: int = 0) -> np.ndarray:
    """Membuat vektor basis L2-normalized berdimensi dim."""
    vec = np.zeros(dim, dtype=np.float32)
    vec[index] = 1.0
    return vec


def make_vector_with_cosine(target_cos: float, dim: int = 512) -> np.ndarray:
    """Membuat vektor unit yang memiliki cosine similarity tepat sebesar target_cos terhadap e_0."""
    vec = np.zeros(dim, dtype=np.float32)
    vec[0] = float(target_cos)
    vec[1] = float(np.sqrt(max(0.0, 1.0 - target_cos * target_cos)))
    return FaceEngine.l2_normalize(vec)


def encode_centroid_b64(vec: np.ndarray) -> str:
    """Mengubah vektor float32 menjadi base64 little-endian."""
    return base64.b64encode(vec.astype("<f4").tobytes()).decode("ascii")


@pytest.fixture
def sample_image_b64() -> str:
    """Menghasilkan gambar JPEG 240x240 base64 untuk input uji."""
    img = np.full((240, 240, 3), 128, dtype=np.uint8)
    ok, buf = cv2.imencode(".jpg", img)
    assert ok
    return base64.b64encode(buf.tobytes()).decode("ascii")


@pytest.fixture
def sample_geometry() -> FaceGeometry:
    """Geometri wajah contoh (bbox + 5 titik landmark)."""
    return FaceGeometry(
        bbox=[40.0, 40.0, 180.0, 180.0],
        landmarks=[
            [70.0, 80.0],
            [140.0, 80.0],
            [105.0, 110.0],
            [80.0, 140.0],
            [130.0, 140.0],
        ],
    )


@pytest.fixture
def client(monkeypatch: pytest.MonkeyPatch) -> Iterator[TestClient]:
    """TestClient FastAPI dengan skip_warmup=True dan INTERNAL_API_TOKEN terkonfigurasi."""
    monkeypatch.setenv("INTERNAL_API_TOKEN", TEST_TOKEN)
    get_settings.cache_clear()

    app = create_app(skip_warmup=True)
    with TestClient(app) as test_client:
        yield test_client

    get_settings.cache_clear()
