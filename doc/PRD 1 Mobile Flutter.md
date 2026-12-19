# PRD 1: Aplikasi Mobile User (Flutter \+ MediaPipe)

## 1\. Tujuan Komponen

Menyediakan antarmuka mobile bagi karyawan untuk melakukan autentikasi sesi, pendaftaran wajah (*enrollment* & *re-enrollment*), absensi harian (*check-in* / *check-out*) dengan *liveness detection* *on-device* via MediaPipe, penanganan zona keputusan (`ACCEPT`, `SOFT_REJECT`, `REJECT`), pengumpulan sampel kalibrasi perangkat nyata, serta melihat riwayat kehadiran pribadi.

## 2\. Konteks Teknis & Baseline Eksperimen

* **Arsitektur komunikasi:** Flutter Mobile hanya berkomunikasi dengan Backend Utama (HTTPS / REST JSON \+ `multipart/form-data`). Flutter **dilarang** mengakses Python AI Service secara langsung.  
* **Model & ruang fitur referensi:** InsightFace `buffalo_l` (ArcFace, 512-D, L2-normalized, metrik *cosine similarity*).  
* **Baseline evaluasi VGGFace2 (15 identitas, 225 file, 0 error):**  
  * *Genuine* (`n=150`): `min=0.1403`, `p5=0.5501`, `median=0.7478`, `max=0.8977`.  
  * *Impostor* (`n=2100`): `min=-0.2067`, `median=-0.0001`, `p95=0.1131`, `p99=0.1645`, `max=0.2461`.  
  * Rentang `FAR=0%` pada uji awal: `0.250–0.600` (FRR `0.667%` di `0.250`).  
  * Kasus *outlier* terkonfirmasi: `person_04/probe_08.jpg` (`0.1403`, `det_score=0.8429`) akibat *age-gap* ekstrem; setelah pencatatan audit, FRR *post-audit* menjadi `0.000%`.  
