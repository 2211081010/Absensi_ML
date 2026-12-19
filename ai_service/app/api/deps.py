"""Dependency injection FastAPI untuk mengambil engine singleton dari app.state."""

from fastapi import Request

from app.services.anti_spoof import AntiSpoofEngine
from app.services.face_engine import FaceEngine


def get_face_engine(request: Request) -> FaceEngine:
    """Mengambil instance FaceEngine yang sudah di-warm_up dari app.state."""
    return request.app.state.face_engine


def get_anti_spoof_engine(request: Request) -> AntiSpoofEngine:
    """Mengambil instance AntiSpoofEngine yang sudah di-warm_up dari app.state."""
    return request.app.state.anti_spoof_engine
