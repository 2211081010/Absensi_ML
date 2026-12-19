# STATUS.md — Kondisi Terkini Proyek

> Prompt pembuka untuk sesi/akun baru:
> *"Baca `AGENTS.md`, `doc/time-line-work/STATUS.md`, dan 1 file `doc/work-plan/` sesuai tahap aktif. Jangan membaca semua PRD atau memindai seluruh repo. Buat plan standar sesuai AGENTS.md dan tunggu persetujuan saya sebelum mengubah kode."*

- **Terakhir diperbarui:** 2026-12-20
- **Tahap aktif:** **Tahap 2 (`backend_web/`)** — Task 2.2 selesai *(Task 1.6 `colab_runner.ipynb` masih `[ ]` untuk sesi Colab)*
- **Work-plan aktif:** `doc/work-plan/02-backend-web.md`

## Selesai
- **Tahap 1 (`ai_service/`, Tasks 1.1–1.5):** FastAPI (`buffalo_l` + MiniFASNet ONNX), `/health`, `/internal/ai/enroll`, `/internal/ai/verify`, dan **15/15 `pytest` lulus**.
- **Task 2.1 (`backend_web/`):** Laravel 12 + Sanctum + Spatie Permission + Livewire/Volt + Flux + Laravel Breeze (`livewire` stack), aset Vite, dan koneksi PostgreSQL `absensi_wajah` (`127.0.0.1:5434`).
- **Task 2.2 (`backend_web/`):** 7 Enums, 7 migrasi inti (`attendance_settings`, `holidays`, `face_templates`, `face_template_samples`, `attendance_events`, `audit_logs`, kolom `users`), 7 Model Eloquent + relasi, serta 3 Seeder (`RoleSeeder`, `AttendanceSettingSeeder`, `AdminUserSeeder`). `migrate:fresh --seed` dan **26/26 PHPUnit tests lulus**.

## Known Issues / Blocker
- Tidak ada *blocker*. Jalankan perintah Artisan yang mengakses PostgreSQL (`127.0.0.1:5434`) di luar sandbox bila port lokal terblokir.

## Next Action
1. Susun plan standar untuk **Task 2.3** pada `doc/work-plan/02-backend-web.md` (`AiServiceClient.php`, `AttendancePolicy.php`, `AuditLogger.php`, standardisasi error JSON `app/Exceptions/`, dan `IdempotencyNonceMiddleware.php`).
2. Setelah disetujui, implementasikan Task 2.3 dan lanjut ke Task 2.4 (API Mobile).
