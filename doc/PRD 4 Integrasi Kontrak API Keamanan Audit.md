# PRD 4: Integrasi, Kontrak API, Keamanan, Audit & Kalibrasi

## 1\. Tujuan Komponen

Menyatukan kontrak komunikasi lintas lapisan (**Flutter Mobile ↔ Laravel Sanctum Gateway ↔ Python FastAPI AI Service**), standar skema JSON/`multipart`, kode *error* terpadu, mekanisme idempotensi & anti-replay, *audit trail* keputusan biometrik, serta protokol kalibrasi *threshold* untuk sistem absensi *single-tenant*.

## 2\. Topologi & Batas Keamanan Antar-Lapisan

* **Jalur Publik / Mobile:** Flutter Mobile hanya berbicara ke Backend Utama (Laravel) melalui HTTPS.  
  * *Header* wajib: `Authorization: Bearer <token>`, `Accept: application/json`, `X-Request-Id` (UUIDv4 unik per *request*), `X-Device-Id`.  
  * *Payload* sesi/absensi menyertakan `nonce` ber-TTL; identitas pengguna di-resolve dari token Sanctum di *server*.  
* **Jalur Internal:** Backend Laravel memanggil FastAPI (`POST /internal/ai/enroll`, `POST /internal/ai/verify`) menggunakan `Authorization: Bearer <INTERNAL_API_TOKEN>`.  
  * **Larangan keras:** Flutter dilarang memanggil FastAPI secara langsung.  
* **Mode Eksekusi AI Service:**  
  * *Prototype / Eksperimen:* Dapat dijalankan di Google Colab \+ *tunnel* sementara untuk validasi *cosine similarity* & kontrak JSON.  
  * *Target / Produksi:* Kontainer Docker ber-*lifecycle* tetap di jaringan internal agar *warm-up* `buffalo_l`, *timeout* `504`, dan *audit* `request_id` konsisten.

## 3\. Baseline Eksperimen & Kebijakan *Decision Zones*

* **Model tunggal:** InsightFace `buffalo_l` (ArcFace, 512-D, L2-normalized, *cosine similarity*).  
* **Baseline evaluasi VGGFace2 (15 identitas, 75 enroll, 150 probe, 2.100 impostor, 0 error):**  
  * *Genuine*: `min=0.1403`, `p5=0.5501`, `median=0.7478`, `max=0.8977`.  
  * *Impostor*: `min=-0.2067`, `median=-0.0001`, `p95=0.1131`, `p99=0.1645`, `max=0.2461`.  
  * Rentang `FAR=0%` pada uji awal: `0.250–0.600` (FRR `0.667%` di `0.250`).  
  * Kasus *outlier* terkonfirmasi: `person_04/probe_08.jpg` (`0.1403`, `det_score=0.8429`) akibat *age-gap* ekstrem; FRR *post-audit* `0.000%`.  
