# PRD 2: Backend Utama & Web Admin

## 1. Tujuan Komponen

Menjadi pusat pengelolaan data kehadiran (*single-tenant*) untuk *prototype* tugas akhir/skripsi, manajemen akun karyawan (khusus Admin), pengaturan jam kerja, hari kerja, dan hari libur nasional/custom, tata kelola riwayat *template* biometrik & *rollback*, orkestrasi komunikasi antara Flutter Mobile dan Python AI Service (FastAPI di Google Colab), *audit trail* verifikasi & `RE_ENROLL`, *review queue* `SOFT_REJECT`, serta ekspor laporan & log evaluasi skripsi (CSV).

## 2. Tech Stack & UI Template

* **Framework Backend & API Gateway:** Laravel (11/12) + **Laravel Sanctum** (`Bearer Token`) untuk autentikasi API ke Flutter Mobile.
* **UI Web Admin:** **Flux + Livewire** (Tailwind CSS & Alpine.js) untuk *dashboard*, CRUD karyawan, pengaturan jam/hari kerja & libur, modal pratinjau foto bukti dengan *overlay* `bbox`/`landmarks`, *drawer* detail `request_id`/`nonce`, *review queue* `SOFT_REJECT`, serta halaman audit `RE_ENROLL` & *rollback*.
* **Database:** PostgreSQL dengan indeks unik `(user_id, date, type)` pada `attendance_events` serta penyimpanan metadata audit (`request_id`, `nonce`, `device_id`, `model_version`, `fas_score`, `decision`, `timing_ms_json`).
* **RBAC & Audit:** `spatie/laravel-permission` (`admin`, `supervisor`, `employee`) ditambah tabel `audit_logs` terpisah untuk mencatat `INITIAL`/`RE_ENROLL`, *rollback*, *override* supervisor, dan perubahan pengaturan/*threshold*.
* **Storage:** *Private storage* Laravel untuk menyimpan foto bukti *pre-crop* longgar (tajam dan utuh untuk dilihat Admin tanpa membebani respons tunnel Colab).
* **Idempotensi & Anti-Replay:** *Cache/database lock* untuk `nonce` ber-TTL dan `X-Request-Id` agar *retry* jaringan tidak menggandakan absensi.

## 3. Konteks Teknis & Aturan Biometrik

* **Batas tanggung jawab API:** Laravel Sanctum mengamankan Flutter ↔ Backend; FastAPI di Google Colab (`AI_SERVICE_URL` pada `.env`) menjalankan modul CNN (*MiniFASNet* + `buffalo_l`) di balik *gateway* Laravel. Flutter dilarang mengakses FastAPI secara langsung.
* **Strategi foto bukti ringan (tanpa mengganggu alur utama):**
  * Laravel menyimpan foto *pre-crop* longgar yang dikirim Flutter ke *private storage*.
  * FastAPI hanya membalas JSON kecil (termasuk koordinat `bbox` dan 5 titik `landmarks`).
  * Web Admin menampilkan foto bukti asli dengan *overlay* kotak `bbox` + titik *landmark* via SVG/Canvas di browser.
* **Kebijakan `INITIAL`, `RE_ENROLL` & `device_id`:**
  * Pembuatan akun karyawan **hanya oleh Admin**.
  * Pendaftaran wajah awal (`INITIAL`) **otomatis aktif (`approved`)** bila lolos *active liveness* (MediaPipe) + CNN FAS + kualitas wajah.
  * `RE_ENROLL` **mandiri** tanpa menunggu *approval* Admin, **wajib memverifikasi *password* akun saat ini**; *template* lama tidak dihapus (`is_active = false`), dicatat di `audit_logs`, dan dapat di-*rollback* oleh Admin.
  * `X-Device-Id` hanya dicatat sebagai metadata audit (tidak dikunci keras ke 1 perangkat).
* **Aturan Jadwal, Hari Kerja, Libur & Status Absensi:**
  * Absensi ditetapkan **2× per hari** (`check_in` dan `check_out`), tanpa GPS/geofencing.
  * Jika hari ini di luar `work_days` atau termasuk `holidays` aktif, fitur absen dinonaktifkan di `/api/v1/me/status` dan ditolak dengan `403 NON_WORKING_DAY` atau `403 HOLIDAY`.
  * **Status per *event*:**
    * `check_in`: `on_time` (`<= work_start_time + late_tolerance_minutes`) | `late` (`> work_start_time + late_tolerance_minutes`).
    * `check_out`: `early_leave` (`< work_end_time - early_leave_tolerance_minutes`) | `on_time` (`>= work_end_time - early_leave_tolerance_minutes`).
  * **Status rekap harian (Dashboard & Laporan):**
    * `present` (sudah `check_in` & `check_out`), `incomplete` (hanya `check_in`), `absent` (tidak `check_in` pada hari kerja), `holiday` (hari libur), `off_day` (bukan hari kerja).
* **Konsistensi versi model & *age-gap*:** Setiap *template* menyimpan `model_version` (`buffalo_l`). Perbandingan lintas versi memicu `409 TEMPLATE_VERSION_MISMATCH`. Kasus `SOFT_REJECT` ditangani via *retry*, *review* supervisor, atau `RE_ENROLL` mandiri—bukan dengan menurunkan *threshold* global.

## 4. Skema Database Inti (*Single-Tenant*)

| Nama Tabel | Kolom Utama | Keterangan |
| :--- | :--- | :--- |
| `attendance_settings` | `id`, `work_start_time`, `work_end_time`, `check_in_open_time`, `check_out_close_time`, `late_tolerance_minutes` (`10`), `early_leave_tolerance_minutes` (`10`), `work_days` (JSON `[1,2,3,4,5]`), `threshold_accept` (`0.50`), `threshold_soft_reject` (`0.30`), `threshold_fas` (`0.50`), `min_det_score` (`0.65`), `updated_at` | Konfigurasi jam kerja, toleransi (default 10 menit), hari kerja (ISO 1–7), dan *threshold* CNN yang dapat diubah Admin. |
| `holidays` | `id`, `date` (unique), `name`, `type` (`national` \| `custom`), `is_active`, `created_by`, `created_at` | Daftar hari libur nasional dan libur *custom* yang menonaktifkan fitur absensi. |
| `users` | `id`, `role`, `employee_number`, `name`, `email`, `password`, `face_status`, `active_template_id`, `created_at` | `role`: `admin`, `supervisor`, `employee`. `face_status`: `unregistered`, `approved`, `reenroll_required`, `disabled`. |
| `face_templates` | `id`, `user_id`, `model_version`, `embedding_dim`, `centroid_vector`, `l2_normalized`, `enroll_mode` (`INITIAL` \| `RE_ENROLL` \| `ROLLBACK`), `enroll_count`, `is_active`, `rollback_from_template_id`, `created_at` | Menyimpan riwayat *centroid* L2-normalized (512 float). *Template* lama dipertahankan (`is_active = false`) untuk audit & *rollback*. |
| `face_template_samples` | `id`, `template_id`, `sample_photo_path`, `det_score`, `fas_score`, `bbox_json`, `landmarks_json`, `created_at` | Jejak sampel foto pendaftaran (*pre-crop* longgar) di *storage* privat beserta geometri deteksi. |
| `attendance_events` | `id`, `user_id`, `template_id`, `model_version`, `fas_model_version`, `request_id` (unique), `nonce`, `device_id`, `date`, `type` (`check_in` \| `check_out`), `captured_at`, `cosine_similarity`, `fas_score`, `det_score`, `decision`, `reason_code`, `attendance_status`, `is_outlier_suspect`, `suggest_re_enrollment`, `photo_path`, `bbox_json`, `landmarks_json`, `timing_ms_json`, `test_label`, `review_requested_at`, `override_by`, `override_reason`, `override_at`, `created_at` | Indeks unik `(user_id, date, type)`. Memisahkan data `check_in` dan `check_out` agar tidak saling menimpa serta mendukung ekspor metrik skripsi. |
| `audit_logs` | `id`, `actor_id`, `target_user_id`, `action`, `request_id`, `device_id`, `old_value_json`, `new_value_json`, `reason`, `created_at` | Mencatat `INITIAL_ENROLL`, `RE_ENROLL`, `TEMPLATE_ROLLBACK`, `FACE_DISABLED`, `OVERRIDE_APPROVED`, dan perubahan *setting*/*threshold*. |

