"""Konfigurasi environment & default policy untuk AI Service."""

from functools import lru_cache
from pathlib import Path

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    # Identitas layanan
    app_name: str = "Absensi AI Service"
    log_level: str = "INFO"
    timezone: str = "Asia/Jakarta"

    # Autentikasi internal (Laravel -> FastAPI)
    internal_api_token: str = Field(default="")

    # Model CNN Face Recognition (InsightFace)
    model_pack: str = "buffalo_l"
    model_root: str = str(Path.home() / ".insightface")
    model_version: str = "buffalo_l"
    embedding_dim: int = 512
    det_size_width: int = 640
    det_size_height: int = 640

    # Model CNN Passive Anti-Spoofing (MiniFASNet ONNX)
    fas_model_path: str = "models/minifasnet_v2.onnx"
    fas_model_version: str = "minifasnet_v2_onnx"
    fas_scale: float = 2.7
    fas_input_size: int = 80

    # Default policy thresholds (sesuai PRD 4 & attendance_settings)
    default_threshold_accept: float = Field(default=0.50, ge=0.0, le=1.0)
    default_threshold_soft_reject: float = Field(default=0.30, ge=0.0, le=1.0)
    default_threshold_fas: float = Field(default=0.50, ge=0.0, le=1.0)
    default_min_det_score: float = Field(default=0.65, ge=0.0, le=1.0)

    # Batas validasi citra input
    max_image_bytes: int = 512_000
    max_image_dimension: int = 1280
    min_image_dimension: int = 64

    # Runtime
    enable_gpu: bool = True


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Mengembalikan instance Settings singleton (cached)."""
    return Settings()
