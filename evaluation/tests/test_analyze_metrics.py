"""Unit test untuk evaluation/analyze_metrics.py."""

from __future__ import annotations

import csv
from pathlib import Path

from evaluation.analyze_metrics import analyze_csv, main


def _write_sample_csv(csv_path: Path) -> None:
    headers = [
        "event_id",
        "user_id",
        "type",
        "date",
        "cosine_similarity",
        "fas_score",
        "det_score",
        "decision",
        "reason_code",
        "is_outlier_suspect",
        "test_label",
        "timing_decode_ms",
        "timing_fas_ms",
        "timing_detect_align_ms",
        "timing_embed_ms",
        "timing_total_ms",
        "model_version",
        "fas_model_version",
        "http_status",
        "active_liveness_passed",
        "is_evaluation_probe",
        "attendance_event_id",
    ]
    rows = [
        # Genuine samples (including low light & aging outlier)
        [1, 10, "check_in", "2026-12-22", "0.8120", "0.9450", "0.8900", "ACCEPT", "", "false", "genuine", "3.2", "11.5", "20.1", "0.3", "35.1", "buffalo_l", "minifasnet_v2_onnx", 200, "true", "true", ""],
        [2, 10, "check_in", "2026-12-22", "0.7420", "0.8890", "0.8600", "ACCEPT", "", "false", "genuine_glasses", "3.5", "12.0", "21.4", "0.3", "37.2", "buffalo_l", "minifasnet_v2_onnx", 200, "true", "true", ""],
        [3, 10, "check_in", "2026-12-22", "0.4150", "0.8600", "0.8100", "SOFT_REJECT", "BORDERLINE_SCORE", "true", "genuine_low_light", "3.4", "11.8", "20.5", "0.2", "35.9", "buffalo_l", "minifasnet_v2_onnx", 200, "true", "true", ""],
        [4, 10, "check_in", "2026-12-22", "0.1403", "0.9010", "0.8429", "REJECT", "FACE_MISMATCH", "true", "genuine_aging", "3.1", "11.1", "19.8", "0.2", "34.2", "buffalo_l", "minifasnet_v2_onnx", 200, "true", "true", ""],
        # Impostor samples
        [5, 10, "check_in", "2026-12-22", "0.1120", "0.9200", "0.8800", "REJECT", "FACE_MISMATCH", "true", "impostor", "3.0", "11.4", "20.0", "0.3", "34.7", "buffalo_l", "minifasnet_v2_onnx", 200, "true", "true", ""],
        [6, 10, "check_in", "2026-12-22", "0.2210", "0.9100", "0.8700", "REJECT", "FACE_MISMATCH", "true", "impostor", "3.1", "11.9", "20.2", "0.2", "35.4", "buffalo_l", "minifasnet_v2_onnx", 200, "true", "true", ""],
        # Spoof samples: passive MiniFASNet test (active_liveness_passed=false) & hybrid liveness block
        [7, 10, "check_in", "2026-12-22", "0.6900", "0.1200", "0.8750", "HARD_REJECT", "SPOOF_DETECTED", "false", "'=spoof_photo", "2.9", "10.8", "18.9", "0.2", "32.8", "buffalo_l", "minifasnet_v2_onnx", 422, "false", "true", ""],
        [8, 10, "check_in", "2026-12-22", "0.7100", "0.1950", "0.8820", "HARD_REJECT", "SPOOF_DETECTED", "false", "spoof_screen", "3.0", "11.2", "19.3", "0.2", "33.7", "buffalo_l", "minifasnet_v2_onnx", 422, "false", "true", ""],
        [9, 10, "check_in", "2026-12-22", "0.7250", "0.2400", "0.8950", "HARD_REJECT", "SPOOF_DETECTED", "false", "spoof_video", "3.3", "11.6", "20.4", "0.2", "35.5", "buffalo_l", "minifasnet_v2_onnx", 422, "true", "true", ""],
        [10, 10, "check_in", "2026-12-22", "", "", "", "HARD_REJECT", "LIVENESS_FAILED", "false", "spoof_photo", "", "", "", "", "", "buffalo_l", "minifasnet_v2_onnx", 422, "false", "true", ""],
    ]
    with csv_path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(headers)
        writer.writerows(rows)


def test_analyze_csv_generates_all_bab4_metrics_and_artifacts(tmp_path: Path) -> None:
    csv_file = tmp_path / "export.csv"
    out_dir = tmp_path / "out"
    _write_sample_csv(csv_file)

    # Catatan: baris ke-7 memakai "'=spoof_photo" (hasil sanitasi CSV) -> dibersihkan menjadi "=spoof_photo" atau kita cek normalisasi
    result = analyze_csv(
        input_csv=csv_file,
        output_dir=out_dir,
        threshold_accept=0.50,
        threshold_soft_reject=0.30,
        threshold_fas=0.50,
    )

    assert result["total_records"] == 10
    assert result["eer_summary"]["n_genuine"] == 4
    assert result["eer_summary"]["n_impostor"] == 2
    assert result["eer_summary"]["zero_far_min_threshold"] == 0.23

    # Verifikasi zona genuine pada t_accept=0.50, t_soft=0.30 -> 2 ACCEPT, 1 SOFT_REJECT, 1 REJECT
    zones = result["confusion_matrices"]["verification_zones"]
    assert zones["genuine"] == {"ACCEPT": 2, "SOFT_REJECT": 1, "REJECT": 1}
    assert zones["impostor"] == {"ACCEPT": 0, "SOFT_REJECT": 0, "REJECT": 2}

    # Anti-spoofing passive: semua spoof fas_score < 0.50 dan semua bona fide >= 0.86 -> APCER=0%, BPCER=0%
    pas = result["fas_summary"]["passive"]
    assert pas["apcer_iso_pct"] == 0.0
    assert pas["bpcer_pct"] == 0.0
    assert pas["acer_pct"] == 0.0

    # Semua berkas output terbuat lengkap
    expected_files = [
        "score_distribution.csv",
        "far_frr_curve.csv",
        "far_frr_curve.png",
        "fas_curve.csv",
        "fas_curve.png",
        "confusion_matrix.csv",
        "confusion_matrix.png",
        "latency_summary.csv",
        "summary_report.md",
    ]
    for fname in expected_files:
        assert (out_dir / fname).is_file(), f"Missing output file: {fname}"


def test_cli_entrypoint_runs_cleanly(tmp_path: Path) -> None:
    csv_file = tmp_path / "cli_export.csv"
    out_dir = tmp_path / "cli_out"
    _write_sample_csv(csv_file)

    rc = main(["--input", str(csv_file), "--output-dir", str(out_dir)])
    assert rc == 0
    assert (out_dir / "summary_report.md").is_file()
