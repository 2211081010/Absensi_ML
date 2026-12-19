# STATUS.md — Kondisi Terkini Proyek

> Prompt pembuka untuk sesi/akun baru:
> *"Baca `AGENTS.md`, `doc/time-line-work/STATUS.md`, dan 1 file `doc/work-plan/` sesuai tahap aktif. Jangan membaca semua PRD atau memindai seluruh repo. Buat plan standar sesuai AGENTS.md dan tunggu persetujuan saya sebelum mengubah kode."*

- **Terakhir diperbarui:** 2026-12-20
- **Tahap aktif:** **Tahap 2 (`backend_web/`)** — Task 2.3 selesai *(Task 1.6 `colab_runner.ipynb` masih `[ ]` untuk sesi Colab)*
- **Work-plan aktif:** `doc/work-plan/02-backend-web.md`

## Selesai
- **Tahap 1 (`ai_service/`, Tasks 1.1–1.5):** FastAPI (`buffalo_l` + MiniFASNet ONNX), `/health`, `/internal/ai/enroll`, `/internal/ai/verify`, dan **15/15 `pytest` lulus**.
- **Task 2.1–2.2 (`backend_web/`):** Laravel 12 + Sanctum + Spatie + Livewire/Volt + Flux + Breeze, PostgreSQL `absensi_wajah`, 7 Enums, 7 migrasi inti, 7 Model, dan 3 Seeder.
- **Task 2.3 (`backend_web/`):** `ApiException` + JSON error renderer PRD 4, `AiServiceClient` (`504 SERVICE_TIMEOUT`), `AttendancePolicy` (`work_days`, `holidays`, `on_time`/`late`/`early_leave`), `AuditLogger`, dan `IdempotencyNonceMiddleware`. **26/26 PHPUnit tests lulus** & verifikasi tinker (`late early_leave 504 SERVICE_TIMEOUT`) sukses.

## Known Issues / Blocker
- Tidak ada *blocker*. Jalankan perintah Artisan yang mengakses PostgreSQL (`127.0.0.1:5434`) di luar sandbox bila port lokal terblokir.

## Next Action
1. Susun plan standar untuk **Task 2.4** pada `doc/work-plan/02-backend-web.md` (API Mobile di `app/Http/Controllers/Api/`, `Requests/Api/`, `Resources/Api/` untuk `auth/login`, `auth/logout`, `me/status`, `session/challenge`, `face/enroll`, `attendance/submit`, `attendance/history`, `attendance/{id}/request-review`).
2. Setelah disetujui, implementasikan Task 2.4 lalu lanjut ke Task 2.5 (Web Admin Flux + Livewire).
