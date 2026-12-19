# PRD 2: Backend Utama & Web Admin

## 1\. Tujuan Komponen

Menjadi pusat pengelolaan data kehadiran untuk satu organisasi/instansi (*single-tenant*), manajemen akun & RBAC, tata kelola versi *template* biometrik, orkestrasi komunikasi antara Flutter Mobile dan Python AI Service (FastAPI), *audit trail* verifikasi, serta *dashboard* & pelaporan kehadiran HR.

## 2\. Tech Stack & UI Template

* **Framework Backend & API Gateway:** Laravel (11/12) \+ **Laravel Sanctum** (`Bearer Token`) untuk autentikasi API ke Flutter Mobile.  
* **UI Web Admin:** **Flux \+ Livewire** (dengan Tailwind CSS & Alpine.js) sebagai standar komponen *dashboard*, *modal* pratinjau sampel wajah, *drawer* detail `request_id`/`nonce`, serta halaman *review queue* `SOFT_REJECT` dan *override* supervisor.  
* **Database:** PostgreSQL dengan indeks unik `(user_id, date)` pada absensi serta penyimpanan metadata audit (`request_id`, `model_version`, `decision`, `is_outlier_suspect`).  
* **RBAC & Audit:** `spatie/laravel-permission` untuk pemisahan peran (`admin`, `supervisor`, `employee`) ditambah tabel *audit log* terpisah untuk *override* dan *re-enrollment*.  
* **Storage & Queue:** Penyimpanan privat untuk sampel foto pendaftaran dan *queue worker* (database/Redis) agar panggilan HTTP ke FastAPI, *retry* *timeout* (`504`), serta ekspor laporan (CSV/Excel/PDF) tidak memblokir *thread* utama.  
* **Idempotensi & Anti-Replay:** *Cache/database lock* untuk `nonce` dan `X-Request-Id` agar *retry* jaringan dari Flutter tidak menggandakan absensi.

## 3\. Konteks Teknis & Aturan Biometrik

* **Batas tanggung jawab API:** Laravel Sanctum mengamankan Flutter ↔ Backend; FastAPI (`buffalo_l` \+ ONNXRuntime, 512-D, L2-normalized) menangani komputasi *deep learning* internal di balik *gateway* Laravel. Flutter dilarang mengakses FastAPI secara langsung.  
* **Konsistensi versi model:** Setiap *template* wajib menyimpan `model_version` (`buffalo_l` \+ *pack* ONNX). Perbandingan lintas versi dilarang dan memicu `409 TEMPLATE_VERSION_MISMATCH`.  
* **Kebijakan *age-gap* & *decision zones*:** Penurunan *threshold* global tidak boleh digunakan untuk menutupi kasus *age-gap* ekstrem (seperti temuan *outlier* `person_04/probe_08.jpg` pada evaluasi VGGFace2). Kasus `SOFT_REJECT` wajib ditangani melalui *retry*, *review* supervisor, atau alur `RE_ENROLL`.

## 4\. Skema Database Inti (*Single-Tenant*)

