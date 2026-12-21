"""Uji kontrak endpoint /health, /internal/ai/enroll, dan /internal/ai/verify."""

import base64

import numpy as np
from fastapi.testclient import TestClient

from app.core.errors import ErrorCode
from app.schemas.contracts import FaceGeometry
from app.services.anti_spoof import AntiSpoofResult
from app.services.face_engine import FaceDetectionResult
from tests.conftest import (
    TEST_TOKEN,
    encode_centroid_b64,
    make_unit_vector,
    make_vector_with_cosine,
)

AUTH_HEADER = {"Authorization": f"Bearer {TEST_TOKEN}"}


def _stub_engines(
    client: TestClient,
    sample_geometry: FaceGeometry,
    embedding: np.ndarray,
    det_score: float = 0.92,
    fas_score: float = 0.95,
) -> None:
    """Memasang mock FaceEngine & AntiSpoofEngine pada app.state."""
    aligned = np.zeros((112, 112, 3), dtype=np.uint8)
    fas_crop = np.zeros((80, 80, 3), dtype=np.uint8)

    def _fake_detect(**kwargs: object) -> FaceDetectionResult:
        return FaceDetectionResult(
            det_score=det_score,
            embedding=embedding,
            geometry=sample_geometry,
            aligned_face=aligned if kwargs.get("return_aligned_face") else None,
        )

    def _fake_fas(**kwargs: object) -> AntiSpoofResult:
        return AntiSpoofResult(
            fas_score=fas_score,
            crop_image=fas_crop if kwargs.get("return_crop") else None,
        )

    client.app.state.face_engine.detect_and_embed = _fake_detect  # type: ignore[attr-defined]
    client.app.state.anti_spoof_engine.predict = _fake_fas  # type: ignore[attr-defined]


def test_health_endpoint(client: TestClient) -> None:
    res = client.get("/health")
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "warming_up"
    assert body["model_version"] == "buffalo_l"


def test_internal_endpoints_require_valid_bearer_token(client: TestClient) -> None:
    res_missing = client.post("/internal/ai/enroll", json={})
    assert res_missing.status_code == 401
    assert res_missing.json()["error_code"] == ErrorCode.UNAUTHENTICATED.value

    res_wrong = client.post(
        "/internal/ai/verify",
        headers={"Authorization": "Bearer wrong-token"},
        json={},
    )
    assert res_wrong.status_code == 401
    assert res_wrong.json()["error_code"] == ErrorCode.UNAUTHENTICATED.value


def test_rejects_company_id_in_single_tenant_contract(
    client: TestClient,
    sample_image_b64: str,
    sample_geometry: FaceGeometry,
) -> None:
    _stub_engines(client, sample_geometry, make_unit_vector())
    ref_b64 = encode_centroid_b64(make_unit_vector())
    res = client.post(
        "/internal/ai/verify",
        headers=AUTH_HEADER,
        json={
            "request_id": "req-company",
            "user_id": 1,
            "company_id": 99,
            "liveness": {"active_verified": True},
            "probe": {"image_base64": sample_image_b64},
            "reference_template": {
                "template_id": 1,
                "model_version": "buffalo_l",
                "centroid_base64": ref_b64,
                "norm": 1.0,
            },
        },
    )
    assert res.status_code == 422
    assert res.json()["error_code"] == ErrorCode.VALIDATION_ERROR.value


def test_enroll_success_and_debug_crops_flag(
    client: TestClient,
    sample_image_b64: str,
    sample_geometry: FaceGeometry,
) -> None:
    _stub_engines(client, sample_geometry, make_unit_vector())
    payload = {
        "request_id": "req-enroll-1",
        "user_id": 10,
        "mode": "INITIAL",
        "frames": [
            {"frame_id": "f1", "image_base64": sample_image_b64},
            {"frame_id": "f2", "image_base64": sample_image_b64},
            {"frame_id": "f3", "image_base64": sample_image_b64},
        ],
        "return_debug_crops": False,
    }
    res = client.post("/internal/ai/enroll", headers=AUTH_HEADER, json=payload)
    assert res.status_code == 200
    body = res.json()
    assert body["centroid"]["count"] == 3
    assert abs(body["centroid"]["norm"] - 1.0) < 1e-5
    assert all(item["debug_crops"] is None for item in body["per_frame_summary"])
    assert body["timing_ms"]["total"] >= 0.0

    payload["return_debug_crops"] = True
    res_dbg = client.post("/internal/ai/enroll", headers=AUTH_HEADER, json=payload)
    assert res_dbg.status_code == 200
    assert res_dbg.json()["per_frame_summary"][0]["debug_crops"]["aligned_face_base64"]


def test_enroll_rejects_spoof(
    client: TestClient,
    sample_image_b64: str,
    sample_geometry: FaceGeometry,
) -> None:
    _stub_engines(client, sample_geometry, make_unit_vector(), fas_score=0.20)
    res = client.post(
        "/internal/ai/enroll",
        headers=AUTH_HEADER,
        json={
            "request_id": "req-enroll-spoof",
            "user_id": 10,
            "mode": "RE_ENROLL",
            "frames": [
                {"frame_id": "f1", "image_base64": sample_image_b64},
                {"frame_id": "f2", "image_base64": sample_image_b64},
                {"frame_id": "f3", "image_base64": sample_image_b64},
            ],
        },
    )
    assert res.status_code == 422
    assert res.json()["error_code"] == ErrorCode.SPOOF_DETECTED.value


