# LOG.md — Riwayat Progres Sesi

Catatan kronologis singkat tiap sesi kerja (berguna juga untuk bahan bimbingan skripsi). Tambahkan entri terbaru di bagian atas.

## 2026-12-20 — Finalisasi PRD & Setup Dokumentasi Handoff
- Menyepakati kebutuhan skripsi: CNN *pretrained* (`buffalo_l` SCRFD + ArcFace ResNet-50), Hybrid Liveness (MediaPipe *on-device* + MiniFASNet ONNX *server-side*), *loose pre-crop* (40%–60%, `<= 480×640`, `< 150 KB`).
- Menyepakati aturan bisnis: absensi 2×/hari tanpa GPS, admin kelola jam/hari kerja/libur (toleransi telat & pulang cepat `10` menit), akun dibuat admin, `INITIAL` otomatis aktif, `RE_ENROLL` mandiri berpassword + *rollback*, Google Colab + Tunnel HTTPS, `SOFT_REJECT` + *review queue* dipertahankan.
- Menyeragamkan seluruh PRD 1–4 di `doc/prd/` (termasuk perbaikan skema `attendance_events`, `holidays`, `audit_logs`, HTTP `200` vs `422`, hapus `company_id`, hapus `V1` dari nama folder).
- Menetapkan urutan pembuatan: `ai_service` → `backend_web` → `mobile_app` → `evaluation`.
- Membuat kerangka dokumentasi hemat token: `AGENTS.md`, `doc/decisions.md`, `doc/work-plan/01–04`, `doc/time-line-work/STATUS.md`, dan `LOG.md`.
