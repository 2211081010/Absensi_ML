# Work Plan 04 — Pengujian Lapangan & Evaluasi Skripsi (`evaluation/`)

Acuan detail: Bagian 7 `doc/prd/PRD 4 Integrasi Kontrak API Keamanan Audit.md`.

**Milestone Selesai:** Dataset nyata diekspor dari Web Admin, metrik Bab 4 (FAR/FRR/EER, APCER/BPCER, *confusion matrix*, latensi) dihasilkan, dan *threshold* final dikunci.

## Checklist

- [ ] **4.1 Pengumpulan sampel perangkat nyata**
  - Done: Minimal 2 perangkat Android; skenario `genuine`, `impostor`, `spoof_photo`, `spoof_screen`, `spoof_video`, variasi cahaya, kacamata, dan *aging* (memakai `test_label`).
- [ ] **4.2 Dokumentasi visual *crop* & *alignment***
  - Done: Aktifkan `return_debug_crops: true` sementara di Colab untuk menyimpan contoh *loose pre-crop* → crop konteks FAS → *aligned* `112×112` sebagai gambar laporan Bab 4.
- [ ] **4.3 Skrip analisis CSV (`evaluation/`)**
  - Target: `evaluation/analyze_metrics.py` (input CSV ekspor Web Admin).
  - Done: Output distribusi skor, kurva **FAR/FRR/EER**, metrik anti-spoofing (**APCER/BPCER/ACER**), *confusion matrix*, dan tabel latensi per tahap (`decode`, `detect_align`, `fas`, `embed`, `total`).
- [ ] **4.4 Kalibrasi & penguncian *threshold* final**
  - Done: Perbarui `threshold_accept`, `threshold_soft_reject`, dan `threshold_fas` di `attendance_settings`; catat nilai final di `doc/time-line-work/LOG.md`.
- [ ] **4.5 Checklist validasi akhir sistem**
  - Done: `INITIAL` otomatis aktif, `RE_ENROLL` password + *rollback* OK, libur/bukan hari kerja disable & `403`, `late`/`early_leave` (10 menit) OK, *spoof* `422`, *replay* `nonce` `409`, idempotensi `X-Request-Id` OK, *timeout* Colab `504` OK.
