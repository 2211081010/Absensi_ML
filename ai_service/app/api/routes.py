"""Router internal AI Service untuk enrollment dan verifikasi wajah."""

from fastapi import APIRouter, Depends

from app.api.deps import get_anti_spoof_engine, get_face_engine
from app.core.config import Settings, get_settings
from app.core.security import verify_internal_token
from app.schemas.contracts import (
    EnrollRequest,
    EnrollResponse,
    VerifyRequest,
    VerifyResponse,
)
from app.services.anti_spoof import AntiSpoofEngine
from app.services.enroller import enroll_faces
from app.services.face_engine import FaceEngine
from app.services.verifier import verify_face

router = APIRouter(
    prefix="/internal/ai",
    tags=["internal-ai"],
    dependencies=[Depends(verify_internal_token)],
)


@router.post("/enroll", response_model=EnrollResponse)
async def internal_enroll(
    payload: EnrollRequest,
    face_engine: FaceEngine = Depends(get_face_engine),
    anti_spoof_engine: AntiSpoofEngine = Depends(get_anti_spoof_engine),
    settings: Settings = Depends(get_settings),
) -> EnrollResponse:
    """Mengekstrak embedding 3-5 frame, memvalidasi FAS, dan membentuk centroid."""
    return enroll_faces(
        payload=payload,
        face_engine=face_engine,
        anti_spoof_engine=anti_spoof_engine,
        settings=settings,
    )


@router.post("/verify", response_model=VerifyResponse)
async def internal_verify(
    payload: VerifyRequest,
    face_engine: FaceEngine = Depends(get_face_engine),
    anti_spoof_engine: AntiSpoofEngine = Depends(get_anti_spoof_engine),
    settings: Settings = Depends(get_settings),
) -> VerifyResponse:
    """Memverifikasi probe terhadap centroid referensi dan mengembalikan zona keputusan."""
    return verify_face(
        payload=payload,
        face_engine=face_engine,
        anti_spoof_engine=anti_spoof_engine,
        settings=settings,
    )
