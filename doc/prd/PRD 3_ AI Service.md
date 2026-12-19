# PRD 3: AI Face Recognition & Anti-Spoofing Service (Python + FastAPI)

## 1. Tujuan Komponen

Menyediakan *microservice* komputasi biometrik *stateless* berbasis **Python + FastAPI + ONNXRuntime** (dijalankan di **Google Colab + Tunnel** untuk *prototype* skripsi) yang memuat dua modul **CNN *pretrained***:
1. **CNN Passive Anti-Spoofing (`MiniFASNet` / Silent-Face-Anti-Spoofing ONNX)** untuk mendeteksi serangan *spoof* (foto cetak, layar HP, *video replay*).
2. **InsightFace `buffalo_l` (SCRFD CNN + ArcFace ResNet-50 CNN, 512-D)** untuk deteksi wajah, *5-point landmark alignment* `112×112`, ekstraksi *embedding* L2-normalized, pembentukan *centroid* pendaftaran, dan perhitungan *cosine similarity*.

Layanan ini mengembalikan klasifikasi zona keputusan (`ACCEPT`, `SOFT_REJECT`, `REJECT`), koordinat geometri (`bbox`, `landmarks`) untuk *overlay* Web Admin, serta rincian latensi (`timing_ms`) guna evaluasi tugas akhir/skripsi.

## 2. Konteks Teknis & Baseline Eksperimen

* **Batas tanggung jawab arsitektur:** FastAPI hanya diakses oleh Backend Utama Laravel melalui `Authorization: Bearer <INTERNAL_API_TOKEN>`. Flutter Mobile dilarang mengakses FastAPI secara langsung.
* **Mode eksekusi utama (prototype skripsi):** **Google Colab** (GPU T4 opsional atau CPU) diekspos lewat *tunnel* HTTPS sementara (`ngrok` / `cloudflared`). URL disimpan di `.env` Laravel (`AI_SERVICE_URL`). *(Container Docker dicatat sebagai opsi pengembangan lanjut menuju produksi.)*
* **Arsitektur CNN (tanpa *training* dari nol):**
  * **Deteksi & *Alignment*:** SCRFD (CNN dalam `buffalo_l`) → *bounding box* + 5 titik *landmark* → *align* `112×112`.
  * **Passive Anti-Spoofing (FAS):** MiniFASNet ONNX (`~2–4 MB`, skala konteks `2.7×` / `4.0×` dari *bounding box* wajah, memakai area sekitar wajah pada foto *pre-crop* longgar dari mobile).
  * **Pengenalan Wajah:** ArcFace ResNet-50 (CNN dalam `buffalo_l`, *embedding* 512-D, L2-normalized).
* **Baseline evaluasi VGGFace2 (15 identitas, 75 enroll, 150 probe, 2.100 impostor, 0 error):**
  * *Genuine*: `min=0.1403`, `p5=0.5501`, `median=0.7478`, `max=0.8977`.
  * *Impostor*: `min=-0.2067`, `median=-0.0001`, `p95=0.1131`, `p99=0.1645`, `max=0.2461`.
  * Rentang `FAR=0%` pada uji awal: `0.250–0.600` (FRR `0.667%` di `0.250`).
  * Kasus *outlier* terkonfirmasi: `person_04/probe_08.jpg` (`0.1403`, `det_score=0.8429`) akibat *age-gap* ekstrem; setelah pencatatan audit, FRR *post-audit* menjadi `0.000%`.
* **Default *policy* (dikirim oleh Backend per *request* dari `attendance_settings`):** `threshold_accept=0.50`, `threshold_soft_reject=0.30`, `threshold_fas=0.50`, `min_det_score=0.65`.

## 3. Kebutuhan Fungsional

