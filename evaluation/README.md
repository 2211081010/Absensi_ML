# Tahap 4 — Panduan Pengujian Lapangan & Evaluasi Bab 4 (`evaluation/`)

Panduan ringkas pelaksanaan protokol **Task 4.1–4.5** ([04-evaluation.md](../doc/work-plan/04-evaluation.md)) agar seluruh sampel uji perangkat nyata tercatat **100% utuh (*append-only*)** di sistem tanpa mengotori kehadiran resmi karyawan.

---

## 1. Persiapan Server & Google Colab

1. Jalankan `ai_service/colab_runner.ipynb` di Google Colab dan salin URL HTTPS tunnel ke `backend_web/.env` (`AI_SERVICE_URL=...`).
2. Aktifkan mode evaluasi di `backend_web/.env` selama sesi pengumpulan data Bab 4:
   ```env
   EVALUATION_MODE_ENABLED=true
   EVALUATION_SAVE_DEBUG_CROPS=false
   ```
   > Setel `EVALUATION_SAVE_DEBUG_CROPS=true` **sementara saja** ketika ingin mengambil contoh gambar **Task 4.2** (`1_loose_precrop.jpg` → `2_fas_context_crop.jpg` → `3_aligned_112x112.jpg` tersimpan otomatis di `backend_web/storage/app/private/evaluation_debug/{log_id}/`), lalu kembalikan ke `false` agar respons tunnel tetap cepat.
3. Jalankan migrasi terbaru di `backend_web/`:
   ```powershell
   php artisan migrate
   ```

---

## 2. Pengumpulan Sampel di Perangkat Android Nyata (Task 4.1)

Secara default aplikasi Mobile tampil **100% bersih tanpa menu *Dev Tools* / Pengaturan Server**.

1. **Aktifkan Mode Pengujian (Tap 5×):**
   - Ketuk **5×** teks versi `Absensi Wajah v1.0.0 • FurgeTech` di bagian bawah **Halaman Login**, *atau* baris **Versi Aplikasi** pada tab **Akun**.
   - Ketuk **5× lagi** kapan saja untuk menyembunyikan kembali seluruh menu *Dev Tools* ke tampilan produksi bersih (alamat `baseUrl` server yang sudah disetel tetap dipertahankan).
2. Buka **Pengaturan Server & Pengujian**:
   - Setel URL Laravel Anda dan klik **Tes Koneksi**.
   - Pilih **Label Skenario Uji Default** (`test_label`):
     - `genuine`, `genuine_low_light`, `genuine_glasses`, `genuine_aging`
     - `impostor` (orang lain mencoba verifikasi pada akun yang sedang login)
     - `spoof_photo` (foto cetak kertas), `spoof_screen` (foto di layar HP/monitor), `spoof_video` (rekaman video wajah di layar)
   - Pastikan toggle **"Simpan sebagai sampel evaluasi saja"** menyala (`ON`) agar Anda bisa mengambil puluhan sampel beruntun di akun & hari yang sama tanpa terblokir `ALREADY_CHECKED_IN`.
3. **Dua Mode Pengujian Anti-Spoofing (`spoof_*`):**
   - **Mode A — Uji Hybrid Liveness Penuh** (*toggle Bypass Active Liveness* = `OFF`):
     Menguji kombinasi **Google ML Kit Active Liveness + MiniFASNet**. Bila foto cetak/layar tertahan *timeout* 15 detik di HP, tekan **"Catat Gagal Liveness ke Log Uji"** agar percobaan tersebut terekam sebagai `HARD_REJECT` (`LIVENESS_FAILED`) di server.
   - **Mode B — Uji Murni Passive MiniFASNet** (*toggle Bypass Active Liveness* = `ON`):
     Begitu 1 wajah pada foto cetak/layar terdeteksi stabil, aplikasi langsung menangkap *loose pre-crop* dan mengirimkannya ke MiniFASNet sehingga skor `fas_score`, `det_score`, dan `timing_ms` tercatat penuh di `evaluation_logs` (termasuk saat ditolak `422 SPOOF_DETECTED`) untuk perhitungan kurva **APCER / BPCER / ACER**.

---

## 3. Ekspor CSV & Analisis Metrik Otomatis (Task 4.3)

1. Masuk ke **Web Admin** → menu **Ekspor Evaluasi** (`/admin/evaluation-export`), lalu klik **Unduh CSV Evaluasi**.
2. Jalankan skrip analisis menggunakan environment Python `ai_service`:
   ```powershell
   ai_service\.venv\Scripts\python.exe -m evaluation.analyze_metrics `
     --input "evaluation/data/evaluation_metrics.csv" `
     --output-dir "evaluation/output" `
     --threshold-accept 0.50 `
     --threshold-soft-reject 0.30 `
     --threshold-fas 0.50
   ```
3. Berkas siap pakai untuk Bab 4 akan muncul di `evaluation/output/`:
   - `summary_report.md` — tabel ringkasan siap salin ke naskah Bab 4 + rekomendasi *threshold* kalibrasi
   - `score_distribution.csv` — statistik skor per kategori & `test_label`
   - `far_frr_curve.csv` & `far_frr_curve.png` — kurva FAR/FRR dan nilai **EER**
   - `fas_curve.csv` & `fas_curve.png` — kurva **APCER / BPCER / ACER** (ISO/IEC 30107-3)
   - `confusion_matrix.csv` & `confusion_matrix.png` — *confusion matrix* verifikasi & anti-spoofing
   - `latency_summary.csv` — `mean`, `std`, `min`, `median`, `p95`, `max` per tahap (`decode`, `detect_align`, `fas`, `embed`, `total`)

---

## 4. Kalibrasi Threshold Final & Validasi Sistem (Task 4.4 & 4.5)

1. Salin rekomendasi *threshold* final dari `summary_report.md` ke menu **Pengaturan Absensi** di Web Admin (`threshold_accept`, `threshold_soft_reject`, `threshold_fas`), lalu catat angka finalnya di `doc/time-line-work/LOG.md`.
2. Kembalikan `EVALUATION_MODE_ENABLED=false` dan `EVALUATION_SAVE_DEBUG_CROPS=false` di `backend_web/.env`, serta kunci Mode Pengujian di Mobile (Tap 5× versi) untuk menjalankan **Checklist Validasi Akhir (Task 4.5)** dalam kondisi produksi murni.
