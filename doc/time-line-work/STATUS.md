# STATUS.md — Kondisi Terkini Proyek

> Prompt pembuka untuk sesi/akun baru:
> *"Baca `AGENTS.md`, `doc/time-line-work/STATUS.md`, dan file `doc/work-plan/` aktif. Buat plan singkat dulu sebelum mengubah kode."*

- **Terakhir diperbarui:** 2026-12-20
- **Tahap aktif:** Tahap 0 selesai → Siap masuk **Tahap 1 (`ai_service/`)**
- **Work-plan aktif:** `doc/work-plan/01-ai-service.md`

## Selesai
- Revisi dan sinkronisasi penuh PRD 1–4 (`doc/prd/`) untuk *prototype* skripsi CNN + Hybrid Liveness.
- Pembaruan struktur folder seluruh PRD (tanpa `V1`/versi pada nama folder).
- Penyiapan panduan handoff hemat token (`AGENTS.md`, `doc/decisions.md`, `doc/work-plan/01–04`, `STATUS.md`, `LOG.md`).

## Known Issues / Blocker
- Tidak ada *blocker*. Belum ada kode implementasi yang dibuat di `ai_service/`, `backend_web/`, `mobile_app/`, atau `evaluation/`.

## Next Action
1. Mulai **Task 1.1** pada `doc/work-plan/01-ai-service.md` (susun plan inisialisasi struktur & konfigurasi `ai_service/`).
2. Setelah mendapat persetujuan user, buat kerangka awal `ai_service/` dan lanjut bertahap hingga `colab_runner.ipynb`.
