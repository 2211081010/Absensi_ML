# LOG.md — Riwayat Progres Sesi

Catatan kronologis singkat tiap sesi kerja (berguna juga untuk bahan bimbingan skripsi). Tambahkan entri terbaru di bagian atas.

## 2026-12-20 — Task 2.3 Services Inti, Standardisasi Error & Middleware Idempotensi (`backend_web/`)
- Membuat `ApiException.php`, `AiServiceClient.php`, `AttendancePolicy.php`, `AuditLogger.php`, `IdempotencyNonceMiddleware.php`, dan mendaftarkan JSON exception renderer + alias middleware di `bootstrap/app.php`.
- Verifikasi `php -l`, `php artisan test` (**26 passed**), dan `tinker` (`VERIFY_OK: late early_leave 504 SERVICE_TIMEOUT`) lulus.

## 2026-12-20 — Task 2.2 Enums, Migrasi Inti, Model & Seeder (`backend_web/`)
- Membuat 7 Enums (`FaceStatus`, `AttendanceType`, `AttendanceStatus`, `VerificationDecision`, `EnrollMode`, `HolidayType`, `AuditAction`).
- Membuat 7 migrasi PostgreSQL inti (termasuk `attendance_events` dengan `unique(user_id, date, type)` dan `fas_model_version`) serta melengkapi 7 Model Eloquent.
- Membuat `RoleSeeder`, `AttendanceSettingSeeder`, dan `AdminUserSeeder`; verifikasi `php artisan migrate:fresh --seed` dan `php artisan test` (**26 passed, 77 assertions**).

## 2026-12-20 — Task 2.1 Inisialisasi Laravel & Paket Inti (`backend_web/`)
- Memasang **Laravel Breeze (`livewire` stack)** + `livewire/volt`, membangun aset Vite (`npm run build`), memastikan `User` (`HasApiTokens`, `HasRoles`) & `bootstrap/app.php` tetap utuh, dan memverifikasi `php artisan test` (**26 passed, 77 assertions**).
- Membuat proyek Laravel 12 (`backend_web/`) dan memasang `laravel/sanctum`, `spatie/laravel-permission`, `livewire/livewire`, serta `livewire/flux`.
- Mengonfigurasi PostgreSQL (`127.0.0.1:5434`, database `absensi_wajah`), `.env` & `.env.example` (`AI_SERVICE_URL`, `INTERNAL_API_TOKEN`, `AI_SERVICE_TIMEOUT_SECONDS`), `config/services.php`, `bootstrap/app.php` (alias role/permission & JSON errors untuk `/api/*`), `routes/api.php` (`/api/v1/ping`), serta trait `HasApiTokens` & `HasRoles` pada `User`.
- Menjalankan migrasi awal PostgreSQL (users, cache, jobs, permission tables, personal_access_tokens) — seluruhnya sukses.

## 2026-12-20 — Task 1.5 Pengujian Unit & Kontrak Endpoint `ai_service/tests/`
- Membuat `ai_service/tests/__init__.py`, `conftest.py`, `test_face_math_and_image.py`, dan `test_internal_endpoints.py`.
- Menjalankan `ai_service\.venv\Scripts\python.exe -m pytest ai_service/tests -v`: **15 passed** dalam 0.18s.

## 2026-12-20 — Task 1.4 Orkestrasi `/internal/ai/enroll` & `/internal/ai/verify`
- Membuat `app/services/enroller.py`, `app/services/verifier.py`, `app/api/routes.py`, dan mendaftarkan router di `app/main.py`.
- Verifikasi `TestClient` dengan fake engine lulus: `401` tanpa token, `200` enroll & verify `ACCEPT`, `409 TEMPLATE_VERSION_MISMATCH`, dan `422 SPOOF_DETECTED`.

## 2026-12-20 — Task 1.3 Modul CNN Warm-up & `GET /health`
- Membuat `app/services/__init__.py`, `app/api/__init__.py`, `app/services/face_engine.py` (`FaceEngine`), `app/services/anti_spoof.py` (`AntiSpoofEngine`), `app/api/deps.py`, dan `app/main.py` (`lifespan` + `GET /health`).
- Verifikasi `TestClient` pada `GET /health` (`200`) serta `FaceEngine.l2_normalize` & `compute_centroid` (`norm=1.0`) lulus via `ai_service\.venv`.

## 2026-12-20 — Task 1.2 Skema Pydantic v2 & Utilitas Citra `ai_service/`
- Membuat `app/schemas/__init__.py`, `app/schemas/contracts.py`, `app/utils/__init__.py`, dan `app/utils/image.py`.
- Verifikasi via `ai_service\.venv\Scripts\python.exe` lulus (`OK (240, 240, 3) (80, 80, 3)`).

## 2026-12-20 — Task 1.1 Inisialisasi Struktur & Konfigurasi `ai_service/`
- Membuat `ai_service/requirements.txt`, `.env.example`, `.gitignore`, `app/__init__.py`, `app/core/__init__.py`, `app/core/config.py`, `app/core/security.py`, dan `app/core/errors.py`.
- Membuat `ai_service\.venv`, memasang seluruh dependensi `requirements.txt`, dan memverifikasi import modul `app.core.*` (`OK buffalo_l`).
- Menambahkan format plan standar & disiplin eksekusi ke `AGENTS.md`.

## 2026-12-20 — Finalisasi PRD & Setup Dokumentasi Handoff
- Menyepakati kebutuhan skripsi: CNN *pretrained* (`buffalo_l` SCRFD + ArcFace ResNet-50), Hybrid Liveness (MediaPipe *on-device* + MiniFASNet ONNX *server-side*), *loose pre-crop* (40%–60%, `<= 480×640`, `< 150 KB`).
- Menyepakati aturan bisnis: absensi 2×/hari tanpa GPS, admin kelola jam/hari kerja/libur (toleransi telat & pulang cepat `10` menit), akun dibuat admin, `INITIAL` otomatis aktif, `RE_ENROLL` mandiri berpassword + *rollback*, Google Colab + Tunnel HTTPS, `SOFT_REJECT` + *review queue* dipertahankan.
- Menyeragamkan seluruh PRD 1–4 di `doc/prd/` (termasuk perbaikan skema `attendance_events`, `holidays`, `audit_logs`, HTTP `200` vs `422`, hapus `company_id`, hapus `V1` dari nama folder).
- Menetapkan urutan pembuatan: `ai_service` → `backend_web` → `mobile_app` → `evaluation`.
- Membuat kerangka dokumentasi hemat token: `AGENTS.md`, `doc/decisions.md`, `doc/work-plan/01–04`, `doc/time-line-work/STATUS.md`, dan `LOG.md`.
