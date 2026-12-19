# Decisions Log (Mini ADR)

Catatan ringkas alasan keputusan teknis agar tidak diubah balik pada sesi/akun berikutnya.

## D-01: Model CNN Pretrained (`buffalo_l` + MiniFASNet), Bukan Training dari Nol
- **Keputusan:** Memakai `buffalo_l` (**SCRFD** + **ArcFace ResNet-50**, 512-D L2-normalized) dan **MiniFASNet ONNX** (*Silent-Face-Anti-Spoofing*).
- **Alasan:** Tujuan skripsi adalah menghasilkan produk absensi wajah berbasis CNN yang akurat dan siap diuji; bukan melatih arsitektur dari nol.

## D-02: Hybrid Liveness (*Active* On-Device + *Passive* Server-Side)
- **Keputusan:** MediaPipe *on-device* (`active challenge` + *blink*) dipadukan dengan CNN MiniFASNet di FastAPI (`passive anti-spoofing`).
- **Alasan:** Flag `liveness_verified=true` dari klien mudah dipalsukan; MiniFASNet ringan (~5–15 ms/frame GPU T4, ~20–60 ms CPU) dan memperkuat evaluasi anti-spoofing Bab 4.

## D-03: *Loose Pre-Crop* Mobile & Penyimpanan Bukti Ringan di Laravel
- **Keputusan:** Flutter mengirim foto *pre-crop* longgar (margin ~40%–60%, maks `480×640` px, `< 150 KB`). Laravel menyimpannya di *private storage*; FastAPI hanya membalas JSON + `bbox`/`landmarks` (dan `debug_crops` hanya bila `return_debug_crops: true`).
- **Alasan:** MiniFASNet memerlukan konteks sekitar wajah (`2.7×`/`4.0×` bbox) untuk mendeteksi tepi layar/kertas, sekaligus menjaga respons tunnel Google Colab tetap cepat dan ringan.

## D-04: Absensi 2×/Hari (`attendance_events`) Tanpa GPS
- **Keputusan:** Menggunakan 1 baris per event dengan indeks unik `(user_id, date, type)` (`check_in` / `check_out`), toleransi telat & pulang cepat default `10` menit, `work_days`, serta tabel `holidays`. Tanpa GPS/geofencing.
- **Alasan:** Menghindari benturan kolom `request_id`/`nonce`/`score`/`photo_path`/`override` antara `check_in` dan `check_out` serta menyederhanakan skema sesuai kebutuhan prototype.

## D-05: `INITIAL` Otomatis Aktif & `RE_ENROLL` Mandiri Berpassword
- **Keputusan:** Pembuatan akun hanya oleh Admin. `INITIAL` otomatis `approved` bila lolos *liveness* + FAS. `RE_ENROLL` mandiri tanpa approval Admin, wajib konfirmasi *password* akun, menyimpan *template* lama (`is_active=false`) untuk audit & *rollback*.
- **Alasan:** UX lebih dinamis tanpa mengorbankan keamanan akun atau jejak audit perubahan biometrik.

## D-06: HTTP `200` untuk Klasifikasi Wajah vs `422` untuk Validasi Keras
- **Keputusan:** `ACCEPT`, `SOFT_REJECT`, dan `REJECT` (`reason_code: FACE_MISMATCH`) mengembalikan HTTP `200`; kegagalan validasi keras (`SPOOF_DETECTED`, `LIVENESS_FAILED`, `NO_FACE_DETECTED`, `MULTIPLE_FACES`, `LOW_FACE_QUALITY`, `INVALID_PASSWORD`, `EMBEDDING_NORM_INVALID`) mengembalikan `422`.
- **Alasan:** Konsistensi kontrak JSON absensi agar skor & flag selalu terbaca seragam oleh Flutter.

## D-07: Google Colab + Tunnel untuk AI Service
- **Keputusan:** Menjalankan FastAPI di Google Colab (`ngrok`/`cloudflared`), dengan `AI_SERVICE_URL` disimpan di `.env` Laravel. Docker disimpan sebagai opsi produksi lanjutan.
- **Alasan:** Proyek ini adalah *prototype* skripsi sehingga hemat biaya infrastruktur dan tetap fleksibel lewat gateway Laravel.

## D-08: Tidak Menurunkan Threshold Global untuk *Age-Gap*
- **Keputusan:** Kasus *outlier*/*age-gap* (seperti `person_04/probe_08.jpg`, skor `0.1403` pada baseline VGGFace2) ditangani via `SOFT_REJECT` (*retry*, *review* supervisor, atau `RE_ENROLL`), bukan menurunkan *threshold* global.
- **Alasan:** Menjaga FAR tetap rendah tanpa memblokir pengguna sah.

## D-09: Tanpa `V1` di Struktur Folder
- **Keputusan:** Folder kode menggunakan nama bersih (`app/Http/Controllers/Api/`, bukan `Api/V1/`), sedangkan URL endpoint tetap `/api/v1/...`.
- **Alasan:** Struktur folder lebih sederhana dan rapi untuk skala proyek.