* **Aturan zona keputusan (diatur di `attendance_settings`):**  
  * `ACCEPT`: `cosine_similarity >= threshold_accept` dan lolos validasi *liveness* \+ `model_version`.  
  * `SOFT_REJECT`: `threshold_soft_reject <= cosine_similarity < threshold_accept` (atau indikasi *age-gap*/*outlier*). Memicu *retry* cahaya, pengajuan *review* supervisor, atau `RE_ENROLL`—**bukan** penurunan *threshold* global.  
  * `REJECT`: `cosine_similarity < threshold_soft_reject` atau gagal validasi keras.  
  * `OVERRIDE_APPROVED`: Keputusan manual oleh supervisor/HR di Web Admin (Flux \+ Livewire) dengan alasan wajib dan *audit log*.

## 4\. Kontrak Endpoint & Payload Inti

### 4.1 Mobile → Laravel (`POST /api/v1/face/enroll`)

* **Content-Type:** `multipart/form-data`  
* **Field:** `mode` (`INITIAL` \| `RE_ENROLL`), `nonce`, `liveness_verified` (`true`/`false`), `photos[]` (3–5 JPEG hasil *auto-crop* margin \~20%, `<= 320x320` px, `< 100 KB`).  
* **Respons sukses (`200`/`201`):** `enrollment_id`, `face_status` (`pending` \| `reenroll_required`), `model_version`, `request_id`.

### 4.2 Mobile → Laravel (`POST /api/v1/attendance/submit`)

* **Content-Type:** `multipart/form-data`  
* **Field:** `type` (`check_in` \| `check_out`), `photo` (JPEG), `liveness_verified`, `nonce`, `captured_at`, serta metadata opsional (`blur_score`, `yaw_deg`, `pitch_deg`).  
* **Respons (`200`):** `attendance_id`, `decision` (`ACCEPT` \| `SOFT_REJECT` \| `REJECT`), `cosine_similarity`, `model_version`, `flags` (`is_outlier_suspect`, `suggest_re_enrollment`), `request_id`.

### 4.3 Laravel → FastAPI (`POST /internal/ai/enroll`)

* **Request JSON:** `request_id`, `user_id`, `mode`, `frames[]` (`frame_id`, `image_base64`, `quality`).  
* **Response JSON:** `model_info` (`name`, `version`, `embedding_dim`), `centroid` (`float32_base64`, `norm: 1.0`, `count`), `quality_summary`, `timing_ms`.

### 4.4 Laravel → FastAPI (`POST /internal/ai/verify`)

* **Request JSON:** `request_id`, `user_id`, `liveness`, `probe` (`image_base64`, `captured_at`), `reference_template` (`template_id`, `model_version`, `centroid_base64`, `norm`), `policy` (`threshold_accept`, `threshold_soft_reject`).  
* **Response JSON:** `decision` (`ACCEPT` \| `SOFT_REJECT` \| `REJECT`), `scores` (`cosine_similarity`, `det_score`), `flags` (`is_outlier_suspect`, `suggest_re_enrollment`, `reason_code`), `model_info`, `timing_ms`.

## 5\. Katalog Kode Error & HTTP Status Terpadu

| Kode Error | HTTP Status | Sumber Utama | Makna & Tindakan Klien/Gateway |
| :---- | :---- | :---- | :---- |
| `UNAUTHENTICATED` | `401` | Laravel Sanctum | Token tidak valid/kedaluwarsa; arahkan *login* ulang. |
| `FORBIDDEN` | `403` | Laravel | Pelanggaran *role* atau hak akses. |
| `FACE_NOT_APPROVED` | `403` | Laravel | `face_status != approved`; blokir absensi sebelum kamera. |
| `NONCE_REPLAY_OR_EXPIRED` | `409` | Laravel | `nonce` sudah dipakai atau melewati TTL; minta *nonce* baru. |
| `ALREADY_CHECKED_IN` | `409` | Laravel | Duplikasi `check_in`/`check_out` pada tanggal yang sama. |
| `TEMPLATE_VERSION_MISMATCH` | `409` | FastAPI / Laravel | Versi `buffalo_l` *template* tidak cocok; picu `RE_ENROLL`. |
| `NO_FACE_DETECTED` | `422` | Flutter / FastAPI | 0 wajah terdeteksi; perbaiki posisi & pencahayaan. |
| `MULTIPLE_FACES` | `422` | Flutter / FastAPI | Lebih dari 1 wajah terdeteksi; pastikan hanya 1 subjek. |
| `LIVENESS_FAILED` | `422` | Flutter / Laravel | Gagal *challenge* atau kedipan mata; ulangi sesi. |
| `EMBEDDING_NORM_INVALID` | `422` | FastAPI | Vektor mengandung `NaN`/`Inf` atau norma tidak valid. |
| `FACE_MISMATCH` | `422` | FastAPI / Laravel | Skor di bawah `threshold_soft_reject` (`REJECT`). |
| `SERVICE_TIMEOUT` | `504` | Laravel | FastAPI melebihi batas waktu; *retry* terbatas atau *fallback*. |

## 6\. Idempotensi, Anti-Replay & Audit Trail

* **Idempotensi `X-Request-Id`:** Jika *request* dengan `request_id` yang sama sudah selesai diproses untuk `user_id`, kembalikan respons tersimpan tanpa memanggil ulang FastAPI atau menggandakan absensi.  
* **Nonce ber-TTL:** Simpan `nonce` di *cache/DB lock* dengan *atomic check-and-set* (`SET NX` / *unique constraint*).  
* **Audit Trail Wajib:** Simpan `request_id`, `nonce`, `model_version`, `cosine_similarity`, `decision`, `flags`, `timing_ms`, serta identitas supervisor \+ alasan wajib saat `OVERRIDE_APPROVED`.  
* **Privasi & Retensi:** Simpan foto sampel dan vektor 512-D di *storage* privat; hindari *logging* *embedding* mentah.

## 7\. Protokol Kalibrasi *Real-Device* & *Release Gate*

1. **Pengumpulan Sampel Lapangan:** Minimal 2 perangkat Android, beragam pencahayaan, sudut, kacamata, dan skenario *aging* (memakai *auto-crop* MediaPipe yang sama).  
2. **Evaluasi Distribusi Skor:** Hitung kurva FAR/FRR dan rasio `SOFT_REJECT` terpisah dari baseline VGGFace2.  
3. **Penguncian *Threshold*:** Tetapkan `threshold_accept` dan `threshold_soft_reject` di `attendance_settings`; verifikasi kasus *outlier* diarahkan ke `SOFT_REJECT` / `RE_ENROLL`.  
4. **Checklist *Sign-Off*:**  
   * *Replay attack* `nonce` dan *retry* `X-Request-Id` mengembalikan hasil idempoten (`409` / *cached response*).  
   * `model_version` mismatch mengembalikan `409 TEMPLATE_VERSION_MISMATCH`.  
   * *Override* supervisor di Flux \+ Livewire mewajibkan alasan dan tercatat di *audit log*.  
   * *Timeout* FastAPI tertangani sebagai `504 SERVICE_TIMEOUT` tanpa *hang*.