| Nama Tabel | Kolom Utama | Keterangan |
| :---- | :---- | :---- |
| `attendance_settings` | `id`, `work_start_time`, `work_end_time`, `late_tolerance_minutes`, `threshold_accept`, `threshold_soft_reject`, `updated_at` | Konfigurasi jam kerja, toleransi keterlambatan, dan batas *threshold* sistem (bisa di-upgrade ke *multi-tenant* di masa depan). |
| `users` | `id`, `role`, `employee_number`, `name`, `email`, `password`, `face_status`, `active_template_id` | `role`: `admin`, `supervisor`, `employee`. `face_status`: `unregistered`, `pending`, `approved`, `rejected`, `reenroll_required`. |
| `face_templates` | `id`, `user_id`, `model_version`, `embedding_dim`, `centroid_vector`, `l2_normalized`, `enroll_count`, `is_active`, `created_at` | Menyimpan *centroid* L2-normalized (512 float) terikat versi model (`buffalo_l`). |
| `face_template_samples` | `id`, `template_id`, `sample_photo_path`, `det_score`, `created_at` | Jejak sampel pendaftaran (*audit trail* / *re-enrollment*) di *storage* privat. |
| `attendances` | `id`, `user_id`, `template_id`, `model_version`, `request_id`, `nonce`, `date`, `check_in_time`, `check_out_time`, `check_in_score`, `check_out_score`, `decision`, `is_outlier_suspect`, `status`, `photo_path` | Mencatat log kehadiran dengan indeks unik `(user_id, date)`, skor kemiripan, status keputusan, serta penanda *outlier*/*age-gap*. |

## 5\. Kebutuhan Fungsional

* **Role Admin / HR:**  
  * Manajemen karyawan (CRUD & import).  
  * Pengaturan jam kerja, toleransi keterlambatan, dan konfigurasi `threshold_accept` / `threshold_soft_reject`.  
  * *Face Enrollment Approval* (`Approve` / `Reject`) melalui antrean Flux \+ Livewire.  
  * ***Review Queue*** **`SOFT_REJECT` & *Override*:** Meninjau kasus *borderline* (`is_outlier_suspect`, `suggest_re_enrollment`), melakukan `OVERRIDE_APPROVED` dengan alasan wajib, atau memicu `RE_ENROLL`.  
  * **Dashboard & Laporan:** Filter tanggal/karyawan, pemantauan rasio `SOFT_REJECT`, dan ekspor CSV/Excel/PDF.  
* **API Gateway & Policy Orchestrator:**  
  * Memvalidasi `Bearer Token` (Sanctum), keunikan/TTL `nonce`, dan kecocokan `model_version`.  
  * Memanggil FastAPI `POST /internal/ai/enroll` dan `POST /internal/ai/verify` dengan *timeout* eksplisit (`504 SERVICE_TIMEOUT`) dan *retry* terbatas.

## 6\. Struktur Folder yang Disarankan (Laravel \+ Flux \+ Livewire)

```
app/
├── Http/
│   ├── Controllers/Api/V1/   # FaceEnrollController, AttendanceController
│   └── Middleware/           # IdempotencyNonceMiddleware
├── Livewire/
│   ├── Admin/                # Users, AttendanceSettings, FaceApprovalQueue, SoftRejectReviewQueue, Reports
│   └── Components/           # Modal preview sampel, drawer audit request_id/nonce
├── Services/
│   └── AiServiceClient.php   # HTTP client ke FastAPI (enroll & verify + model_version check)
└── Models/
```

## 7\. Panduan Eksekusi *Step-by-Step*

1. **Setup Proyek & Fondasi UI:** Inisialisasi Laravel, pasang `laravel/sanctum`, `spatie/laravel-permission`, **Livewire**, dan **Flux**; konfigurasi koneksi PostgreSQL serta *private storage*.  
2. **Migrasi Inti:** Buat tabel `attendance_settings`, `users`, `face_templates`, `face_template_samples`, dan `attendances` dengan *unique index* `(user_id, date)`.  
3. **Autentikasi & *Idempotency Gateway*:** Implementasikan *login* Sanctum, validasi `X-Request-Id`, *device binding* opsional, serta *cache/DB lock* untuk `nonce` ber-TTL.  
4. **Integrasi `AiServiceClient`:** Bangun klien HTTP internal ke FastAPI (`POST /internal/ai/enroll` dan `POST /internal/ai/verify`) dengan *bearer token* internal, pengecekan `model_version` (`409`), dan penanganan `504 SERVICE_TIMEOUT`.  
5. **Halaman Admin (Flux \+ Livewire):** Bangun CRUD `users`, pengaturan jam kerja & *threshold*, antrean *approval* pendaftaran wajah, serta *review queue* `SOFT_REJECT` dengan form alasan wajib untuk *override* supervisor.  
6. **Dashboard, Ekspor & Kalibrasi:** Aktifkan filter kehadiran, metrik rasio `SOFT_REJECT`, ekspor CSV/Excel/PDF, lalu gunakan log skor *real-device* untuk mengunci *threshold* final.