## 5. Kebutuhan Fungsional

* **Role Admin:**
  * Manajemen akun karyawan (CRUD; hanya Admin yang dapat membuat akun).
  * Pengaturan jam kerja, jendela absen, toleransi keterlambatan (`10` menit) & pulang cepat (`10` menit), hari kerja (`work_days`), serta CRUD hari libur nasional/custom (`holidays`).
  * Konfigurasi *threshold* biometrik (`threshold_accept`, `threshold_soft_reject`, `threshold_fas`, `min_det_score`).
  * **Monitoring & Audit Wajah:** Melihat riwayat pendaftaran otomatis (`INITIAL`), perubahan mandiri (`RE_ENROLL`), pratinjau sampel foto + *overlay* `bbox`/`landmarks`, menonaktifkan wajah mencurigakan (`disabled` / `reenroll_required`), dan melakukan ***rollback*** ke *template* sebelumnya.
  * **Dashboard, Laporan & Ekspor Skripsi:**
    * Rekap harian (`present`, `incomplete`, `absent`, `holiday`, `off_day`), filter tanggal/karyawan, pemantauan rasio `SOFT_REJECT` & `SPOOF_DETECTED`.
    * Ekspor laporan kehadiran (CSV/Excel/PDF).
    * **Ekspor Log Evaluasi Skripsi (CSV):** berisi `event_id`, `user_id`, `type`, `date`, `cosine_similarity`, `fas_score`, `det_score`, `decision`, `reason_code`, `is_outlier_suspect`, `test_label`, `timing_decode_ms`, `timing_fas_ms`, `timing_detect_align_ms`, `timing_embed_ms`, `timing_total_ms`, `model_version`, dan `fas_model_version` untuk analisis FAR/FRR/EER & *confusion matrix*.