* **Model *Warm-up* saat *Startup*:** Memuat `buffalo_l` dan MiniFASNet ONNX ke memori melalui *lifespan event* FastAPI agar latensi inferensi konsisten tanpa *cold start*.
* **Validasi Kualitas & *Face Count*:**
  * *Decode* gambar *base64* (*pre-crop* longgar) secara aman dan cek batas ukuran/resolusi.
  * Menolak jika jumlah wajah `0` (`NO_FACE_DETECTED`) atau `> 1` (`MULTIPLE_FACES`).
  * Memeriksa `det_score >= min_det_score` (default `0.65`); bila di bawah batas, tolak dengan `LOW_FACE_QUALITY`.
* **Passive Anti-Spoofing (CNN FAS):**
  * Melakukan *crop* konteks lebar dari *bounding box* wajah (mengikuti skala input model MiniFASNet, mis. `2.7×` / `80×80`).
  * Menghitung skor keaslian (`fas_score`, probabilitas `real` rentang `0.0–1.0`).
  * Bila `fas_score < threshold_fas` (default `0.50`), tolak dengan `422 SPOOF_DETECTED` beserta `fas_score` dan `timing_ms` (pada *enroll* maupun *verify*).
* **Normalisasi & Integritas Vektor:**
  * Wajib melakukan normalisasi L2 (`norm = 1.0`) pada setiap *embedding* dan *centroid*.
  * Wajib melakukan **re-normalisasi L2** di sisi FastAPI sebelum menghitung *dot product* (*cosine similarity*).
  * Menolak jika vektor mengandung `NaN`/`Inf` atau norma tidak valid (`422 EMBEDDING_NORM_INVALID`).
* **Konsistensi Versi Model:** Memvalidasi `reference_template.model_version` terhadap versi aktif `buffalo_l` ONNX; ketidakcocokan mengembalikan `409 TEMPLATE_VERSION_MISMATCH`.
* **Kontrak Endpoint Internal (Murni *Single-Tenant*, tanpa `company_id`):**
  * `GET /health`: Melaporkan status siap, `model_version`, `fas_model_version`, dan perangkat inferensi (`cuda` | `cpu`).
  * `POST /internal/ai/enroll`: Menerima `request_id`, `user_id`, `mode`, `frames[]` (`frame_id`, `image_base64`, `quality`), `policy` (`threshold_fas`, `min_det_score`), dan opsional `return_debug_crops`. Menjalankan deteksi 1 wajah + CNN FAS + ekstraksi *embedding* L2-normalized tiap *frame*, membentuk *centroid* (`float32_base64`, `norm: 1.0`, `count`), serta mengembalikan `model_info`, `fas_info`, `per_frame_summary` (termasuk `det_score`, `fas_score`, `bbox`, `landmarks`), dan `timing_ms`.
  * `POST /internal/ai/verify`: Menerima `request_id`, `user_id`, `liveness`, `probe` (`image_base64`, `captured_at`), `reference_template` (`template_id`, `model_version`, `centroid_base64`, `norm`), `policy` (`threshold_accept`, `threshold_soft_reject`, `threshold_fas`, `min_det_score`), dan opsional `return_debug_crops` (default `false`). Mengembalikan `decision` (`ACCEPT` | `SOFT_REJECT` | `REJECT`), `scores` (`cosine_similarity`, `fas_score`, `det_score`), `geometry` (`bbox`, `landmarks`), `flags` (`is_outlier_suspect`, `suggest_re_enrollment`, `reason_code`), `model_info`, `timing_ms`, serta `debug_crops` hanya bila `return_debug_crops: true`.
* **Respons Ringan & *Debug Crops* Opsional:**
  * Secara default tidak mengirim balik gambar *base64* agar *tunnel* Google Colab tetap cepat dan ringan.
  * Jika `return_debug_crops: true` (khusus dokumentasi visual Bab 4 skripsi), sertakan gambar *crop* FAS dan *aligned* `112×112` sebagai *base64*.
* ***Stateless Processing*:** Tidak menyimpan sesi *login* atau *database* bisnis.

## 4. Kebutuhan Non-Fungsional & Observability

