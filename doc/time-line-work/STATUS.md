# STATUS.md — Kondisi Terkini Proyek

> Prompt pembuka untuk sesi/akun baru:
> *"Baca `AGENTS.md`, `doc/time-line-work/STATUS.md`, dan 1 file `doc/work-plan/` sesuai tahap aktif. Jangan membaca semua PRD atau memindai seluruh repo. Buat plan standar sesuai AGENTS.md dan tunggu persetujuan saya sebelum mengubah kode."*

- **Terakhir diperbarui:** 2026-12-20
- **Tahap aktif:** **Tahap 1 (`ai_service/`)** — Task 1.5 selesai
- **Work-plan aktif:** `doc/work-plan/01-ai-service.md`

## Selesai
- Revisi dan sinkronisasi penuh PRD 1–4 (`doc/prd/`) untuk *prototype* skripsi CNN + Hybrid Liveness.
- Setup dokumentasi handoff hemat token (`AGENTS.md`, `doc/decisions.md`, `doc/work-plan/01–04`, `STATUS.md`, `LOG.md`).
- **Task 1.1–1.4 (`ai_service/`):** fondasi FastAPI, skema Pydantic v2, utilitas citra, `FaceEngine` (`buffalo_l`), `AntiSpoofEngine` (MiniFASNet ONNX), dan orkestrasi `/health`, `/internal/ai/enroll`, `/internal/ai/verify`.
- **Task 1.5 (`ai_service/tests/`):** **15/15 `pytest` lulus** (`0`/`>1` wajah, `LOW_FACE_QUALITY`, `SPOOF_DETECTED`, `EMBEDDING_NORM_INVALID`, `TEMPLATE_VERSION_MISMATCH`, `ACCEPT`/`SOFT_REJECT`/`REJECT`, L2-norm, dan tolak `company_id`).

## Known Issues / Blocker
- Tidak ada *blocker*. Gunakan `ai_service\.venv\Scripts\python.exe` untuk menjalankan `pytest` lokal.

## Next Action
1. Susun plan standar untuk **Task 1.6** pada `doc/work-plan/01-ai-service.md` (`ai_service/colab_runner.ipynb` — cache model di Google Drive, start `uvicorn` + tunnel HTTPS `ngrok`/`cloudflared`).
2. Setelah Task 1.6 selesai & diverifikasi, lanjut ke **Tahap 2 (`backend_web/`)**.
