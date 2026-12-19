"""Orkestrasi endpoint POST /internal/ai/enroll."""

import base64
import time

import numpy as np

from app.core.config import Settings
from app.core.errors import AiServiceError, ErrorCode
from app.schemas.contracts import (
    CentroidPayload,
    DebugCrops,
    EnrollRequest,
    EnrollResponse,
    FasInfo,
    FrameSummary,
    ModelInfo,
    TimingMs,
)
from app.services.anti_spoof import AntiSpoofEngine
from app.services.face_engine import FaceEngine
from app.utils.image import decode_base64_image, encode_bgr_to_base64


def enroll_faces(
    payload: EnrollRequest,
    face_engine: FaceEngine,
    anti_spoof_engine: AntiSpoofEngine,
    settings: Settings,
) -> EnrollResponse:
    """Memvalidasi 3-5 frame (deteksi, FAS, ArcFace) lalu membentuk centroid L2-normalized."""
    t_total_start = time.perf_counter()
    decode_ms = 0.0
    detect_align_ms = 0.0
    fas_ms = 0.0
    embed_ms = 0.0

    embeddings: list[np.ndarray] = []
    summaries: list[FrameSummary] = []

    for frame in payload.frames:
        t0 = time.perf_counter()
        image = decode_base64_image(
            frame.image_base64,
            settings=settings,
            request_id=payload.request_id,
        )
        decode_ms += (time.perf_counter() - t0) * 1000.0

        t1 = time.perf_counter()
        detection = face_engine.detect_and_embed(
            image=image,
            min_det_score=payload.policy.min_det_score,
            request_id=payload.request_id,
            return_aligned_face=payload.return_debug_crops,
        )
        detect_align_ms += (time.perf_counter() - t1) * 1000.0

        t2 = time.perf_counter()
        fas_result = anti_spoof_engine.predict(
            image=image,
            bbox=detection.geometry.bbox,
            return_crop=payload.return_debug_crops,
        )
        fas_ms += (time.perf_counter() - t2) * 1000.0

        if fas_result.fas_score < payload.policy.threshold_fas:
            raise AiServiceError(
                error_code=ErrorCode.SPOOF_DETECTED,
                status_code=422,
                message=f"Frame '{frame.frame_id}' terindikasi spoof.",
                request_id=payload.request_id,
                details={
                    "frame_id": frame.frame_id,
                    "fas_score": round(fas_result.fas_score, 4),
                    "threshold_fas": payload.policy.threshold_fas,
                },
            )

        debug_crops: DebugCrops | None = None
        if payload.return_debug_crops:
            debug_crops = DebugCrops(
                fas_crop_base64=(
                    encode_bgr_to_base64(fas_result.crop_image)
                    if fas_result.crop_image is not None
                    else None
                ),
                aligned_face_base64=(
                    encode_bgr_to_base64(detection.aligned_face)
                    if detection.aligned_face is not None
                    else None
                ),
            )

        embeddings.append(detection.embedding)
        summaries.append(
            FrameSummary(
                frame_id=frame.frame_id,
                det_score=round(detection.det_score, 4),
                fas_score=round(fas_result.fas_score, 4),
                geometry=detection.geometry,
                debug_crops=debug_crops,
            )
        )

    t3 = time.perf_counter()
    centroid = face_engine.compute_centroid(embeddings, request_id=payload.request_id)
    centroid_b64 = base64.b64encode(centroid.astype("<f4").tobytes()).decode("ascii")
    embed_ms += (time.perf_counter() - t3) * 1000.0

    total_ms = (time.perf_counter() - t_total_start) * 1000.0

    return EnrollResponse(
        model_info=ModelInfo(
            name=settings.model_pack,
            version=settings.model_version,
            embedding_dim=settings.embedding_dim,
        ),
        fas_info=FasInfo(
            name="MiniFASNet",
            version=settings.fas_model_version,
        ),
        centroid=CentroidPayload(
            float32_base64=centroid_b64,
            norm=round(float(np.linalg.norm(centroid)), 6),
            count=len(embeddings),
        ),
        per_frame_summary=summaries,
        timing_ms=TimingMs(
            decode=round(decode_ms, 2),
            detect_align=round(detect_align_ms, 2),
            fas=round(fas_ms, 2),
            embed=round(embed_ms, 2),
            total=round(total_ms, 2),
        ),
    )
