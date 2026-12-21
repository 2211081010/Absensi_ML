"""Orkestrasi endpoint POST /internal/ai/verify."""

import base64
import binascii
import time

import numpy as np

from app.core.config import Settings
from app.core.errors import AiServiceError, ErrorCode
from app.schemas.contracts import (
    DebugCrops,
    FasInfo,
    ModelInfo,
    TimingMs,
    VerifyFlags,
    VerifyRequest,
    VerifyResponse,
    VerifyScores,
)
from app.services.anti_spoof import AntiSpoofEngine
from app.services.face_engine import FaceEngine
from app.utils.image import decode_base64_image, encode_bgr_to_base64


def _decode_reference_centroid(
    centroid_b64: str,
    embedding_dim: int,
    request_id: str,
) -> np.ndarray:
    """Decode centroid float32 base64 lalu re-normalisasi L2."""
    try:
        raw = base64.b64decode(centroid_b64.strip(), validate=True)
    except (binascii.Error, ValueError) as exc:
        raise AiServiceError(
            error_code=ErrorCode.EMBEDDING_NORM_INVALID,
            status_code=422,
            message="Format base64 centroid referensi tidak valid.",
            request_id=request_id,
        ) from exc

    expected_bytes = embedding_dim * 4
    if len(raw) != expected_bytes:
        raise AiServiceError(
            error_code=ErrorCode.EMBEDDING_NORM_INVALID,
            status_code=422,
            message=f"Panjang byte centroid ({len(raw)}) tidak sesuai ({expected_bytes}).",
            request_id=request_id,
        )

    vec = np.frombuffer(raw, dtype="<f4").copy()
    return FaceEngine.l2_normalize(vec, request_id=request_id)


def verify_face(
    payload: VerifyRequest,
    face_engine: FaceEngine,
    anti_spoof_engine: AntiSpoofEngine,
    settings: Settings,
) -> VerifyResponse:
    """Memverifikasi probe terhadap template referensi dengan Hybrid Liveness & decision zones."""
    t_total_start = time.perf_counter()

    if payload.reference_template.model_version != settings.model_version:
        raise AiServiceError(
            error_code=ErrorCode.TEMPLATE_VERSION_MISMATCH,
            status_code=409,
            message="Versi model template referensi tidak cocok dengan versi aktif.",
            request_id=payload.request_id,
            details={
                "template_version": payload.reference_template.model_version,
                "active_version": settings.model_version,
            },
        )

    ref_centroid = _decode_reference_centroid(
        centroid_b64=payload.reference_template.centroid_base64,
        embedding_dim=settings.embedding_dim,
        request_id=payload.request_id,
    )

    t0 = time.perf_counter()
    probe_image = decode_base64_image(
        payload.probe.image_base64,
        settings=settings,
        request_id=payload.request_id,
    )
    decode_ms = (time.perf_counter() - t0) * 1000.0

    t1 = time.perf_counter()
    try:
        detection = face_engine.detect_and_embed(
            image=probe_image,
            min_det_score=payload.policy.min_det_score,
            request_id=payload.request_id,
            return_aligned_face=payload.return_debug_crops,
        )
    except AiServiceError as exc:
        detect_align_ms = (time.perf_counter() - t1) * 1000.0
        total_ms = (time.perf_counter() - t_total_start) * 1000.0
        enriched = dict(exc.details or {})
        enriched.setdefault("model_version", settings.model_version)
        enriched.setdefault("fas_model_version", settings.fas_model_version)
        enriched.setdefault(
            "timing_ms",
            {
                "decode": round(decode_ms, 2),
                "detect_align": round(detect_align_ms, 2),
                "fas": 0.0,
                "embed": 0.0,
                "total": round(total_ms, 2),
            },
        )
        exc.details = enriched
        raise
    detect_align_ms = (time.perf_counter() - t1) * 1000.0

    t2 = time.perf_counter()
    fas_result = anti_spoof_engine.predict(
        image=probe_image,
        bbox=detection.geometry.bbox,
        return_crop=payload.return_debug_crops,
    )
    fas_ms = (time.perf_counter() - t2) * 1000.0

    t3 = time.perf_counter()
    probe_emb = face_engine.l2_normalize(detection.embedding, request_id=payload.request_id)
    cos_sim = float(np.clip(np.dot(probe_emb, ref_centroid), -1.0, 1.0))
    embed_ms = (time.perf_counter() - t3) * 1000.0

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

    total_ms = (time.perf_counter() - t_total_start) * 1000.0
    timing = TimingMs(
        decode=round(decode_ms, 2),
        detect_align=round(detect_align_ms, 2),
        fas=round(fas_ms, 2),
        embed=round(embed_ms, 2),
        total=round(total_ms, 2),
    )

    if fas_result.fas_score < payload.policy.threshold_fas:
        spoof_details: dict[str, object] = {
            "fas_score": round(fas_result.fas_score, 4),
            "threshold_fas": payload.policy.threshold_fas,
            "det_score": round(detection.det_score, 4),
            "cosine_similarity": round(cos_sim, 4),
            "model_version": settings.model_version,
            "fas_model_version": settings.fas_model_version,
            "timing_ms": timing.model_dump(),
        }
        if debug_crops is not None:
            spoof_details["debug_crops"] = debug_crops.model_dump()
        raise AiServiceError(
            error_code=ErrorCode.SPOOF_DETECTED,
            status_code=422,
            message="Wajah terindikasi spoof oleh modul anti-spoofing.",
            request_id=payload.request_id,
            details=spoof_details,
        )

    if cos_sim >= payload.policy.threshold_accept:
        decision = "ACCEPT"
        flags = VerifyFlags()
    elif cos_sim >= payload.policy.threshold_soft_reject:
        decision = "SOFT_REJECT"
        flags = VerifyFlags(
            is_outlier_suspect=detection.det_score >= 0.75,
            suggest_re_enrollment=True,
            reason_code="BORDERLINE_SCORE",
        )
    else:
        decision = "REJECT"
        flags = VerifyFlags(
            is_outlier_suspect=detection.det_score >= 0.80,
            suggest_re_enrollment=False,
            reason_code="FACE_MISMATCH",
        )

    return VerifyResponse(
        decision=decision,
        scores=VerifyScores(
            cosine_similarity=round(cos_sim, 4),
            fas_score=round(fas_result.fas_score, 4),
            det_score=round(detection.det_score, 4),
        ),
        geometry=detection.geometry,
        flags=flags,
        model_info=ModelInfo(
            name=settings.model_pack,
            version=settings.model_version,
            embedding_dim=settings.embedding_dim,
        ),
        fas_info=FasInfo(
            name="MiniFASNet",
            version=settings.fas_model_version,
        ),
        timing_ms=timing,
        debug_crops=debug_crops,
    )
