# STATUS.md — Kondisi Terkini Proyek

> Prompt pembuka untuk sesi/akun baru:
> *"Baca `AGENTS.md`, `doc/time-line-work/STATUS.md`, dan 1 file `doc/work-plan/` sesuai tahap aktif. Jangan membaca semua PRD atau memindai seluruh repo. Buat plan standar sesuai AGENTS.md dan tunggu persetujuan saya sebelum mengubah kode."*

- **Terakhir diperbarui:** 2026-12-20
- **Tahap aktif:** **Tahap 2 (`backend_web/`)** — Task 2.1 selesai *(catatan: Task 1.6 `colab_runner.ipynb` di Tahap 1 masih `[ ]` dan akan dikerjakan saat integrasi Colab)*
- **Work-plan aktif:** `doc/work-plan/02-backend-web.md`

## Selesai
- **Tahap 1 (`ai_service/`, Tasks 1.1–1.5):** FastAPI (`buffalo_l` + MiniFASNet ONNX), `/health`, `/internal/ai/enroll`, `/internal/ai/verify`, dan **15/15 `pytest` lulus**.
- **Task 2.1 (`backend_web/`):** Laravel 12.12.2 + Sanctum 4.5 + Spatie Permission 6.25 + Livewire 3.8 + Volt 1.11 + Flux 2.22 + **Laravel Breeze 2.4 (`livewire` stack)** terpasang; aset Vite ter-build; PostgreSQL `absensi_wajah` (`127.0.0.1:5434`) terhubung & migrasi awal sukses; **26/26 PHPUnit tests lulus**.

## Known Issues / Blocker
- Tidak ada *blocker*. Gunakan `ai_service\.venv\Scripts\python.exe` untuk `pytest`, dan jalankan perintah Artisan yang mengakses PostgreSQL (`127.0.0.1:5434`) di luar sandbox bila port lokal terblokir.

## Next Action
1. Susun plan standar untuk **Task 2.2** pada `doc/work-plan/02-backend-web.md` (Enums, migrasi inti `attendance_settings`, `holidays`, `face_templates`, `face_template_samples`, `attendance_events`, `audit_logs`, serta seeder role/default settings/admin).
2. Setelah disetujui, implementasikan Task 2.2 dan lanjut ke Task 2.3.
