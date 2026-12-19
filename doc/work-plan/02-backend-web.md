# Work Plan 02 — Backend & Web Admin (`backend_web/`, Laravel + Sanctum + Flux + Livewire)

Acuan detail: `doc/prd/PRD 2 Backend Web Admin.md` dan `doc/prd/PRD 4 Integrasi Kontrak API Keamanan Audit.md`.

**Milestone Selesai:** API inti terhubung *end-to-end* ke FastAPI Colab (teruji Feature Test/Postman) dan Web Admin minimal (user, jam/hari kerja, libur, audit `bbox`) berjalan. *(Fitur kosmetik/ekspor PDF bisa dikerjakan setelah Flutter tersambung.)*

## Checklist

- [ ] **2.1 Inisialisasi Laravel & paket inti**
  - Target: `backend_web/` (`laravel/sanctum`, `spatie/laravel-permission`, Livewire, Flux, PostgreSQL, `.env.example` dengan `AI_SERVICE_URL` & `INTERNAL_API_TOKEN`, *private storage*).
  - Done: Aplikasi berjalan, koneksi DB sukses, `routes/api.php` dan `routes/web.php` siap.
- [ ] **2.2 Enums, migrasi & seeder**
  - Target: `app/Enums/`, `database/migrations/`, `database/seeders/`.
  - Done: Tabel `attendance_settings`, `holidays`, `users`, `face_templates`, `face_template_samples`, `attendance_events` (`unique(user_id, date, type)` + `fas_model_version`), `audit_logs`; seeder role, default setting (`10` menit, threshold `0.50/0.30/0.50/0.65`), akun admin awal.
- [ ] **2.3 Services inti & error standardisasi**
  - Target: `app/Services/AiServiceClient.php`, `AttendancePolicy.php`, `AuditLogger.php`, `app/Exceptions/`, `app/Http/Middleware/IdempotencyNonceMiddleware.php`.
  - Done: Cek hari kerja/libur/rentang jam/status (`on_time`, `late`, `early_leave`), *lock* `nonce` & idempotensi `X-Request-Id`, timeout `504 SERVICE_TIMEOUT`, format error JSON seragam PRD 4.
- [ ] **2.4 Endpoint API Mobile (tanpa folder `V1`)**
  - Target: `app/Http/Controllers/Api/`, `app/Http/Requests/Api/`, `app/Http/Resources/Api/`.
  - Done: `auth/login`, `auth/logout`, `me/status`, `session/challenge`, `face/enroll` (`INITIAL` otomatis + `RE_ENROLL` wajib *password*), `attendance/submit`, `attendance/history`, `attendance/{id}/request-review`.
- [ ] **2.5 Web Admin inti (Flux + Livewire)**
  - Target: `app/Livewire/Admin/`, `app/Livewire/Components/`, `resources/views/livewire/`.
  - Done: CRUD `users`, `AttendanceSettings` (jam, hari kerja, toleransi, threshold), `Holidays`, `FaceAuditHistory` (+ *rollback* & nonaktifkan wajah), `SoftRejectReviewQueue` (alasan wajib), modal bukti + SVG *overlay* `bbox`/`landmarks`.
- [ ] **2.6 Dashboard, laporan & ekspor evaluasi CSV**
  - Target: `app/Services/EvaluationCsvExporter.php`, `Reports`, `EvaluationExport`.
  - Done: Rekap harian (`present`, `incomplete`, `absent`, `holiday`, `off_day`), filter laporan, ekspor CSV metrik skripsi (lengkap dengan `timing_*_ms` & `test_label`).
- [ ] **2.7 Feature tests**
  - Target: `backend_web/tests/Feature/`.
  - Done: Uji idempotensi `X-Request-Id`, replay `nonce`, `HOLIDAY`/`NON_WORKING_DAY` `403`, `RE_ENROLL` password salah `422`, *rollback* template, `late`/`early_leave`, dan mapping `200`/`422`/`504`.
