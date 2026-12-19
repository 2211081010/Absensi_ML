# PRD 3: AI Face Recognition Service (Python \+ FastAPI) 

## 1\. Tujuan Komponen

Menyediakan *microservice* komputasi biometrik *stateless* berbasis Python \+ FastAPI \+ ONNXRuntime yang memuat model tunggal InsightFace `buffalo_l` (ArcFace, 512-D), memvalidasi kualitas wajah, melakukan normalisasi L2, membentuk *centroid* pendaftaran, menghitung *cosine similarity* terhadap *template* referensi, serta mengembalikan klasifikasi zona keputusan (`ACCEPT`, `SOFT_REJECT`, `REJECT`) dan rincian latensi (`timing_ms`).

## 2\. Konteks Teknis & Baseline Eksperimen

* **Batas tanggung jawab arsitektur:** FastAPI hanya diakses oleh Backend Utama (Laravel) melalui jaringan internal dengan *bearer token* internal. Flutter Mobile dilarang mengakses FastAPI secara langsung.  
* **Model tunggal (tanpa ambiguitas *fallback*):** InsightFace `buffalo_l` (ArcFace, 512-D) via ONNXRuntime.  
* **Baseline evaluasi VGGFace2 (15 identitas, 75 enroll, 150 probe, 2.100 impostor, 0 error):**  
  * *Genuine*: `min=0.1403`, `p5=0.5501`, `median=0.7478`, `max=0.8977`.  
  * *Impostor*: `min=-0.2067`, `median=-0.0001`, `p95=0.1131`, `p99=0.1645`, `max=0.2461`.  
  * Rentang `FAR=0%` pada uji awal: `0.250–0.600` (FRR `0.667%` di `0.250`).  
  * Kasus *outlier* terkonfirmasi: `person_04/probe_08.jpg` (`0.1403`, `det_score=0.8429`) akibat *age-gap* ekstrem; setelah pencatatan audit, FRR *post-audit* menjadi `0.000%`.  
* **Aturan kalibrasi & *policy*:** Nilai ambang batas pada *payload* dikirim/diatur oleh Backend per *tenant* (`threshold_accept`, `threshold_soft_reject`) dengan *default* konfigurasi yang wajib dikalibrasi ulang memakai kamera depan HP \+ *auto-crop* aktual sebelum *sign-off* produksi.

## 3\. Kebutuhan Fungsional

* **Model *Warm-up* saat *Startup*:** Memuat `buffalo_l` ke memori melalui *lifespan event* FastAPI saat *server* menyala agar latensi inferensi tidak terbebani *cold start* pada *request* pertama.  
* **Validasi Kualitas & *Face Count*:**  
  * *Decode* gambar *base64* secara aman dan cek batas ukuran/resolusi.  
  * Menolak jika jumlah wajah `0` (`NO_FACE_DETECTED`) atau `> 1` (`MULTIPLE_FACES`).  
  * Memeriksa `det_score >= min_det_score` (default `0.65`).  
* **Normalisasi & Integritas Vektor:**  
  * Wajib melakukan normalisasi L2 (`norm = 1.0`) pada setiap *embedding* dan *centroid*.  
  * Wajib melakukan **re-normalisasi L2** di sisi FastAPI sebelum menghitung *dot product* (*cosine similarity*).  
  * Menolak jika vektor mengandung `NaN`/`Inf` atau norma tidak valid (`EMBEDDING_NORM_INVALID`).  
* **Konsistensi Versi Model:** Memvalidasi `reference_template.model_version` terhadap versi aktif `buffalo_l` ONNX; ketidakcocokan mengembalikan `409 TEMPLATE_VERSION_MISMATCH`.  
* **Kontrak Endpoint Internal:**  
  * `POST /internal/ai/enroll`: Menerima 3–5 *frame* (`frame_id`, `image_base64`, `quality`), mengekstrak *embedding* L2-normalized, membentuk *centroid* (`float32_base64`, `norm: 1.0`), serta mengembalikan `model_info` dan `quality_summary`.  
  * `POST /internal/ai/verify`: Menerima `request_id`, `user_id`, `company_id`, `liveness`, `probe`, `reference_template`, dan `policy` (`threshold_accept`, `threshold_soft_reject`); mengembalikan `decision` (`ACCEPT` \| `SOFT_REJECT` \| `REJECT`), `scores`, `flags` (`is_outlier_suspect`, `suggest_re_enrollment`, `reason_code`), dan `timing_ms`.  
* ***Stateless Processing*****:** Tidak menyimpan sesi *login* atau *database* bisnis.

## 4\. Kebutuhan Non-Fungsional & Observability

* **Latensi & *Timeout*:** Target inferensi terukur dengan rincian `timing_ms` (`decode`, `detect_align`, `embed`, `total`); *timeout* *request* dikontrol agar Backend dapat mengembalikan `504 SERVICE_TIMEOUT` secara konsisten.  
* **Keamanan:** Wajib memverifikasi `Authorization: Bearer <INTERNAL_API_TOKEN>` dan tidak menuliskan *embedding* mentah ke *log* aplikasi.

## 5\. Struktur Folder yang Disarankan (FastAPI)

```
ai_service/
├── app/
│   ├── api/
│   │   └── routes.py          # POST /internal/ai/enroll, POST /internal/ai/verify, /health
│   ├── core/
│   │   ├── config.py          # Env settings & default thresholds
│   │   └── security.py        # Bearer token verification
│   ├── schemas/
│   │   └── contracts.py       # Pydantic v2 models untuk enroll & verify
│   ├── services/
│   │   ├── face_engine.py     # InsightFace buffalo_l warm-up, L2-norm, centroid
│   │   └── verifier.py        # Cosine similarity, version check, decision zones
│   └── main.py                # FastAPI lifespan warm-up
├── Dockerfile
└── requirements.txt
```

## 6\. Panduan Eksekusi *Step-by-Step*

1. **Setup Lingkungan & Dependensi:** Siapkan Python 3.10+, pasang `fastapi`, `uvicorn`, `pydantic>=2`, `insightface`, `onnxruntime`, `opencv-python-headless`, dan `numpy`; siapkan `.env` untuk `MODEL_PACK=buffalo_l` dan `INTERNAL_API_TOKEN`.  
2. **Skema Pydantic v2 & *Auth Middleware*:** Definisikan skema *request/response* ketat untuk `/internal/ai/enroll` dan `/internal/ai/verify`, serta *middleware* validasi *bearer token* internal.  
3. **Model *Warm-up* (`lifespan`):** Muat `buffalo_l` sekali saat *startup* dan ekspos `/health` yang melaporkan status siap serta `model_version`.  
4. **Ekstraksi & *Centroid* (`/internal/ai/enroll`):** Validasi 1 wajah per *frame*, cek `det_score`, normalisasi L2 tiap *embedding*, hitung *centroid* rata-rata, lalu normalisasi ulang ke `norm = 1.0`.  
5. **Verifikasi & *Decision Zones* (`/internal/ai/verify`):** Cek `model_version` (`409`), re-normalisasi L2 *probe* & *centroid*, hitung *cosine similarity*, tetapkan `ACCEPT` / `SOFT_REJECT` / `REJECT` \+ `flags` (`is_outlier_suspect`, `suggest_re_enrollment`), dan kembalikan `timing_ms`.  
6. **Pengujian Baseline, *Error Cases* & *Containerization*:** Verifikasi akurasi terhadap *cache* evaluasi 15 identitas VGGFace2, uji kasus `0` wajah / `> 1` wajah / *version mismatch*, lalu paketkan dengan `Dockerfile`.