* **Role Supervisor / Admin:**
  * ***Review Queue* `SOFT_REJECT` & *Override*:** Meninjau kasus *borderline* dan pengajuan *review* karyawan, melihat foto bukti + skor kemiripan + skor FAS + *outlier flag*, lalu menetapkan `OVERRIDE_APPROVED` (dengan alasan wajib yang tercatat di `audit_logs`) atau menyarankan `RE_ENROLL`.
* **API Gateway & Policy Orchestrator:**
  * Memvalidasi Sanctum token, `face_status`, jadwal/hari libur, `password` (khusus `RE_ENROLL`), keunikan/TTL `nonce`, dan idempotensi `X-Request-Id`.
  * Memanggil FastAPI `POST /internal/ai/enroll` dan `POST /internal/ai/verify` dengan *timeout* eksplisit (`504 SERVICE_TIMEOUT`).
  * Menyimpan foto bukti *pre-crop* longgar ke *private storage* serta mencatat `audit_logs` dan `attendance_events`.

## 6. Struktur Folder yang Disarankan (Laravel + Flux + Livewire)

```text
backend_web/
├── app/
│   ├── Enums/                      # FaceStatus, AttendanceType, AttendanceStatus, VerificationDecision, AuditAction
│   ├── Exceptions/                 # Standardisasi respons error JSON sesuai kode error PRD 4
│   ├── Http/
│   │   ├── Controllers/Api/        # AuthController, StatusController, ChallengeController, FaceEnrollController, AttendanceController
│   │   ├── Middleware/             # IdempotencyNonceMiddleware
│   │   ├── Requests/Api/           # FormRequest validasi upload JPEG, password RE_ENROLL, parameter absen
│   │   └── Resources/Api/          # API Resource agar format JSON respons konsisten
│   ├── Livewire/
│   │   ├── Admin/                  # Users, AttendanceSettings, Holidays, FaceAuditHistory, SoftRejectReviewQueue, Reports, EvaluationExport
│   │   └── Components/             # Modal preview bukti + SVG overlay bbox/landmarks, drawer audit request_id/nonce
│   ├── Models/
│   └── Services/
│       ├── AiServiceClient.php     # HTTP client ke FastAPI Colab (enroll, verify, health, model_version check)
│       ├── AttendancePolicy.php    # Cek hari kerja, libur, rentang jam, status on_time/late/early_leave
│       ├── AuditLogger.php         # Pencatatan terpusat ke audit_logs
│       └── EvaluationCsvExporter.php # Ekspor CSV metrik evaluasi Bab 4 skripsi
├── database/
│   ├── migrations/                 # Skema inti (attendance_settings, holidays, face_templates, attendance_events, audit_logs)
│   └── seeders/                    # Role spatie, default attendance_settings, akun admin awal
├── resources/views/
│   └── livewire/                   # Template Flux + Livewire untuk halaman Admin & modal bukti
├── storage/app/private/            # Foto bukti pre-crop longgar (tidak diekspos publik)
└── tests/Feature/                  # Uji idempotensi, libur/hari kerja, RE_ENROLL password, rollback, error mapping
```

## 7. Panduan Eksekusi *Step-by-Step*

1. **Setup Proyek & Fondasi UI:** Inisialisasi Laravel, pasang `laravel/sanctum`, `spatie/laravel-permission`, **Livewire**, dan **Flux**; konfigurasi PostgreSQL, *private storage*, dan variabel `AI_SERVICE_URL` + `INTERNAL_API_TOKEN` di `.env`.
2. **Migrasi Inti:** Buat tabel `attendance_settings`, `holidays`, `users`, `face_templates`, `face_template_samples`, `attendance_events` (`unique (user_id, date, type)`), dan `audit_logs`.
3. **Autentikasi, Challenge & Kebijakan Jadwal:** Implementasikan `login`, `logout`, `me/status`, `session/challenge`, serta `AttendancePolicy` untuk hari kerja/libur dan toleransi `10` menit.
4. **Integrasi `AiServiceClient`:** Hubungkan ke FastAPI (Colab tunnel) untuk `/internal/ai/enroll` dan `/internal/ai/verify`, tangani `fas_score`, `bbox`/`landmarks`, `model_version` (`409`), dan `504 SERVICE_TIMEOUT`.
5. **Halaman Admin (Flux + Livewire):** Bangun CRUD `users`, pengaturan jam/hari kerja/*threshold*, CRUD `holidays`, audit `RE_ENROLL` + *rollback*, dan *review queue* `SOFT_REJECT` dengan alasan wajib.
6. **Dashboard, Modal Bukti & Ekspor Evaluasi Skripsi:** Tambahkan *overlay* `bbox`/`landmarks` pada pratinjau foto bukti, rekap harian, serta ekspor CSV metrik evaluasi Bab 4.
