# PRD 1: Aplikasi Mobile User (Flutter + MediaPipe)

## 1. Tujuan Komponen

Menyediakan antarmuka mobile untuk *prototype* tugas akhir/skripsi bagi karyawan guna melakukan autentikasi sesi, pendaftaran wajah awal otomatis (`INITIAL`) dan pembaruan wajah mandiri (`RE_ENROLL` dengan verifikasi *password*), absensi harian 2× sehari (`check_in` / `check_out`) tanpa GPS dengan *active liveness detection* *on-device* via MediaPipe, pengiriman foto *pre-crop* longgar untuk mendukung modul CNN (*anti-spoofing* & *face recognition* di server), penanganan zona keputusan (`ACCEPT`, `SOFT_REJECT`, `REJECT`), serta melihat riwayat kehadiran pribadi.

## 2. Konteks Teknis & Baseline Eksperimen

* **Konteks proyek:** *Prototype* tugas akhir/skripsi berbasis arsitektur **CNN** (*pretrained*, bukan *training* dari nol) dengan pendekatan **Hybrid Liveness** (*Active* on-device via MediaPipe + *Passive* server-side via CNN MiniFASNet).
* **Arsitektur komunikasi:** Flutter Mobile hanya berkomunikasi dengan Backend Utama Laravel (HTTPS / REST JSON + `multipart/form-data`). Flutter **dilarang** mengakses Python FastAPI AI Service (Google Colab) secara langsung.
* **Model CNN referensi di server:**
  * **SCRFD** (deteksi wajah & 5 *landmark* berbasis CNN dalam `buffalo_l`).
  * **ArcFace ResNet-50** (ekstraksi *embedding* CNN 512-D, L2-normalized, metrik *cosine similarity* dalam `buffalo_l`).
  * **MiniFASNet** (`Silent-Face-Anti-Spoofing` ONNX, CNN *passive anti-spoofing*).
* **Baseline evaluasi VGGFace2 (15 identitas, 225 file, 0 error):**
  * *Genuine* (`n=150`): `min=0.1403`, `p5=0.5501`, `median=0.7478`, `max=0.8977`.
  * *Impostor* (`n=2100`): `min=-0.2067`, `median=-0.0001`, `p95=0.1131`, `p99=0.1645`, `max=0.2461`.
  * Rentang `FAR=0%` pada uji awal: `0.250–0.600` (FRR `0.667%` di `0.250`).
  * Kasus *outlier* terkonfirmasi: `person_04/probe_08.jpg` (`0.1403`, `det_score=0.8429`) akibat *age-gap* ekstrem; setelah pencatatan audit, FRR *post-audit* menjadi `0.000%`.