* **Latensi & *Timing* per Tahap:** Mengembalikan rincian `timing_ms`: `decode`, `detect_align`, `fas`, `embed`, dan `total` untuk keperluan tabel/grafik evaluasi Bab 4 skripsi.
* **Estimasi tambahan latensi CNN FAS:** ~5–15 ms/frame (GPU T4 Colab) atau ~20–60 ms/frame (CPU).
* **Keamanan:** Wajib memverifikasi `Authorization: Bearer <INTERNAL_API_TOKEN>` dan tidak menuliskan *embedding* mentah atau gambar *base64* ke *log* aplikasi.

## 5. Struktur Proyek yang Disarankan (Notebook Colab + Modul FastAPI)

```text
ai_service/
├── colab_runner.ipynb         # Install deps, mount model Drive, start uvicorn + ngrok/cloudflared tunnel
├── app/
│   ├── api/
│   │   ├── deps.py            # Dependency injection singleton model dari app.state
│   │   └── routes.py          # GET /health, POST /internal/ai/enroll, POST /internal/ai/verify
│   ├── core/
│   │   ├── config.py          # Env settings, model paths & default thresholds
│   │   ├── errors.py          # Custom exception & handler JSON error seragam sesuai PRD 4
│   │   └── security.py        # Bearer token verification
│   ├── schemas/
│   │   └── contracts.py       # Pydantic v2 models (enroll, verify, geometry, timing_ms)
│   ├── services/
│   │   ├── face_engine.py     # InsightFace buffalo_l warm-up, SCRFD, align 112x112, ArcFace L2-norm, centroid
│   │   ├── anti_spoof.py      # MiniFASNet ONNX warm-up, wide context crop, fas_score
│   │   ├── enroller.py        # Orkestrasi /internal/ai/enroll (validasi per frame + centroid)
│   │   └── verifier.py        # Orkestrasi /internal/ai/verify (version check, cosine similarity, decision zones)
│   ├── utils/
│   │   └── image.py           # Decode base64, validasi ukuran/resolusi, crop konteks FAS, encode debug_crops
│   └── main.py                # FastAPI lifespan warm-up & register exception handlers
├── models/                    # Bobot MiniFASNet ONNX (masuk .gitignore; cache di Google Drive Colab)
├── tests/                     # Uji unit: 0/>1 wajah, spoof, L2-norm, NaN/Inf, version mismatch
├── .env.example
├── requirements.txt
└── Dockerfile                 # Opsional: pengembangan lanjut menuju produksi
```

## 6. Panduan Eksekusi *Step-by-Step* (Google Colab)

1. **Setup Notebook Google Colab:** Aktifkan *runtime* GPU T4 (atau CPU), pasang `fastapi`, `uvicorn`, `pydantic>=2`, `insightface`, `onnxruntime-gpu` (atau `onnxruntime`), `opencv-python-headless`, `numpy`, dan `pyngrok` / `cloudflared`; siapkan *token* internal.
2. **Unduh & Cache Model CNN:** Simpan `buffalo_l` dan bobot ONNX **MiniFASNet** di Google Drive agar *startup* sesi Colab berikutnya cepat.
3. **Skema Pydantic v2 & *Auth Middleware*:** Implementasikan kontrak request/response (tanpa `company_id`), termasuk `geometry`, `timing_ms`, dan flag opsional `return_debug_crops`.
4. **Model *Warm-up* (`lifespan`):** Muat `buffalo_l` dan MiniFASNet sekali saat *startup* dan ekspos `GET /health`.
5. **Implementasi `/internal/ai/enroll` & `/internal/ai/verify`:** Jalankan alur: `decode -> SCRFD detect & align -> MiniFASNet FAS -> ArcFace embed & L2-norm -> centroid / cosine similarity -> decision zones`.
6. **Ekspos Tunnel & Uji Evaluasi Bab 4:** Jalankan *uvicorn* + *tunnel* HTTPS, salin URL ke `AI_SERVICE_URL` Laravel, uji baseline VGGFace2, serta uji skenario *spoof* (foto cetak, layar HP, video) dan tangkap contoh `debug_crops` untuk laporan skripsi.
