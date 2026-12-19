# Work Plan 01 — AI Service (`ai_service/`, Google Colab + FastAPI)

Acuan detail: `doc/prd/PRD 3_ AI Service.md` dan `doc/prd/PRD 4 Integrasi Kontrak API Keamanan Audit.md`.

**Milestone Selesai:** `GET /health`, `POST /internal/ai/enroll`, dan `POST /internal/ai/verify` berjalan lewat tunnel HTTPS dan lolos uji `pytest`/Postman (termasuk *spoof*, `0`/`>1` wajah, *version mismatch*, dan `timing_ms`).

## Checklist

- [x] **1.1 Inisialisasi struktur & konfigurasi**
  - Target: `ai_service/requirements.txt`, `.env.example`, `.gitignore` (`models/*.onnx`, `.env`), `app/core/config.py`, `app/core/security.py`, `app/core/errors.py`.
  - Done: Setting env (`MODEL_PACK=buffalo_l`, `INTERNAL_API_TOKEN`, default thresholds), validasi Bearer token internal, handler error JSON seragam PRD 4.
- [x] **1.2 Skema Pydantic v2 & utilitas citra**
  - Target: `app/schemas/contracts.py`, `app/utils/image.py`.
  - Done: Skema ketat enroll/verify (tanpa `company_id`), `geometry` (`bbox`, `landmarks`), `timing_ms`, flag `return_debug_crops: false`; fungsi decode base64, crop konteks lebar FAS, encode debug crops opsional.
- [x] **1.3 Modul CNN *warm-up* (`face_engine` & `anti_spoof`)**
  - Target: `app/services/face_engine.py`, `app/services/anti_spoof.py`, `app/api/deps.py`, `app/main.py`.
  - Done: Load `buffalo_l` (SCRFD + ArcFace) & MiniFASNet ONNX sekali via *lifespan*; expose `GET /health` (`model_version`, `fas_model_version`, `device`).
- [x] **1.4 Orkestrasi `/internal/ai/enroll` & `/internal/ai/verify`**
  - Target: `app/services/enroller.py`, `app/services/verifier.py`, `app/api/routes.py`.
  - Done: Alur `decode -> SCRFD detect/align -> MiniFASNet FAS -> ArcFace embed & L2-norm`; cek `det_score`, `fas_score` (`422 SPOOF_DETECTED`), `model_version` (`409`), re-norm L2, `NaN/Inf` (`422`), zona `ACCEPT`/`SOFT_REJECT`/`REJECT`, `timing_ms` per tahap.
- [x] **1.5 Pengujian unit & baseline**
  - Target: `ai_service/tests/`.
  - Done: Lolos uji `0` wajah, `>1` wajah, `LOW_FACE_QUALITY`, `SPOOF_DETECTED`, `EMBEDDING_NORM_INVALID`, `TEMPLATE_VERSION_MISMATCH`, dan verifikasi `cosine_similarity` + L2-norm.
- [ ] **1.6 Runner Google Colab + Tunnel**
  - Target: `ai_service/colab_runner.ipynb`.
  - Done: Cache model di Google Drive, start `uvicorn` + `ngrok`/`cloudflared`, verifikasi `GET /health` dan request contoh dari lokal via URL tunnel.
