# AGENTS.md — Panduan Kerja & Peta Cepat Proyek

Proyek **Sistem Absensi Pengenalan Wajah** (*prototype* tugas akhir/skripsi, *single-tenant*) dengan arsitektur **CNN (*pretrained*) + Hybrid Liveness**.

## 1. Alur Wajib Agent (Hemat Token)

1. **Baca minimal dulu:** `AGENTS.md` → `doc/time-line-work/STATUS.md` → **1 file** `doc/work-plan/` sesuai tahap aktif. Jangan membaca ulang semua PRD atau memindai seluruh repo kecuali benar-benar diperlukan.
2. **Buat rencana dulu (wajib sebelum eksekusi):** Untuk task baru, perubahan `> 2` file, skema DB, kontrak API, *threshold*/kebijakan biometrik, atau keamanan, tampilkan **plan standar** di bawah ini dan **tunggu persetujuan user**:
   - **Task & Acuan:** ID task di `doc/work-plan/` + bagian PRD/ADR yang relevan saja.
   - **Tujuan:** 1–2 kalimat hasil akhir yang terukur.
   - **Guardrails Terkait:** aturan keras (bagian 4) yang berlaku pada task ini.
   - **Daftar File:** path + aksi (`buat` / `ubah` / `hapus`) + ringkasan perubahan.
   - **Kontrak / Skema / Edge Case:** perubahan endpoint/payload/DB & kasus batas (`0`/`>1` wajah, *spoof*, `nonce` replay, *timeout*, dll.).
   - **Rencana Verifikasi:** perintah uji spesifik (`pytest`, `php artisan test`, `flutter test`, dll.) + hasil yang diharapkan.
   - **Risiko / Pertanyaan Terbuka:** hal ambigu yang perlu konfirmasi (`Tidak ada` jika jelas).
3. **Disiplin eksekusi:** Kerjakan **hanya** sesuai cakupan plan yang disetujui (tanpa *refactor* di luar scope). Jika muncul temuan yang mengubah skema/kontrak/risiko baru, **berhenti dan ajukan revisi plan singkat**.
4. **Verifikasi sebelum selesai:** Jalankan uji/cek relevan untuk bagian yang diubah.
5. **Handoff wajib di akhir sesi:**
   - Perbarui status checklist (`[ ]` → `[/]` → `[x]`) pada file `doc/work-plan/` terkait.
   - Perbarui `doc/time-line-work/STATUS.md` (terutama bagian **Next Action**).
   - Tambahkan 1 entri ringkas di `doc/time-line-work/LOG.md`.

## 2. Urutan Build Proyek

1. `ai_service/` — FastAPI + ONNXRuntime (Google Colab + Tunnel HTTPS) → `doc/work-plan/01-ai-service.md`
2. `backend_web/` — Laravel 11/12 + Sanctum + Flux + Livewire + PostgreSQL → `doc/work-plan/02-backend-web.md`
3. `mobile_app/` — Flutter + MediaPipe → `doc/work-plan/03-mobile-app.md`
4. `evaluation/` — Olah CSV metrik Bab 4 (FAR/FRR/EER, APCER/BPCER, latensi) → `doc/work-plan/04-evaluation.md`

## 3. Struktur Root

```text
Absensi/
├── AGENTS.md           # File ini (peta cepat & aturan keras)
├── doc/
│   ├── decisions.md    # Mini ADR alasan keputusan desain
│   ├── prd/            # Acuan lengkap PRD 1–4 (baca hanya bagian yang perlu)
│   ├── work-plan/      # Checklist modular 01–04
│   └── time-line-work/ # STATUS.md (kondisi terkini) & LOG.md (riwayat sesi)
├── ai_service/         # Tahap 1
├── backend_web/        # Tahap 2
├── mobile_app/         # Tahap 3
└── evaluation/         # Tahap 4
```

## 4. Aturan Keras (*Guardrails*)

- **Tanpa `V1`/versi pada nama folder** (path URL `/api/v1/...` tetap dipakai).
- **Batas komunikasi:** Flutter **dilarang** mengakses FastAPI Colab secara langsung; wajib lewat gateway Laravel (`AI_SERVICE_URL` di `.env`).
- **Single-tenant & tanpa GPS:** Tidak ada `company_id` dan tidak ada geofencing/radius. `X-Device-Id` hanya dicatat untuk audit.
- **Model CNN (*pretrained*):** `buffalo_l` (**SCRFD** + **ArcFace ResNet-50**, 512-D, L2-normalized) + **MiniFASNet ONNX** (*passive anti-spoofing*).
- **Hybrid Liveness & Crop:** Mobile menjalankan MediaPipe *active liveness* lalu mengirim **1 foto *loose pre-crop*** (margin ~40%–60%, maks `480×640` px, `< 150 KB`). Laravel menyimpan foto di *private storage*; FastAPI hanya membalas JSON + `bbox`/`landmarks` (`return_debug_crops: false` default).
- **Akun & Enrollment:** Pembuatan akun hanya oleh Admin. `INITIAL` wajah **otomatis aktif (`approved`)**. `RE_ENROLL` **mandiri** dengan wajib verifikasi *password* akun; *template* lama dipertahankan (`is_active=false`) untuk audit & *rollback* Admin.
- **Jadwal & Libur:** 2× absen/hari (`check_in`, `check_out`). Nonaktif di Mobile & tolak `403` (`NON_WORKING_DAY` / `HOLIDAY`) bila bukan hari kerja atau hari libur.
- **Default Policy (`attendance_settings`):** `threshold_accept=0.50`, `threshold_soft_reject=0.30`, `threshold_fas=0.50`, `min_det_score=0.65`, `late_tolerance_minutes=10`, `early_leave_tolerance_minutes=10`.
- **Konvensi HTTP Status:** `200` untuk hasil klasifikasi wajah (`ACCEPT` | `SOFT_REJECT` | `REJECT` + `reason_code: FACE_MISMATCH`); `422` untuk validasi keras (`SPOOF_DETECTED`, `LIVENESS_FAILED`, `INVALID_PASSWORD`, `NO_FACE_DETECTED`, `MULTIPLE_FACES`, `LOW_FACE_QUALITY`, `EMBEDDING_NORM_INVALID`).
- **Privasi & Git:** Jangan pernah *commit* `.env`, bobot `.onnx`, foto wajah asli, atau *log* *embedding* mentah.

## 5. Referensi Detail

- Keputusan desain: `doc/decisions.md`
- PRD 1 (Mobile Flutter): `doc/prd/PRD 1 Mobile Flutter.md`
- PRD 2 (Backend & Web Admin): `doc/prd/PRD 2 Backend Web Admin.md`
- PRD 3 (AI Service Colab): `doc/prd/PRD 3_ AI Service.md`
- PRD 4 (Integrasi, Kontrak API & Evaluasi): `doc/prd/PRD 4 Integrasi Kontrak API Keamanan Audit.md`
