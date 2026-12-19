# PRD 4: Integrasi, Kontrak API, Keamanan, Audit & Evaluasi Skripsi

## 1. Tujuan Komponen

Menyatukan kontrak komunikasi lintas lapisan (**Flutter Mobile ↔ Laravel Sanctum Gateway ↔ Python FastAPI AI Service di Google Colab**), strategi *loose pre-crop* & bukti foto ringan, **Hybrid Liveness** (*Active* MediaPipe + *Passive* CNN MiniFASNet), standar skema JSON/`multipart`, kode *error* dan HTTP status terpadu, mekanisme idempotensi & *anti-replay*, *audit trail*, serta protokol evaluasi untuk *prototype* tugas akhir/skripsi.

## 2. Topologi & Batas Keamanan Antar-Lapisan

* **Jalur Publik / Mobile:** Flutter Mobile hanya berkomunikasi dengan Backend Utama Laravel melalui HTTPS.
  * *Header* wajib: `Authorization: Bearer <token>`, `Accept: application/json`, `X-Request-Id` (UUIDv4 unik per *request*), `X-Device-Id` (**dicatat untuk audit**, bukan blokir perangkat).
  * Identitas pengguna selalu di-*resolve* dari token Sanctum di server.
  * *Payload* pendaftaran & absensi menyertakan `nonce` ber-TTL dari `POST /api/v1/session/challenge`.
* **Jalur Internal:** Backend Laravel memanggil FastAPI (`POST /internal/ai/enroll`, `POST /internal/ai/verify`, `GET /health`) menggunakan `Authorization: Bearer <INTERNAL_API_TOKEN>` ke URL `AI_SERVICE_URL` pada `.env`.
  * **Larangan keras:** Flutter dilarang memanggil FastAPI secara langsung.
* **Mode Eksekusi AI Service:**
  * **Utama (*prototype* skripsi):** Google Colab (GPU T4 opsional / CPU) + *tunnel* HTTPS sementara (`ngrok` / `cloudflared`). Saat URL berubah, cukup perbarui `AI_SERVICE_URL` di `.env` Laravel tanpa mengubah aplikasi Flutter.
  * **Opsional (pengembangan lanjut produksi):** Kontainer Docker ber-*lifecycle* tetap di jaringan internal.
* **Struktur *Root* Workspace yang Disarankan:**

```text
Absensi/
├── doc/              # PRD 1–4, diagram arsitektur, catatan evaluasi
├── mobile_app/       # Flutter + MediaPipe (PRD 1)
├── backend_web/      # Laravel + Sanctum + Flux + Livewire (PRD 2)
├── ai_service/       # FastAPI + InsightFace + MiniFASNet + colab_runner.ipynb (PRD 3)
└── evaluation/       # Script Python olah CSV (FAR/FRR/EER, APCER/BPCER, grafik Bab 4)
```

## 3. Baseline Eksperimen, Default Threshold & Zona Keputusan

* **Modul CNN (*pretrained*, tanpa *training* dari nol):**
  * **SCRFD** (CNN deteksi wajah & 5 titik *landmark* dalam `buffalo_l`).
  * **MiniFASNet** (`Silent-Face-Anti-Spoofing` ONNX, CNN *passive anti-spoofing*).
  * **ArcFace ResNet-50** (CNN ekstraksi *embedding* 512-D, L2-normalized, *cosine similarity* dalam `buffalo_l`).
* **Baseline evaluasi VGGFace2 (15 identitas, 75 enroll, 150 probe, 2.100 impostor, 0 error):**
  * *Genuine*: `min=0.1403`, `p5=0.5501`, `median=0.7478`, `max=0.8977`.
  * *Impostor*: `min=-0.2067`, `median=-0.0001`, `p95=0.1131`, `p99=0.1645`, `max=0.2461`.
  * Rentang `FAR=0%` pada uji awal: `0.250–0.600` (FRR `0.667%` di `0.250`).
  * Kasus *outlier* terkonfirmasi: `person_04/probe_08.jpg` (`0.1403`, `det_score=0.8429`) akibat *age-gap* ekstrem; FRR *post-audit* `0.000%`.
