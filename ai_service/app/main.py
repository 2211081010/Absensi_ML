"""Entry point FastAPI AI Service dengan lifespan warm-up CNN dan endpoint /health."""

from contextlib import asynccontextmanager
import os
import time
from typing import AsyncIterator

from fastapi import FastAPI, Request

from app.api.routes import router as internal_router
from app.core.config import get_settings
from app.core.errors import register_exception_handlers
from app.schemas.contracts import HealthResponse
from app.services.anti_spoof import AntiSpoofEngine
from app.services.face_engine import FaceEngine


def _apply_timezone(tz_name: str) -> None:
    """Menerapkan zona waktu proses (efektif penuh di Linux/Colab)."""
    if not tz_name:
        return
    os.environ["TZ"] = tz_name
    if hasattr(time, "tzset"):
        time.tzset()


def create_app(skip_warmup: bool = False) -> FastAPI:
    """Factory FastAPI app agar mudah diuji (skip_warmup=True pada unit test lokal)."""
    settings = get_settings()
    _apply_timezone(settings.timezone)

    @asynccontextmanager
    async def lifespan(fastapi_app: FastAPI) -> AsyncIterator[None]:
        face_engine = FaceEngine(settings)
        anti_spoof_engine = AntiSpoofEngine(settings)

        if not skip_warmup:
            face_engine.warm_up()
            anti_spoof_engine.warm_up()

        fastapi_app.state.face_engine = face_engine
        fastapi_app.state.anti_spoof_engine = anti_spoof_engine
        yield

    fastapi_app = FastAPI(
        title=settings.app_name,
        lifespan=lifespan,
    )
    register_exception_handlers(fastapi_app)
    fastapi_app.include_router(internal_router)

    @fastapi_app.get("/health", response_model=HealthResponse, tags=["health"])
    async def health_check(request: Request) -> HealthResponse:
        face_engine: FaceEngine = request.app.state.face_engine
        anti_spoof_engine: AntiSpoofEngine = request.app.state.anti_spoof_engine
        ready = face_engine.is_ready and anti_spoof_engine.is_ready
        device = face_engine.device if face_engine.is_ready else "cpu"

        return HealthResponse(
            status="ok" if ready else "warming_up",
            model_version=settings.model_version,
            fas_model_version=settings.fas_model_version,
            device=device,
        )

    return fastapi_app


app = create_app()
