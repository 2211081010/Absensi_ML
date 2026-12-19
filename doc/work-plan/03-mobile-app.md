# Work Plan 03 — Mobile App (`mobile_app/`, Flutter + MediaPipe)

Acuan detail: `doc/prd/PRD 1 Mobile Flutter.md` dan `doc/prd/PRD 4 Integrasi Kontrak API Keamanan Audit.md`.

**Milestone Selesai:** Alur penuh berjalan di perangkat Android nyata (Kamera → Laravel → Colab → UI HP & tampil di Web Admin).

## Checklist

- [ ] **3.1 Setup proyek & fondasi `core/`**
  - Target: `mobile_app/lib/core/{api,config,errors,router,security,utils,widgets}/`, `app.dart`, `AndroidManifest.xml`, `Info.plist`.
  - Done: Dio interceptor (`Authorization`, `X-Request-Id`, `X-Device-Id`), `SecureStorage`, config `baseUrl` & flag mode uji `test_label`, mapping kode error PRD 4, utilitas *loose pre-crop* (margin 40%–60%, maks `480×640` px, `< 150 KB`).
- [ ] **3.2 Pipeline kamera & *active liveness* bersama**
  - Target: `lib/shared/liveness/`.
  - Done: Throttling 15–24 FPS, validasi 1 wajah, *active challenge* sesuai respons server (`TURN_LEFT`/`TURN_RIGHT` + `BLINK`), timeout 15 detik, *auto-capture* + *loose pre-crop*.
- [ ] **3.3 Fitur `auth` & status harian**
  - Target: `lib/features/auth/` (`data/`, `models/`, `presentation/`).
  - Done: Login email/NIK + password, logout, fetch `GET /api/v1/me/status`, tampilan status wajah & disable tombol absen saat libur/bukan hari kerja.
- [ ] **3.4 Fitur `face_enroll` (`INITIAL` & `RE_ENROLL`)**
  - Target: `lib/features/face_enroll/`.
  - Done: Panduan 3–5 pose memakai `shared/liveness/`, konfirmasi *password* akun khusus `RE_ENROLL`, kirim ke `POST /api/v1/face/enroll`, tangani `422 INVALID_PASSWORD`/`SPOOF_DETECTED`.
- [ ] **3.5 Fitur `attendance` & *decision zones***
  - Target: `lib/features/attendance/`.
  - Done: Ambil `nonce` dari `/api/v1/session/challenge`, jalankan `shared/liveness/`, kirim `check_in`/`check_out` (opsional `test_label` mode uji), UI `ACCEPT`, `SOFT_REJECT` (*retry* / ajukan *review* / saran `RE_ENROLL`), `REJECT`, dan error `403/409/422/504`.
- [ ] **3.6 Fitur `history` & pengujian unit/widget**
  - Target: `lib/features/history/`, `mobile_app/test/`.
  - Done: Tampilkan daftar `check_in`/`check_out`, skor kemiripan, skor FAS, status ketepatan waktu & keputusan; unit test error mapping, pre-crop, dan decision handler.