* **Implikasi langsung ke Mobile:** Klien tidak boleh meminta penurunan *threshold* global untuk kasus *age-gap*/*aging*; sebagai gantinya, klien wajib mendukung alur `SOFT_REJECT` (*retry* pencahayaan, *review* supervisor, dan `RE_ENROLL`).

## 3\. Kebutuhan Fungsional

* **Autentikasi & Keamanan Sesi:**  
  * *Login* menggunakan email atau NIK dan *password* dari Admin perusahaan.  
  * Penyimpanan `Bearer Token` dan `device_id` secara aman di *secure storage*.  
  * Penyisipan otomatis *header* `Authorization`, `Accept: application/json`, `X-Request-Id` (UUIDv4 unik per permintaan), dan `X-Device-Id`.  
* **Pendaftaran Wajah (*Enrollment* & *Re-Enrollment*):**  
  * Memandu pengguna mengambil 3–5 pose wajah (menghadap lurus depan, sedikit menoleh kiri, sedikit menoleh kanan) untuk membentuk *centroid* referensi.  
  * Setiap *frame* wajib melewati deteksi wajah tunggal dan siklus kedipan mata (*liveness*) melalui MediaPipe.  
  * Mendukung mode `INITIAL` (pendaftaran awal) dan `RE_ENROLL` (pembaruan *template* akibat *aging* / `suggest_re_enrollment: true`).  
  * Menampilkan status pendaftaran: `Belum Terdaftar`, `Menunggu Persetujuan Admin`, `Aktif`, `Ditolak`, atau `Perlu Pembaruan Wajah`.  
* **Absensi Harian (*Check-in* / *Check-out*):**  
  * **Validasi Pra-Kamera:** Mengecek apakah `face_status == approved` dan tombol absen sesuai dengan status kehadiran hari ini.  
  * ***Liveness Detection*** **(*On-Device* via MediaPipe):**  
    1. *Frontal Alignment:* Memastikan tepat 1 wajah di bingkai dengan orientasi kepala layak.  
    2. *Active Challenge:* Meminta pengguna menoleh kiri/kanan acak lalu kembali menghadap lurus dengan `nonce` sesi ber-TTL.  
    3. *Blink Detection:* Mendeteksi siklus kedipan mata alami (`buka -> tutup -> buka`).  
  * ***Auto-Capture*** **& *Preprocessing*:** Mengambil *frame* terbaik setelah *liveness* lulus, *auto-crop* dengan margin \~20%, *resize* maksimal `320x320` piksel, dan kompresi JPEG `< 100 KB` per *frame*.  
  * **Penanganan Hasil Verifikasi:**  
    * `ACCEPT`: Tampilkan konfirmasi sukses, waktu, status ketepatan waktu, dan skor kemiripan.  
    * `SOFT_REJECT`: Arahkan *retry* di pencahayaan lebih baik, tampilkan opsi pengajuan *review* supervisor, dan tampilkan saran *re-enrollment* bila `suggest_re_enrollment: true`.  
    * `REJECT`: Tolak otomatis dan tampilkan pesan sesuai kode *error* (`FACE_MISMATCH`, `LIVENESS_FAILED`, `TEMPLATE_VERSION_MISMATCH`, `FACE_NOT_APPROVED`, `ALREADY_CHECKED_IN`, `NO_FACE_DETECTED`, `MULTIPLE_FACES`, `SERVICE_TIMEOUT`).  
* **Riwayat Absensi:**  
  * Menampilkan daftar log jam masuk, jam pulang, skor kecocokan, status keputusan (`ACCEPT`, `SOFT_REJECT`, `REJECT`, `OVERRIDE_APPROVED`), dan status ketepatan waktu.

## 4\. Kontrak Integrasi Mobile \<-\> Backend Utama

* **Pendaftaran / *Re-Enrollment* (`POST /api/v1/face/enroll`):** `multipart/form-data` dengan `mode` (`INITIAL` \| `RE_ENROLL`), `nonce`, `liveness_verified`, dan `photos[]` (3–5 JPEG hasil *auto-crop*).  
* **Absensi Harian (`POST /api/v1/attendance/submit`):** `multipart/form-data` dengan `type` (`check_in` \| `check_out`), `photo` (JPEG), `liveness_verified`, `nonce`, dan `captured_at`.  
* **Metadata audit & kalibrasi:** Sertakan `request_id`, `nonce`, `captured_at`, `blur_score`, `yaw_deg`, dan `pitch_deg` bila tersedia.

## 5\. Kebutuhan Non-Fungsional

* *Throttling* pemrosesan *frame* kamera agar tetap responsif (target 15–24 FPS di perangkat kelas menengah).  
* *Timeout* *liveness check* maksimal 15 detik; jika gagal atau `nonce` kedaluwarsa, reset tantangan secara otomatis.  
* Keamanan *payload*: hindari penyimpanan *frame* biometrik mentah di galeri publik perangkat.

## 6\. Struktur Folder yang Disarankan

```
lib/
├── core/
│   ├── api/            # Dio client, interceptor Bearer Token, X-Request-Id, X-Device-Id
│   ├── security/       # SecureStorage untuk token & device_id
│   └── utils/          # Kompresi JPEG, auto-crop margin ~20%
├── features/
│   ├── auth/           # Login email/NIK + password
│   ├── face_enroll/    # Panduan 3-5 pose + MediaPipe liveness (INITIAL & RE_ENROLL)
│   ├── attendance/     # Validasi pra-kamera, challenge, auto-capture, handler ACCEPT/SOFT_REJECT/REJECT
│   └── history/        # Log jam masuk/pulang, skor kemiripan & status keputusan
└── main.dart
```

## 7\. Panduan Eksekusi *Step-by-Step*

1. **Setup Proyek & Dependensi:** Inisialisasi proyek Flutter, pasang paket kamera, deteksi wajah/MediaPipe, HTTP client, *secure storage*, pemrosesan gambar, dan UUID; atur izin kamera pada `AndroidManifest.xml` dan `Info.plist`.  
2. **Modul Autentikasi & HTTP Client:** Bangun *interceptor* untuk menyisipkan `Authorization: Bearer <token>`, `X-Request-Id`, dan `X-Device-Id`, serta tangani *error* `401`/`403`/`409`/`422`/`504`.  
3. **Modul *On-Device Liveness* & *Auto-Capture*:** Implementasikan *throttling* 15–24 FPS, validasi 1 wajah, *active challenge* \+ kedipan mata, *timeout* 15 detik, *auto-crop* margin \~20%, dan kompresi JPEG `<= 320x320` px (`< 100 KB`).  
4. **Alur Pendaftaran Wajah (`INITIAL` & `RE_ENROLL`):** Bangun layar panduan 3–5 pose, kirim `photos[]` \+ `nonce` ke `/api/v1/face/enroll`, dan tampilkan status persetujuan Admin.  
5. **Alur Absensi & Penanganan *Decision Zones*:** Hubungkan ke `/api/v1/attendance/submit`, lalu implementasikan UI khusus untuk `ACCEPT`, `SOFT_REJECT` (*retry* cahaya / *review* supervisor / saran *re-enroll*), dan `REJECT`.  
6. **Pengujian Perangkat Nyata & Kalibrasi:** Uji minimal pada 2 perangkat Android di berbagai kondisi cahaya, sudut, kacamata, dan *aging*; kumpulkan sampel *genuine* & *impostor* dari kamera depan HP untuk mengunci *threshold* final bersama tim Backend & AI Service.