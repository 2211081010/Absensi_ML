"""Skema kontrak Pydantic v2 untuk endpoint internal AI Service (single-tenant)."""

from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class StrictInputModel(BaseModel):
    """Base model input yang menolak field tak dikenal (termasuk company_id)."""

    model_config = ConfigDict(extra="forbid")


# ---------------------------------------------------------------------------
# Sub-model bersama
# ---------------------------------------------------------------------------


class ModelInfo(BaseModel):
    name: str
    version: str
    embedding_dim: int


class FasInfo(BaseModel):
    name: str
    version: str


class FaceGeometry(BaseModel):
    bbox: list[float] = Field(min_length=4, max_length=4)
    landmarks: list[list[float]] = Field(min_length=5, max_length=5)


class TimingMs(BaseModel):
    decode: float = Field(ge=0.0)
    detect_align: float = Field(ge=0.0)
    fas: float = Field(ge=0.0)
    embed: float = Field(ge=0.0)
    total: float = Field(ge=0.0)


class DebugCrops(BaseModel):
    fas_crop_base64: str | None = None
    aligned_face_base64: str | None = None


# ---------------------------------------------------------------------------
# GET /health
# ---------------------------------------------------------------------------


class HealthResponse(BaseModel):
    status: Literal["ok", "warming_up"]
    model_version: str
    fas_model_version: str
    device: Literal["cuda", "cpu"]


# ---------------------------------------------------------------------------
# POST /internal/ai/enroll
# ---------------------------------------------------------------------------


class FrameQuality(StrictInputModel):
    blur_score: float | None = None
    yaw_deg: float | None = None
    pitch_deg: float | None = None


class EnrollFrameInput(StrictInputModel):
    frame_id: str = Field(min_length=1, max_length=64)
    image_base64: str = Field(min_length=16)
    quality: FrameQuality | None = None


class EnrollPolicy(StrictInputModel):
    threshold_fas: float = Field(default=0.50, ge=0.0, le=1.0)
    min_det_score: float = Field(default=0.65, ge=0.0, le=1.0)


class EnrollRequest(StrictInputModel):
    request_id: str = Field(min_length=1, max_length=128)
    user_id: int | str
    mode: Literal["INITIAL", "RE_ENROLL"]
    frames: list[EnrollFrameInput] = Field(min_length=3, max_length=5)
    policy: EnrollPolicy = Field(default_factory=EnrollPolicy)
    return_debug_crops: bool = False


class CentroidPayload(BaseModel):
    float32_base64: str
    norm: float
    count: int


class FrameSummary(BaseModel):
    frame_id: str
    det_score: float
    fas_score: float
    geometry: FaceGeometry
    debug_crops: DebugCrops | None = None


class EnrollResponse(BaseModel):
    model_info: ModelInfo
    fas_info: FasInfo
    centroid: CentroidPayload
    per_frame_summary: list[FrameSummary]
    timing_ms: TimingMs


# ---------------------------------------------------------------------------
# POST /internal/ai/verify
# ---------------------------------------------------------------------------


class LivenessInput(StrictInputModel):
    active_verified: bool
    challenge_type: str | None = None
    nonce: str | None = None


class ProbeInput(StrictInputModel):
    image_base64: str = Field(min_length=16)
    captured_at: str | None = None


class ReferenceTemplateInput(StrictInputModel):
    template_id: int | str
    model_version: str = Field(min_length=1)
    centroid_base64: str = Field(min_length=16)
    norm: float = Field(default=1.0, gt=0.0)


class VerifyPolicy(StrictInputModel):
    threshold_accept: float = Field(default=0.50, ge=0.0, le=1.0)
    threshold_soft_reject: float = Field(default=0.30, ge=0.0, le=1.0)
    threshold_fas: float = Field(default=0.50, ge=0.0, le=1.0)
    min_det_score: float = Field(default=0.65, ge=0.0, le=1.0)


class VerifyRequest(StrictInputModel):
    request_id: str = Field(min_length=1, max_length=128)
    user_id: int | str
    liveness: LivenessInput
    probe: ProbeInput
    reference_template: ReferenceTemplateInput
    policy: VerifyPolicy = Field(default_factory=VerifyPolicy)
    return_debug_crops: bool = False


class VerifyScores(BaseModel):
    cosine_similarity: float
    fas_score: float
    det_score: float


class VerifyFlags(BaseModel):
    is_outlier_suspect: bool = False
    suggest_re_enrollment: bool = False
    reason_code: str | None = None


class VerifyResponse(BaseModel):
    decision: Literal["ACCEPT", "SOFT_REJECT", "REJECT"]
    scores: VerifyScores
    geometry: FaceGeometry
    flags: VerifyFlags
    model_info: ModelInfo
    fas_info: FasInfo
    timing_ms: TimingMs
    debug_crops: DebugCrops | None = None