def test_verify_decision_zones_accept_soft_reject_and_reject(
    client: TestClient,
    sample_image_b64: str,
    sample_geometry: FaceGeometry,
) -> None:
    ref_b64 = encode_centroid_b64(make_unit_vector(index=0))

    def _call_verify(probe_vec: np.ndarray, det_score: float = 0.90) -> dict:
        _stub_engines(client, sample_geometry, probe_vec, det_score=det_score, fas_score=0.90)
        res = client.post(
            "/internal/ai/verify",
            headers=AUTH_HEADER,
            json={
                "request_id": "req-verify-zone",
                "user_id": 10,
                "liveness": {"active_verified": True},
                "probe": {"image_base64": sample_image_b64},
                "reference_template": {
                    "template_id": 1,
                    "model_version": "buffalo_l",
                    "centroid_base64": ref_b64,
                    "norm": 1.0,
                },
            },
        )
        assert res.status_code == 200
        return res.json()

    accept_body = _call_verify(make_vector_with_cosine(0.75))
    assert accept_body["decision"] == "ACCEPT"
    assert accept_body["flags"]["reason_code"] is None

    soft_body = _call_verify(make_vector_with_cosine(0.40), det_score=0.85)
    assert soft_body["decision"] == "SOFT_REJECT"
    assert soft_body["flags"]["suggest_re_enrollment"] is True
    assert soft_body["flags"]["is_outlier_suspect"] is True

    reject_body = _call_verify(make_vector_with_cosine(0.15), det_score=0.85)
    assert reject_body["decision"] == "REJECT"
    assert reject_body["flags"]["reason_code"] == "FACE_MISMATCH"


def test_verify_error_cases_version_mismatch_spoof_and_invalid_centroid(
    client: TestClient,
    sample_image_b64: str,
    sample_geometry: FaceGeometry,
) -> None:
    ref_b64 = encode_centroid_b64(make_unit_vector())
    _stub_engines(client, sample_geometry, make_unit_vector(), fas_score=0.90)

    res_ver = client.post(
        "/internal/ai/verify",
        headers=AUTH_HEADER,
        json={
            "request_id": "req-ver",
            "user_id": 10,
            "liveness": {"active_verified": True},
            "probe": {"image_base64": sample_image_b64},
            "reference_template": {
                "template_id": 1,
                "model_version": "buffalo_s",
                "centroid_base64": ref_b64,
                "norm": 1.0,
            },
        },
    )
    assert res_ver.status_code == 409
    assert res_ver.json()["error_code"] == ErrorCode.TEMPLATE_VERSION_MISMATCH.value

    bad_len_b64 = base64.b64encode(b"\x00" * 32).decode("ascii")
    res_bad_centroid = client.post(
        "/internal/ai/verify",
        headers=AUTH_HEADER,
        json={
            "request_id": "req-bad-c",
            "user_id": 10,
            "liveness": {"active_verified": True},
            "probe": {"image_base64": sample_image_b64},
            "reference_template": {
                "template_id": 1,
                "model_version": "buffalo_l",
                "centroid_base64": bad_len_b64,
                "norm": 1.0,
            },
        },
    )
    assert res_bad_centroid.status_code == 422
    assert res_bad_centroid.json()["error_code"] == ErrorCode.EMBEDDING_NORM_INVALID.value

    _stub_engines(
        client,
        sample_geometry,
        make_vector_with_cosine(0.68),
        det_score=0.89,
        fas_score=0.10,
    )
    res_spoof = client.post(
        "/internal/ai/verify",
        headers=AUTH_HEADER,
        json={
            "request_id": "req-spoof",
            "user_id": 10,
            "liveness": {"active_verified": True},
            "probe": {"image_base64": sample_image_b64},
            "reference_template": {
                "template_id": 1,
                "model_version": "buffalo_l",
                "centroid_base64": ref_b64,
                "norm": 1.0,
            },
            "return_debug_crops": False,
        },
    )
    assert res_spoof.status_code == 422
    spoof_body = res_spoof.json()
    assert spoof_body["error_code"] == ErrorCode.SPOOF_DETECTED.value
    spoof_details = spoof_body["details"]
    assert spoof_details["fas_score"] == 0.1
    assert spoof_details["det_score"] == 0.89
    assert abs(spoof_details["cosine_similarity"] - 0.68) < 1e-3
    assert spoof_details["model_version"] == "buffalo_l"
    assert spoof_details["fas_model_version"] == "minifasnet_v2_onnx"
    assert "total" in spoof_details["timing_ms"]
    assert "debug_crops" not in spoof_details

    res_spoof_dbg = client.post(
        "/internal/ai/verify",
        headers=AUTH_HEADER,
        json={
            "request_id": "req-spoof-dbg",
            "user_id": 10,
            "liveness": {"active_verified": True},
            "probe": {"image_base64": sample_image_b64},
            "reference_template": {
                "template_id": 1,
                "model_version": "buffalo_l",
                "centroid_base64": ref_b64,
                "norm": 1.0,
            },
            "return_debug_crops": True,
        },
    )
    assert res_spoof_dbg.status_code == 422
    dbg_details = res_spoof_dbg.json()["details"]
    assert dbg_details["debug_crops"]["fas_crop_base64"]
    assert dbg_details["debug_crops"]["aligned_face_base64"]
