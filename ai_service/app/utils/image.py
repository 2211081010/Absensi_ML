"""Utilitas pemrosesan citra: decode base64, crop konteks lebar FAS, dan debug encoding."""

import base64
import binascii
from typing import Sequence

import cv2
import numpy as np

from app.core.config import Settings
from app.core.errors import AiServiceError, ErrorCode


def decode_base64_image(
    image_base64: str,
    settings: Settings,
    request_id: str | None = None,
) -> np.ndarray:
    """Decode string base64 (opsional data URI) menjadi citra BGR numpy dengan validasi ukuran."""
    raw_b64 = image_base64.strip()
    if "," in raw_b64 and raw_b64.lower().startswith("data:image/"):
        raw_b64 = raw_b64.split(",", 1)[1].strip()

    try:
        img_bytes = base64.b64decode(raw_b64, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise AiServiceError(
            error_code=ErrorCode.INVALID_IMAGE,
            status_code=422,
            message="Format base64 gambar tidak valid.",
            request_id=request_id,
        ) from exc

    if len(img_bytes) == 0 or len(img_bytes) > settings.max_image_bytes:
        raise AiServiceError(
            error_code=ErrorCode.INVALID_IMAGE,
            status_code=422,
            message=f"Ukuran gambar harus 1..{settings.max_image_bytes} byte.",
            request_id=request_id,
            details={"byte_size": len(img_bytes)},
        )

    np_buf = np.frombuffer(img_bytes, dtype=np.uint8)
    image = cv2.imdecode(np_buf, cv2.IMREAD_COLOR)
    if image is None:
        raise AiServiceError(
            error_code=ErrorCode.INVALID_IMAGE,
            status_code=422,
            message="Data gambar korup atau format tidak didukung.",
            request_id=request_id,
        )

    height, width = image.shape[:2]
    min_dim = settings.min_image_dimension
    max_dim = settings.max_image_dimension
    if min(height, width) < min_dim or max(height, width) > max_dim:
        raise AiServiceError(
            error_code=ErrorCode.INVALID_IMAGE,
            status_code=422,
            message=f"Resolusi gambar ({width}x{height}) di luar rentang {min_dim}..{max_dim} px.",
            request_id=request_id,
            details={"width": width, "height": height},
        )

    return image


def crop_fas_context(
    image: np.ndarray,
    bbox: Sequence[float],
    scale: float = 2.7,
    out_size: int = 80,
) -> np.ndarray:
    """Crop area konteks lebar di sekitar bbox wajah untuk input CNN MiniFASNet."""
    img_h, img_w = image.shape[:2]
    x1, y1, x2, y2 = [float(v) for v in bbox[:4]]

    box_w = max(x2 - x1, 1.0)
    box_h = max(y2 - y1, 1.0)
    cx = (x1 + x2) / 2.0
    cy = (y1 + y2) / 2.0

    # Skala konteks mengikuti konvensi Silent-Face-Anti-Spoofing agar tepi layar/kertas ikut terbaca.
    new_w = box_w * scale
    new_h = box_h * scale
    side = max(new_w, new_h)

    crop_x1 = int(round(cx - side / 2.0))
    crop_y1 = int(round(cy - side / 2.0))
    crop_x2 = int(round(cx + side / 2.0))
    crop_y2 = int(round(cy + side / 2.0))

    # Hitung padding jika kotak konteks melewati batas tepi gambar.
    pad_left = max(0, -crop_x1)
    pad_top = max(0, -crop_y1)
    pad_right = max(0, crop_x2 - img_w)
    pad_bottom = max(0, crop_y2 - img_h)

    src_x1 = max(0, crop_x1)
    src_y1 = max(0, crop_y1)
    src_x2 = min(img_w, crop_x2)
    src_y2 = min(img_h, crop_y2)

    patch = image[src_y1:src_y2, src_x1:src_x2]
    if pad_left or pad_top or pad_right or pad_bottom:
        patch = cv2.copyMakeBorder(
            patch,
            pad_top,
            pad_bottom,
            pad_left,
            pad_right,
            borderType=cv2.BORDER_REPLICATE,
        )

    return cv2.resize(patch, (out_size, out_size), interpolation=cv2.INTER_LINEAR)


def encode_bgr_to_base64(image: np.ndarray, quality: int = 90) -> str:
    """Encode citra BGR menjadi string JPEG base64 (khusus return_debug_crops=True)."""
    ok, buf = cv2.imencode(".jpg", image, [int(cv2.IMWRITE_JPEG_QUALITY), quality])
    if not ok:
        raise ValueError("Gagal encode citra debug ke JPEG.")
    return base64.b64encode(buf.tobytes()).decode("ascii")
