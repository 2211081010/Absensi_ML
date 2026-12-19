"""Custom exception dan handler respons error JSON seragam sesuai PRD 4."""

import logging
from enum import Enum
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

logger = logging.getLogger(__name__)


class ErrorCode(str, Enum):
    UNAUTHENTICATED = "UNAUTHENTICATED"
    TEMPLATE_VERSION_MISMATCH = "TEMPLATE_VERSION_MISMATCH"
    NO_FACE_DETECTED = "NO_FACE_DETECTED"
    MULTIPLE_FACES = "MULTIPLE_FACES"
    LOW_FACE_QUALITY = "LOW_FACE_QUALITY"
    SPOOF_DETECTED = "SPOOF_DETECTED"
    EMBEDDING_NORM_INVALID = "EMBEDDING_NORM_INVALID"
    INVALID_IMAGE = "INVALID_IMAGE"
    VALIDATION_ERROR = "VALIDATION_ERROR"
    INTERNAL_ERROR = "INTERNAL_ERROR"


class AiServiceError(Exception):
    """Exception terstruktur yang langsung dipetakan ke respons JSON seragam."""

    def __init__(
        self,
        error_code: ErrorCode | str,
        status_code: int,
        message: str,
        request_id: str | None = None,
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.error_code = error_code.value if isinstance(error_code, ErrorCode) else str(error_code)
        self.status_code = status_code
        self.message = message
        self.request_id = request_id
        self.details = details or {}


def _build_error_payload(
    error_code: str,
    message: str,
    request_id: str | None = None,
    details: dict[str, Any] | None = None,
) -> dict[str, Any]:
    return {
        "error_code": error_code,
        "message": message,
        "request_id": request_id,
        "details": details or {},
    }


def register_exception_handlers(app: FastAPI) -> None:
    """Mendaftarkan exception handler global agar seluruh error berformat seragam."""

    @app.exception_handler(AiServiceError)
    async def handle_ai_service_error(request: Request, exc: AiServiceError) -> JSONResponse:
        req_id = exc.request_id or request.headers.get("X-Request-Id")
        return JSONResponse(
            status_code=exc.status_code,
            content=_build_error_payload(
                error_code=exc.error_code,
                message=exc.message,
                request_id=req_id,
                details=exc.details,
            ),
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(
        request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        req_id = request.headers.get("X-Request-Id")
        sanitized_errors = [
            {
                "loc": list(err.get("loc", ())),
                "msg": err.get("msg", ""),
                "type": err.get("type", ""),
            }
            for err in exc.errors()
        ]
        return JSONResponse(
            status_code=422,
            content=_build_error_payload(
                error_code=ErrorCode.VALIDATION_ERROR.value,
                message="Payload permintaan tidak valid.",
                request_id=req_id,
                details={"errors": sanitized_errors},
            ),
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(request: Request, exc: Exception) -> JSONResponse:
        req_id = request.headers.get("X-Request-Id")
        # Hanya catat tipe exception agar tidak pernah membocorkan base64/embedding ke log.
        logger.error("Unhandled error [%s] request_id=%s", type(exc).__name__, req_id)
        return JSONResponse(
            status_code=500,
            content=_build_error_payload(
                error_code=ErrorCode.INTERNAL_ERROR.value,
                message="Terjadi kesalahan internal pada AI Service.",
                request_id=req_id,
            ),
        )