* **Implikasi ke Mobile:** Klien tidak boleh meminta penurunan *threshold* global untuk kasus *age-gap*/*aging*; sebagai gantinya, klien mendukung alur `SOFT_REJECT` (*retry* pencahayaan, pengajuan *review* supervisor, dan `RE_ENROLL` mandiri).

## 3. Kebutuhan Fungsional

* **Autentikasi & Status Harian:**
  * *Login* menggunakan email atau NIK dan *password* (akun dibuat oleh Admin saja).
  * Penyimpanan `Bearer Token` dan `device_id` (UUID unik per instalasi) secara aman di *secure storage*.
  * Penyisipan otomatis *header* `Authorization: Bearer <token>`, `Accept: application/json`, `X-Request-Id` (UUIDv4 unik per *request*), dan `X-Device-Id` (**khusus untuk audit**, tidak memblokir ganti perangkat).
  * Mengambil status harian melalui `GET /api/v1/me/status` untuk mengetahui `face_status`, jadwal kerja hari ini, status libur/bukan hari kerja, serta status tombol absen (`can_check_in`, `can_check_out`, `attendance_enabled`).
* **Pendaftaran Wajah (`INITIAL`) & Pembaruan Mandiri (`RE_ENROLL`):**
  * **Pendaftaran Awal (`INITIAL`):** Otomatis aktif (`approved`) setelah lolos *active liveness* (MediaPipe) + **CNN Passive Anti-Spoofing (FAS)** + kualitas wajah di server, **tanpa menunggu persetujuan Admin**.
  * **Pembaruan Mandiri (`RE_ENROLL`):** Pengguna dapat memperbarui *template* wajah secara mandiri (mis. akibat *aging* / `suggest_re_enrollment: true`) dengan syarat **wajib memasukkan *password* akun saat ini** sebelum kamera dibuka/dikirim. *Template* lama tidak dihapus dan disimpan oleh server untuk audit/*rollback* Admin.
  * Memandu pengguna mengambil **3–5 pose wajah** (lurus depan, sedikit menoleh kiri, sedikit menoleh kanan) untuk membentuk *centroid* referensi.
  * Setiap *frame* wajib melewati deteksi 1 wajah dan siklus kedipan mata (*liveness*) melalui MediaPipe.
  * Menampilkan status wajah: `Belum Terdaftar` (`unregistered`), `Aktif` (`approved`), `Perlu Pembaruan Wajah` (`reenroll_required`), atau `Dinonaktifkan Admin` (`disabled`).
* **Absensi Harian (`check_in` / `check_out`, Tanpa GPS):**
  * **Validasi Pra-Kamera (dari `GET /api/v1/me/status`):**
    * Memastikan `face_status == approved`.
    * Jika hari ini bukan hari kerja (`!is_working_day`) atau merupakan hari libur (`holiday != null`), tombol absen **dinonaktifkan (disable)** disertai informasi jadwal/libur.
    * Menyesuaikan tombol aktif (`Masuk` / `Pulang`) berdasarkan `can_check_in` dan `can_check_out`. Tidak menggunakan GPS/geofencing.
  * **Mengambil Tantangan Server (`POST /api/v1/session/challenge`):** Meminta `nonce` ber-TTL dan instruksi *active challenge* acak sebelum sesi kamera dimulai.
  * ***Active Liveness Detection* (*On-Device* via MediaPipe):**
    1. *Frontal Alignment:* Memastikan tepat 1 wajah di bingkai dengan orientasi kepala layak.
    2. *Active Challenge:* Meminta pengguna mengikuti arah toleh acak sesuai respons server (`TURN_LEFT` / `TURN_RIGHT`), lalu kembali menghadap lurus.
    3. *Blink Detection:* Mendeteksi siklus kedipan mata alami (`buka -> tutup -> buka`).
  * ***Auto-Capture* & *Loose Pre-Crop* (Mendukung CNN FAS + ArcFace):**
    * Mengambil *frame* terbaik setelah *active liveness* lulus.
    * Melakukan ***pre-crop* longgar** (rasio potret dengan margin **~40%–60%** dari *bounding box* wajah, bukan crop ketat) agar detail wajah dan area konteks sekitar wajah (tepi layar/kertas/latar) tetap utuh untuk **CNN Passive Anti-Spoofing (MiniFASNet)** serta *landmark alignment* `112×112` **ArcFace** di server.
    * *Resize* maksimal `480×640` px (sisi terpanjang `<= 640` px) dan kompresi JPEG `< 150 KB` per *frame*.
  * **Penanganan Hasil Verifikasi:**
    * `ACCEPT` (`200`): Tampilkan konfirmasi sukses, waktu, status absensi (`on_time`, `late`, `early_leave`), skor kemiripan, dan skor *liveness* pasif.
    * `SOFT_REJECT` (`200`): Arahkan *retry* di pencahayaan lebih baik, tampilkan tombol **Ajukan Review Supervisor** (`POST /api/v1/attendance/{id}/request-review`), dan tampilkan saran `RE_ENROLL` bila `suggest_re_enrollment: true`.
    * `REJECT` (`200` dengan `reason_code: FACE_MISMATCH`): Tolak otomatis dan tampilkan skor & pesan yang jelas.
    * *Hard validation / policy error* (`403` / `409` / `422` / `504`): Tampilkan pesan sesuai kode *error* (`SPOOF_DETECTED`, `LIVENESS_FAILED`, `NO_FACE_DETECTED`, `MULTIPLE_FACES`, `INVALID_PASSWORD`, `NON_WORKING_DAY`, `HOLIDAY`, `OUTSIDE_WORK_HOURS`, `ALREADY_CHECKED_IN`, `ALREADY_CHECKED_OUT`, `CHECK_IN_REQUIRED`, `TEMPLATE_VERSION_MISMATCH`, `FACE_NOT_APPROVED`, `SERVICE_TIMEOUT`).
* **Riwayat Absensi:**
  * Menampilkan log `check_in` dan `check_out`, tanggal, jam, status absensi (`on_time`, `late`, `early_leave`), skor *cosine similarity*, skor FAS, dan status keputusan (`ACCEPT`, `SOFT_REJECT`, `REJECT`, `OVERRIDE_APPROVED`).

## 4. Kontrak Integrasi Mobile ↔ Backend Utama

* `POST /api/v1/auth/login` — autentikasi email/NIK + *password*.
* `POST /api/v1/auth/logout` — cabut *token* Sanctum.
* `GET /api/v1/me/status` — profil, `face_status`, jadwal hari ini, status libur, dan flag `attendance_enabled`.
* `POST /api/v1/session/challenge` — minta `nonce` ber-TTL dan instruksi *active challenge*.
* `POST /api/v1/face/enroll` — `multipart/form-data`: `mode` (`INITIAL` | `RE_ENROLL`), `password` (wajib jika `RE_ENROLL`), `nonce`, `liveness_verified`, `photos[]` (3–5 JPEG *pre-crop* longgar), opsional `test_label`.
* `POST /api/v1/attendance/submit` — `multipart/form-data`: `type` (`check_in` | `check_out`), `photo` (JPEG *pre-crop* longgar), `liveness_verified`, `nonce`, `captured_at`, opsional `blur_score`, `yaw_deg`, `pitch_deg`, `test_label`.
* `GET /api/v1/attendance/history` — daftar riwayat absensi pribadi.
* `POST /api/v1/attendance/{id}/request-review` — ajukan *review* supervisor untuk hasil `SOFT_REJECT`.

## 5. Kebutuhan Non-Fungsional

* *Throttling* pemrosesan *frame* kamera agar tetap responsif (target 15–24 FPS di perangkat kelas menengah).
* *Timeout* *active liveness check* maksimal 15 detik; jika gagal atau `nonce` kedaluwarsa, minta *challenge* baru dari server.
* Tidak menyimpan *frame* biometrik mentah di galeri publik perangkat.
* Mode pengujian skripsi (opsional, tersembunyi/flag *dev*): memungkinkan pemilihan `test_label` (`genuine`, `impostor`, `spoof_photo`, `spoof_screen`, `spoof_video`) saat mengumpulkan dataset evaluasi Bab 4.

## 6. Struktur Folder yang Disarankan

```text
mobile_app/
├── lib/
│   ├── core/
│   │   ├── api/            # Dio client, interceptor Bearer Token, X-Request-Id, X-Device-Id
│   │   ├── config/         # baseUrl API, timeout, flag mode uji (test_label)
│   │   ├── errors/         # Mapping kode error (401/403/409/422/504) ke pesan UI
│   │   ├── router/         # Navigasi & auth guard
│   │   ├── security/       # SecureStorage untuk token & device_id
│   │   ├── utils/          # Kompresi JPEG, loose pre-crop (margin 40%-60%, max 480x640)
│   │   └── widgets/        # Komponen UI bersama
│   ├── shared/
│   │   └── liveness/       # Pipeline kamera & MediaPipe active liveness (dipakai enroll & attendance)
│   ├── features/
│   │   ├── auth/           # data/, models/, presentation/ — login email/NIK + status harian
│   │   ├── face_enroll/    # data/, models/, presentation/ — INITIAL otomatis & RE_ENROLL (+ password)
│   │   ├── attendance/     # data/, models/, presentation/ — validasi jadwal/libur, challenge, decision zones
│   │   └── history/        # data/, models/, presentation/ — log check_in/check_out, skor, FAS & keputusan
│   ├── app.dart
│   └── main.dart
└── test/                   # Unit & widget test (error mapping, pre-crop, decision handler)
```

## 7. Panduan Eksekusi *Step-by-Step*

1. **Setup Proyek & Dependensi:** Inisialisasi Flutter, pasang paket kamera, MediaPipe/deteksi wajah, Dio, *secure storage*, pemrosesan gambar, dan UUID; atur izin kamera di `AndroidManifest.xml` dan `Info.plist`.
2. **Modul Autentikasi & Status Harian:** Bangun *login*, interceptor `Authorization`, `X-Request-Id`, `X-Device-Id`, serta konsumsi `GET /api/v1/me/status` (termasuk *disable* tombol saat hari libur/bukan hari kerja).
3. **Modul *Active Liveness* & *Loose Pre-Crop*:** Implementasikan *throttling* 15–24 FPS, panggilan `POST /api/v1/session/challenge`, validasi 1 wajah, toleh sesuai instruksi server, kedipan mata, *timeout* 15 detik, *pre-crop* longgar (margin 40%–60%, `<= 480×640` px, `< 150 KB`).
4. **Alur `INITIAL` & `RE_ENROLL` Mandiri:** Bangun layar panduan 3–5 pose; untuk `RE_ENROLL`, tambahkan konfirmasi *password* akun sebelum mengirim ke `/api/v1/face/enroll`.
5. **Alur Absensi & Decision Zones:** Hubungkan ke `/api/v1/attendance/submit`, tangani UI `ACCEPT`, `SOFT_REJECT` (*retry* / ajukan *review* supervisor / saran `RE_ENROLL`), `REJECT`, dan *error* `403`/`409`/`422`/`504`.
6. **Pengujian Perangkat Nyata & Data Evaluasi Skripsi:** Uji pada perangkat Android untuk skenario *genuine*, *impostor*, dan *spoof* (foto cetak, layar HP, video) guna mengisi metrik evaluasi Bab 4 dan mengkalibrasi *threshold*.
