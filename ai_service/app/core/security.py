"""Autentikasi Bearer token internal antara Laravel Gateway dan FastAPI."""

import secrets

from fastapi import Header

from app.core.config import get_settings
from app.core.errors import AiServiceError, ErrorCode


def verify_internal_token(
    authorization: str | None = Header(default=None, alias="Authorization"),
) -> None:
    """Memvalidasi header Authorization: Bearer <INTERNAL_API_TOKEN>."""
    settings = get_settings()
    expected = settings.internal_api_token.strip()

    if not expected:
        raise AiServiceError(
            error_code=ErrorCode.UNAUTHENTICATED,
            status_code=401,
            message="INTERNAL_API_TOKEN belum dikonfigurasi pada server AI.",
        )

    if not authorization:
        raise AiServiceError(
            error_code=ErrorCode.UNAUTHENTICATED,
            status_code=401,
            message="Header Authorization tidak ditemukan.",
        )

    parts = authorization.split(" ", 1)
    if len(parts) != 2 or parts[0].lower() != "bearer" or not parts[1].strip():
        raise AiServiceError(
            error_code=ErrorCode.UNAUTHENTICATED,
            status_code=401,
            message="Format header Authorization harus 'Bearer <token>'.",
        )

    provided = parts[1].strip()
    if not secrets.compare_digest(provided, expected):
        raise AiServiceError(
            error_code=ErrorCode.UNAUTHENTICATED,
            status_code=401,
            message="Token internal tidak valid.",
        )