* **Default konfigurasi awal (diatur di `attendance_settings` oleh Admin):**
  * `threshold_accept = 0.50`
  * `threshold_soft_reject = 0.30`
  * `threshold_fas = 0.50`
  * `min_det_score = 0.65`
  * `late_tolerance_minutes = 10`
  * `early_leave_tolerance_minutes = 10`
* **Aturan zona keputusan verifikasi wajah (HTTP `200` untuk hasil klasifikasi):**
  * `ACCEPT`: lolos *active liveness* + CNN FAS (`fas_score >= threshold_fas`) + `model_version` cocok + `cosine_similarity >= threshold_accept`.
  * `SOFT_REJECT`: lolos *liveness* + FAS, tetapi `threshold_soft_reject <= cosine_similarity < threshold_accept` (atau indikasi *age-gap*/*outlier*). Memicu *retry* cahaya, pengajuan *review* supervisor, atau `RE_ENROLL` mandiri—**bukan** penurunan *threshold* global.
  * `REJECT`: lolos *liveness* + FAS, tetapi `cosine_similarity < threshold_soft_reject` (`reason_code: FACE_MISMATCH`).
  * `OVERRIDE_APPROVED`: Keputusan manual oleh supervisor/Admin di Web Admin (Flux + Livewire) dengan alasan wajib dan *audit log*.

## 4. Kontrak Endpoint & Payload Inti

### 4.1 Mobile → Laravel

| Method & Path | Fungsi | Parameter / Respons Utama |
| :--- | :--- | :--- |
| `POST /api/v1/auth/login` | Login email/NIK + *password* | Req: `login`, `password`, `device_id` → Res: `token`, `user` |
| `POST /api/v1/auth/logout` | Cabut token Sanctum | Res: `200` konfirmasi |
| `GET /api/v1/me/status` | Status user, jadwal & libur hari ini | Res: `face_status`, `work_schedule`, `is_working_day`, `holiday`, `attendance_enabled`, `can_check_in`, `can_check_out`, `today_events` |
| `POST /api/v1/session/challenge` | Minta `nonce` & tantangan aktif | Req: `purpose` (`enroll` \| `attendance`) → Res: `nonce`, `expires_at`, `challenges[]` (`TURN_LEFT` / `TURN_RIGHT`, `BLINK`) |
| `POST /api/v1/face/enroll` | `INITIAL` (otomatis) & `RE_ENROLL` (mandiri) | `multipart/form-data`: `mode` (`INITIAL` \| `RE_ENROLL`), `password` (wajib jika `RE_ENROLL`), `nonce`, `liveness_verified`, `photos[]` (3–5 JPEG *pre-crop* longgar `<= 480×640`, `< 150 KB`), opsional `test_label` → Res (`200`/`201`): `template_id`, `face_status` (`approved`), `model_version`, `enroll_mode`, `request_id` |
| `POST /api/v1/attendance/submit` | Absensi `check_in` / `check_out` | `multipart/form-data`: `type` (`check_in` \| `check_out`), `photo` (JPEG *pre-crop* longgar), `liveness_verified`, `nonce`, `captured_at`, opsional `blur_score`, `yaw_deg`, `pitch_deg`, `test_label` → Res (`200`): `event_id`, `type`, `decision` (`ACCEPT` \| `SOFT_REJECT` \| `REJECT`), `attendance_status` (`on_time` \| `late` \| `early_leave` \| `null`), `cosine_similarity`, `fas_score`, `det_score`, `flags` (`is_outlier_suspect`, `suggest_re_enrollment`, `reason_code`), `model_version`, `request_id` |
| `GET /api/v1/attendance/history` | Riwayat absensi pribadi | Query: `from`, `to` → Res: daftar event `check_in`/`check_out`, skor, status, keputusan |
| `POST /api/v1/attendance/{id}/request-review` | Ajukan *review* `SOFT_REJECT` | Req: `note` (opsional) → Res: `200` status pengajuan tercatat |

### 4.2 Laravel → FastAPI (Google Colab)

* **`GET /health`:** Res `status`, `model_version`, `fas_model_version`, `device` (`cuda` | `cpu`).
* **`POST /internal/ai/enroll`:**
  * *Request JSON:* `request_id`, `user_id`, `mode`, `frames[]` (`frame_id`, `image_base64`, `quality`), `policy` (`threshold_fas`, `min_det_score`), `return_debug_crops` (default `false`).
  * *Response JSON:* `model_info`, `fas_info`, `centroid` (`float32_base64`, `norm: 1.0`, `count`), `per_frame_summary[]` (`det_score`, `fas_score`, `bbox`, `landmarks`), `timing_ms` (`decode`, `detect_align`, `fas`, `embed`, `total`), opsional `debug_crops`.
* **`POST /internal/ai/verify` (tanpa `company_id`):**
  * *Request JSON:* `request_id`, `user_id`, `liveness`, `probe` (`image_base64`, `captured_at`), `reference_template` (`template_id`, `model_version`, `centroid_base64`, `norm`), `policy` (`threshold_accept`, `threshold_soft_reject`, `threshold_fas`, `min_det_score`), `return_debug_crops` (default `false`).
  * *Response JSON:* `decision` (`ACCEPT` | `SOFT_REJECT` | `REJECT`), `scores` (`cosine_similarity`, `fas_score`, `det_score`), `geometry` (`bbox`, `landmarks`), `flags` (`is_outlier_suspect`, `suggest_re_enrollment`, `reason_code`), `model_info`, `fas_info`, `timing_ms` (`decode`, `detect_align`, `fas`, `embed`, `total`), opsional `debug_crops`.

## 5. Katalog Kode Error & HTTP Status Terpadu

> **Konvensi penting:** Hasil klasifikasi verifikasi wajah (`ACCEPT` / `SOFT_REJECT` / `REJECT` dengan `reason_code: FACE_MISMATCH`) mengembalikan **`200`** agar kontrak JSON absensi konsisten dan skor tetap terbaca klien. Kode **`422`** dikhususkan untuk kegagalan validasi keras sebelum/saat inferensi.

| Kode Error | HTTP Status | Sumber Utama | Makna & Tindakan |
| :--- | :---: | :--- | :--- |
| `UNAUTHENTICATED` | `401` | Laravel Sanctum | Token tidak valid/kedaluwarsa; arahkan *login* ulang. |
| `FORBIDDEN` | `403` | Laravel | Pelanggaran *role* atau hak akses. |
| `FACE_NOT_APPROVED` | `403` | Laravel | `face_status != approved` (`unregistered`, `reenroll_required`, `disabled`). |
| `NON_WORKING_DAY` | `403` | Laravel | Hari ini di luar `work_days`; fitur absen dinonaktifkan. |
| `HOLIDAY` | `403` | Laravel | Hari ini terdaftar sebagai hari libur aktif di tabel `holidays`. |
| `OUTSIDE_WORK_HOURS` | `403` | Laravel | Di luar jendela waktu `check_in`/`check_out` yang diizinkan Admin. |
| `NONCE_REPLAY_OR_EXPIRED` | `409` | Laravel | `nonce` sudah dipakai atau melewati TTL; minta *challenge* baru. |
| `ALREADY_CHECKED_IN` | `409` | Laravel | User sudah `check_in` pada tanggal yang sama. |
| `ALREADY_CHECKED_OUT` | `409` | Laravel | User sudah `check_out` pada tanggal yang sama. |
| `CHECK_IN_REQUIRED` | `409` | Laravel | User mencoba `check_out` sebelum melakukan `check_in`. |
| `TEMPLATE_VERSION_MISMATCH` | `409` | FastAPI / Laravel | Versi `buffalo_l` *template* tidak cocok; picu `RE_ENROLL`. |
| `INVALID_PASSWORD` | `422` | Laravel | *Password* konfirmasi saat `RE_ENROLL` salah. |
| `NO_FACE_DETECTED` | `422` | Flutter / FastAPI | 0 wajah terdeteksi; perbaiki posisi & pencahayaan. |
| `MULTIPLE_FACES` | `422` | Flutter / FastAPI | Lebih dari 1 wajah terdeteksi; pastikan hanya 1 subjek. |
| `LOW_FACE_QUALITY` | `422` | FastAPI | `det_score < min_det_score`. |
| `LIVENESS_FAILED` | `422` | Flutter / Laravel | Gagal *active challenge* atau kedipan mata; ulangi sesi. |
| `SPOOF_DETECTED` | `422` | FastAPI | Skor CNN MiniFASNet `< threshold_fas`; terindikasi foto/layar/video palsu. |
| `EMBEDDING_NORM_INVALID` | `422` | FastAPI | Vektor mengandung `NaN`/`Inf` atau norma tidak valid. |
| `SERVICE_TIMEOUT` | `504` | Laravel | FastAPI (Colab tunnel) melebihi batas waktu. |

## 6. Strategi Gambar Bukti, Idempotensi, Anti-Replay & Audit Trail

* **Gambar bukti ringan (tanpa membebani alur utama):** Flutter mengirim 1 foto *pre-crop* longgar → Laravel menyimpannya ke *private storage* → FastAPI memproses di memori dan mengembalikan koordinat `bbox` & 5 titik `landmarks` → Web Admin menampilkan foto bukti dengan *overlay* SVG/Canvas. Gambar *crop* internal (`112×112` & FAS) hanya dikembalikan bila `return_debug_crops: true`.
* **Idempotensi `X-Request-Id`:** Jika *request* dengan `request_id` yang sama sudah selesai diproses untuk `user_id`, kembalikan respons tersimpan tanpa memanggil ulang FastAPI atau menggandakan event absensi.
* **Nonce ber-TTL:** Simpan `nonce` di *cache/DB lock* dengan *atomic check-and-set*.
* **Audit Trail Wajib (`audit_logs`):** Mencatat `INITIAL_ENROLL`, `RE_ENROLL` (termasuk ID *template* lama & baru serta `device_id`), `TEMPLATE_ROLLBACK`, `FACE_DISABLED`, `OVERRIDE_APPROVED` (dengan alasan wajib), dan perubahan konfigurasi/`threshold`.
* **Privasi:** Foto bukti dan vektor 512-D disimpan di *storage*/database privat; dilarang menuliskan *embedding* mentah atau *base64* gambar ke *log* aplikasi.

## 7. Protokol Evaluasi Skripsi (Bab 4) & *Release Gate*

1. **Pengumpulan Sampel Uji:** Gunakan perangkat Android aktual untuk mengumpulkan skenario *genuine*, *impostor*, *spoof_photo* (foto cetak), *spoof_screen* (layar HP/monitor), *spoof_video*, serta variasi cahaya/kacamata/*aging* memakai kolom opsional `test_label`.
2. **Ekspor & Analisis CSV:** Unduh log evaluasi dari Web Admin untuk menghitung distribusi skor, kurva **FAR/FRR/EER**, akurasi/APCER/BPCER anti-spoofing, *confusion matrix*, serta rata-rata latensi per tahap (`decode`, `detect_align`, `fas`, `embed`, `total`).
3. **Kalibrasi *Threshold* Final:** Kunci `threshold_accept`, `threshold_soft_reject`, dan `threshold_fas` pada `attendance_settings` berdasarkan hasil uji perangkat nyata.
4. **Checklist Validasi Sistem:**
   * `INITIAL` otomatis aktif dan `RE_ENROLL` menolak tanpa *password* benar (`422 INVALID_PASSWORD`), lalu *rollback* Admin berhasil mengaktifkan ulang *template* lama.
   * Hari libur (`holidays`) dan hari di luar `work_days` menonaktifkan tombol absen dan mengembalikan `403 HOLIDAY` / `403 NON_WORKING_DAY`.
   * Status `late` (>10 menit) dan `early_leave` (>10 menit sebelum pulang) tercatat akurat.
   * Serangan *spoof* ditolak sebagai `422 SPOOF_DETECTED`, *replay* `nonce` ditolak `409 NONCE_REPLAY_OR_EXPIRED`, dan *retry* `X-Request-Id` bersifat idempoten.
   * *Timeout* tunnel Colab tertangani rapi sebagai `504 SERVICE_TIMEOUT`.
