"""Analisis metrik evaluasi Bab 4 Skripsi dari CSV ekspor Web Admin.

Menghasilkan:
1. score_distribution.csv   - Statistik skor cosine, FAS, dan deteksi per grup & test_label
2. far_frr_curve.csv/.png   - Kurva FAR, FRR, dan estimasi EER (Equal Error Rate)
3. fas_curve.csv/.png       - Metrik anti-spoofing ISO/IEC 30107-3 (APCER, BPCER, ACER)
4. confusion_matrix.csv/.png- Confusion matrix verifikasi wajah & anti-spoofing
5. latency_summary.csv      - Statistik latensi per tahap (decode, detect_align, fas, embed, total)
6. summary_report.md        - Ringkasan tabel Bab 4 + rekomendasi kalibrasi threshold final
"""

from __future__ import annotations

import argparse
import csv
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Sequence

import numpy as np
from PIL import Image, ImageDraw, ImageFont


@dataclass(slots=True)
class EvalRecord:
    event_id: str
    user_id: str
    att_type: str
    date: str
    cosine_similarity: float | None
    fas_score: float | None
    det_score: float | None
    decision: str
    reason_code: str
    is_outlier_suspect: bool
    test_label: str
    timing_decode_ms: float | None
    timing_fas_ms: float | None
    timing_detect_align_ms: float | None
    timing_embed_ms: float | None
    timing_total_ms: float | None
    model_version: str
    fas_model_version: str
    http_status: int
    active_liveness_passed: bool
    is_evaluation_probe: bool

    @property
    def category(self) -> str:
        lbl = self.test_label.lstrip("=+-@").strip().lower()
        if lbl == "genuine" or lbl.startswith("genuine_"):
            return "genuine"
        if lbl == "impostor" or lbl.startswith("impostor_"):
            return "impostor"
        if lbl == "spoof" or lbl.startswith("spoof_"):
            return "spoof"
        return "unlabeled"

    @property
    def is_bona_fide(self) -> bool:
        return self.category in ("genuine", "impostor")


def _clean_text(raw: str | None) -> str:
    if raw is None:
        return ""
    val = raw.strip()
    if len(val) >= 2 and val[0] == "'" and val[1] in ("=", "+", "-", "@", "\t", "\r"):
        val = val[1:].strip()
    return val


def _parse_float(raw: str | None) -> float | None:
    txt = _clean_text(raw)
    if txt == "":
        return None
    try:
        v = float(txt)
        return v if math.isfinite(v) else None
    except ValueError:
        return None


def _parse_bool(raw: str | None, default: bool = False) -> bool:
    txt = _clean_text(raw).lower()
    if txt in ("true", "1", "yes"):
        return True
    if txt in ("false", "0", "no"):
        return False
    return default


def _parse_int(raw: str | None, default: int = 200) -> int:
    txt = _clean_text(raw)
    if txt == "":
        return default
    try:
        return int(txt)
    except ValueError:
        return default


def load_records(csv_path: Path) -> list[EvalRecord]:
    """Membaca CSV ekspor EvaluationCsvExporter menjadi daftar EvalRecord bersih."""
    records: list[EvalRecord] = []
    with csv_path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        for row in reader:
            records.append(
                EvalRecord(
                    event_id=_clean_text(row.get("event_id")),
                    user_id=_clean_text(row.get("user_id")),
                    att_type=_clean_text(row.get("type")),
                    date=_clean_text(row.get("date")),
                    cosine_similarity=_parse_float(row.get("cosine_similarity")),
                    fas_score=_parse_float(row.get("fas_score")),
                    det_score=_parse_float(row.get("det_score")),
                    decision=_clean_text(row.get("decision")).upper(),
                    reason_code=_clean_text(row.get("reason_code")).upper(),
                    is_outlier_suspect=_parse_bool(row.get("is_outlier_suspect"), False),
                    test_label=_clean_text(row.get("test_label")).lower(),
                    timing_decode_ms=_parse_float(row.get("timing_decode_ms")),
                    timing_fas_ms=_parse_float(row.get("timing_fas_ms")),
                    timing_detect_align_ms=_parse_float(row.get("timing_detect_align_ms")),
                    timing_embed_ms=_parse_float(row.get("timing_embed_ms")),
                    timing_total_ms=_parse_float(row.get("timing_total_ms")),
                    model_version=_clean_text(row.get("model_version")),
                    fas_model_version=_clean_text(row.get("fas_model_version")),
                    http_status=_parse_int(row.get("http_status"), 200),
                    active_liveness_passed=_parse_bool(
                        row.get("active_liveness_passed"), default=True
                    ),
                    is_evaluation_probe=_parse_bool(
                        row.get("is_evaluation_probe"), default=False
                    ),
                )
            )
    return records


def _vector_stats(values: Sequence[float]) -> dict[str, float | int | None]:
    if not values:
        return {
            "count": 0,
            "min": None,
            "p5": None,
            "median": None,
            "mean": None,
            "std": None,
            "p95": None,
            "max": None,
        }
    arr = np.asarray(values, dtype=np.float64)
    return {
        "count": int(arr.size),
        "min": round(float(np.min(arr)), 4),
        "p5": round(float(np.percentile(arr, 5)), 4),
        "median": round(float(np.median(arr)), 4),
        "mean": round(float(np.mean(arr)), 4),
        "std": round(float(np.std(arr)), 4),
        "p95": round(float(np.percentile(arr, 95)), 4),
        "max": round(float(np.max(arr)), 4),
    }


def compute_score_distributions(records: Sequence[EvalRecord]) -> list[dict[str, Any]]:
    """Menghitung statistik distribusi skor per kategori utama dan per test_label."""
    groups: list[tuple[str, list[EvalRecord]]] = [
        ("ALL_GENUINE", [r for r in records if r.category == "genuine"]),
        ("ALL_IMPOSTOR", [r for r in records if r.category == "impostor"]),
        ("ALL_SPOOF", [r for r in records if r.category == "spoof"]),
    ]

    distinct_labels = sorted({r.test_label for r in records if r.test_label})
    for lbl in distinct_labels:
        groups.append((f"label:{lbl}", [r for r in records if r.test_label == lbl]))

    rows: list[dict[str, Any]] = []
    for name, subset in groups:
        if not subset:
            continue
        cos_stats = _vector_stats([r.cosine_similarity for r in subset if r.cosine_similarity is not None])
        fas_stats = _vector_stats([r.fas_score for r in subset if r.fas_score is not None])
        det_vals = [r.det_score for r in subset if r.det_score is not None]
        rows.append(
            {
                "group": name,
                "total_samples": len(subset),
                "cosine_count": cos_stats["count"],
                "cosine_min": cos_stats["min"],
                "cosine_p5": cos_stats["p5"],
                "cosine_median": cos_stats["median"],
                "cosine_mean": cos_stats["mean"],
                "cosine_std": cos_stats["std"],
                "cosine_max": cos_stats["max"],
                "fas_count": fas_stats["count"],
                "fas_min": fas_stats["min"],
                "fas_median": fas_stats["median"],
                "fas_mean": fas_stats["mean"],
                "fas_std": fas_stats["std"],
                "fas_max": fas_stats["max"],
                "det_mean": round(float(np.mean(det_vals)), 4) if det_vals else None,
            }
        )
    return rows


def compute_far_frr_curve(
    records: Sequence[EvalRecord],
    thresholds: Sequence[float] | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Menghitung kurva FAR/FRR dan estimasi EER pada sampel bona fide ber-skor cosine."""
    if thresholds is None:
        thresholds = [round(0.10 + 0.01 * i, 2) for i in range(81)]

    gen_scores = np.asarray(
        [r.cosine_similarity for r in records if r.category == "genuine" and r.cosine_similarity is not None],
        dtype=np.float64,
    )
    imp_scores = np.asarray(
        [r.cosine_similarity for r in records if r.category == "impostor" and r.cosine_similarity is not None],
        dtype=np.float64,
    )

    curve: list[dict[str, Any]] = []
    if gen_scores.size == 0 or imp_scores.size == 0:
        return curve, {
            "n_genuine": int(gen_scores.size),
            "n_impostor": int(imp_scores.size),
            "eer": None,
            "eer_pct": None,
            "eer_threshold": None,
            "zero_far_min_threshold": None,
        }

    for t in thresholds:
        far = float(np.mean(imp_scores >= t))
        frr = float(np.mean(gen_scores < t))
        curve.append(
            {
                "threshold": round(float(t), 4),
                "FAR": round(far, 6),
                "FRR": round(frr, 6),
                "FAR_pct": round(far * 100.0, 4),
                "FRR_pct": round(frr * 100.0, 4),
                "abs_diff": round(abs(far - frr), 6),
                "total_error_rate": round((far + frr) / 2.0, 6),
            }
        )

    # Interpolasi linier titik potong FAR == FRR bila terjadi pergantian tanda (FAR - FRR)
    eer_val: float | None = None
    eer_thr: float | None = None
    for i in range(len(curve) - 1):
        d0 = curve[i]["FAR"] - curve[i]["FRR"]
        d1 = curve[i + 1]["FAR"] - curve[i + 1]["FRR"]
        if d0 == 0:
            eer_val = curve[i]["FAR"]
            eer_thr = curve[i]["threshold"]
            break
        if (d0 > 0 and d1 < 0) or (d0 < 0 and d1 > 0):
            alpha = abs(d0) / (abs(d0) + abs(d1))
            t0, t1 = curve[i]["threshold"], curve[i + 1]["threshold"]
            eer_thr = t0 + alpha * (t1 - t0)
            eer_val = curve[i]["FAR"] + alpha * (curve[i + 1]["FAR"] - curve[i]["FAR"])
            break

    if eer_val is None:
        best = min(curve, key=lambda r: r["abs_diff"])
        eer_thr = best["threshold"]
        eer_val = (best["FAR"] + best["FRR"]) / 2.0

    zero_far_candidates = [r["threshold"] for r in curve if r["FAR"] == 0.0]
    zero_far_min = min(zero_far_candidates) if zero_far_candidates else None

    summary = {
        "n_genuine": int(gen_scores.size),
        "n_impostor": int(imp_scores.size),
        "eer": round(float(eer_val), 6),
        "eer_pct": round(float(eer_val) * 100.0, 4),
        "eer_threshold": round(float(eer_thr), 4),
        "zero_far_min_threshold": zero_far_min,
        "max_impostor_score": round(float(np.max(imp_scores)), 4),
        "min_genuine_score": round(float(np.min(gen_scores)), 4),
    }
    return curve, summary


def compute_fas_metrics(
    records: Sequence[EvalRecord],
    threshold_fas: float = 0.50,
    thresholds: Sequence[float] | None = None,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Menghitung APCER, BPCER, dan ACER (ISO/IEC 30107-3) untuk Passive MiniFASNet & Hybrid."""
    if thresholds is None:
        thresholds = [round(0.10 + 0.01 * i, 2) for i in range(81)]

    bf_fas = np.asarray(
        [r.fas_score for r in records if r.is_bona_fide and r.fas_score is not None],
        dtype=np.float64,
    )
    spoof_records_with_fas = [r for r in records if r.category == "spoof" and r.fas_score is not None]
    pai_types = sorted({r.test_label for r in spoof_records_with_fas})
    pai_arrays = {
        pai: np.asarray([r.fas_score for r in spoof_records_with_fas if r.test_label == pai], dtype=np.float64)
        for pai in pai_types
    }
    all_spoof_fas = np.asarray([r.fas_score for r in spoof_records_with_fas], dtype=np.float64)

    curve: list[dict[str, Any]] = []
    if bf_fas.size > 0 and all_spoof_fas.size > 0:
        for t in thresholds:
            bpcer = float(np.mean(bf_fas < t))
            apcer_per_pai = {
                pai: float(np.mean(arr >= t)) for pai, arr in pai_arrays.items() if arr.size > 0
            }
            apcer_worst = max(apcer_per_pai.values()) if apcer_per_pai else float(np.mean(all_spoof_fas >= t))
            apcer_pooled = float(np.mean(all_spoof_fas >= t))
            acer = (apcer_worst + bpcer) / 2.0
            row: dict[str, Any] = {
                "threshold_fas": round(float(t), 4),
                "APCER_iso_max": round(apcer_worst, 6),
                "APCER_pooled": round(apcer_pooled, 6),
                "BPCER": round(bpcer, 6),
                "ACER": round(acer, 6),
                "APCER_pct": round(apcer_worst * 100.0, 4),
                "BPCER_pct": round(bpcer * 100.0, 4),
                "ACER_pct": round(acer * 100.0, 4),
            }
            for pai, val in apcer_per_pai.items():
                row[f"APCER_{pai}"] = round(val, 6)
            curve.append(row)

    # Evaluasi pada threshold_fas aktif
    passive_at_op: dict[str, Any] = {
        "n_bona_fide_fas": int(bf_fas.size),
        "n_spoof_fas": int(all_spoof_fas.size),
        "threshold_fas": threshold_fas,
        "apcer_iso_pct": None,
        "apcer_pooled_pct": None,
        "bpcer_pct": None,
        "acer_pct": None,
        "per_pai_apcer_pct": {},
        "recommended_threshold_fas": None,
    }
    if bf_fas.size > 0 and all_spoof_fas.size > 0:
        bpcer_op = float(np.mean(bf_fas < threshold_fas))
        per_pai_op = {
            pai: round(float(np.mean(arr >= threshold_fas)) * 100.0, 4)
            for pai, arr in pai_arrays.items()
            if arr.size > 0
        }
        apcer_iso_op = max(per_pai_op.values()) / 100.0 if per_pai_op else float(np.mean(all_spoof_fas >= threshold_fas))
        apcer_pool_op = float(np.mean(all_spoof_fas >= threshold_fas))
        acer_op = (apcer_iso_op + bpcer_op) / 2.0
        best_fas = min(curve, key=lambda r: (r["ACER"], r["APCER_iso_max"]))
        passive_at_op.update(
            {
                "apcer_iso_pct": round(apcer_iso_op * 100.0, 4),
                "apcer_pooled_pct": round(apcer_pool_op * 100.0, 4),
                "bpcer_pct": round(bpcer_op * 100.0, 4),
                "acer_pct": round(acer_op * 100.0, 4),
                "per_pai_apcer_pct": per_pai_op,
                "recommended_threshold_fas": best_fas["threshold_fas"],
            }
        )

    # Evaluasi Hybrid Liveness (Active ML Kit + Passive MiniFASNet): hanya sampel yang mengaktifkan Active Liveness
    hybrid_bf = [
        r for r in records if r.is_bona_fide and (r.active_liveness_passed or r.reason_code == "LIVENESS_FAILED")
    ]
    hybrid_spoof = [
        r for r in records if r.category == "spoof" and (r.active_liveness_passed or r.reason_code == "LIVENESS_FAILED")
    ]
    hybrid_summary: dict[str, Any] = {
        "n_bona_fide_hybrid": len(hybrid_bf),
        "n_spoof_hybrid": len(hybrid_spoof),
        "hybrid_apcer_pooled_pct": None,
        "hybrid_bpcer_pct": None,
        "hybrid_acer_pct": None,
    }
    if hybrid_bf and hybrid_spoof:
        bf_rejected = sum(
            1
            for r in hybrid_bf
            if r.reason_code in ("LIVENESS_FAILED", "SPOOF_DETECTED")
            or (r.fas_score is not None and r.fas_score < threshold_fas)
        )
        spoof_accepted_live = sum(
            1
            for r in hybrid_spoof
            if r.reason_code not in ("LIVENESS_FAILED", "SPOOF_DETECTED")
            and (r.fas_score is None or r.fas_score >= threshold_fas)
        )
        h_bpcer = bf_rejected / len(hybrid_bf)
        h_apcer = spoof_accepted_live / len(hybrid_spoof)
        hybrid_summary.update(
            {
                "hybrid_apcer_pooled_pct": round(h_apcer * 100.0, 4),
                "hybrid_bpcer_pct": round(h_bpcer * 100.0, 4),
                "hybrid_acer_pct": round(((h_apcer + h_bpcer) / 2.0) * 100.0, 4),
            }
        )

    return curve, {"passive": passive_at_op, "hybrid": hybrid_summary}


def compute_confusion_matrices(
    records: Sequence[EvalRecord],
    threshold_accept: float = 0.50,
    threshold_soft_reject: float = 0.30,
    threshold_fas: float = 0.50,
) -> dict[str, Any]:
    """Menghitung confusion matrix verifikasi (genuine vs impostor) dan anti-spoofing (live vs spoof)."""
    gen = [r for r in records if r.category == "genuine" and r.cosine_similarity is not None]
    imp = [r for r in records if r.category == "impostor" and r.cosine_similarity is not None]

    tp_ver = sum(1 for r in gen if (r.cosine_similarity or 0.0) >= threshold_accept)
    fn_ver = len(gen) - tp_ver
    fp_ver = sum(1 for r in imp if (r.cosine_similarity or 0.0) >= threshold_accept)
    tn_ver = len(imp) - fp_ver

    gen_zones = {
        "ACCEPT": tp_ver,
        "SOFT_REJECT": sum(
            1
            for r in gen
            if threshold_soft_reject <= (r.cosine_similarity or 0.0) < threshold_accept
        ),
        "REJECT": sum(1 for r in gen if (r.cosine_similarity or 0.0) < threshold_soft_reject),
    }
    imp_zones = {
        "ACCEPT": fp_ver,
        "SOFT_REJECT": sum(
            1
            for r in imp
            if threshold_soft_reject <= (r.cosine_similarity or 0.0) < threshold_accept
        ),
        "REJECT": sum(1 for r in imp if (r.cosine_similarity or 0.0) < threshold_soft_reject),
    }

    bf = [r for r in records if r.is_bona_fide and r.fas_score is not None]
    sp = [r for r in records if r.category == "spoof" and r.fas_score is not None]
    # Positif = Spoof Attack (deteksi serangan), Negatif = Bona Fide (Live)
    tp_fas = sum(1 for r in sp if (r.fas_score or 0.0) < threshold_fas)
    fn_fas = len(sp) - tp_fas  # Spoof lolos sebagai live
    fp_fas = sum(1 for r in bf if (r.fas_score or 0.0) < threshold_fas)  # Live tertolak sebagai spoof
    tn_fas = len(bf) - fp_fas  # Live lolos sebagai live

    return {
        "verification_binary": {
            "TP_genuine_accepted": tp_ver,
            "FN_genuine_rejected": fn_ver,
            "FP_impostor_accepted": fp_ver,
            "TN_impostor_rejected": tn_ver,
        },
        "verification_zones": {
            "genuine": gen_zones,
            "impostor": imp_zones,
        },
        "anti_spoofing_passive": {
            "TP_spoof_blocked": tp_fas,
            "FN_spoof_bypassed": fn_fas,
            "FP_live_blocked": fp_fas,
            "TN_live_passed": tn_fas,
        },
    }


def compute_latency_summary(records: Sequence[EvalRecord]) -> list[dict[str, Any]]:
    """Menghitung mean, std, min, median (p50), p95, dan max latensi tiap tahap AI Service."""
    stages = [
        ("decode", [r.timing_decode_ms for r in records if r.timing_decode_ms is not None]),
        ("detect_align", [r.timing_detect_align_ms for r in records if r.timing_detect_align_ms is not None]),
        ("fas", [r.timing_fas_ms for r in records if r.timing_fas_ms is not None]),
        ("embed", [r.timing_embed_ms for r in records if r.timing_embed_ms is not None]),
        ("total", [r.timing_total_ms for r in records if r.timing_total_ms is not None]),
    ]

    rows: list[dict[str, Any]] = []
    for stage_name, vals in stages:
        st = _vector_stats([float(v) for v in vals])
        rows.append(
            {
                "stage": stage_name,
                "count": st["count"],
                "mean_ms": round(float(st["mean"]), 2) if st["mean"] is not None else None,
                "std_ms": round(float(st["std"]), 2) if st["std"] is not None else None,
                "min_ms": round(float(st["min"]), 2) if st["min"] is not None else None,
                "median_ms": round(float(st["median"]), 2) if st["median"] is not None else None,
                "p95_ms": round(float(st["p95"]), 2) if st["p95"] is not None else None,
                "max_ms": round(float(st["max"]), 2) if st["max"] is not None else None,
            }
        )
    return rows


def recommend_thresholds(
    far_frr_curve: Sequence[dict[str, Any]],
    eer_summary: dict[str, Any],
    fas_summary: dict[str, Any],
    current_accept: float = 0.50,
    current_soft_reject: float = 0.30,
    current_fas: float = 0.50,
) -> dict[str, Any]:
    """Menyusun rekomendasi kalibrasi threshold final (Task 4.4) tanpa menurunkan keamanan global (D-08)."""
    rec_accept = current_accept
    rec_soft = current_soft_reject
    rec_fas = fas_summary["passive"].get("recommended_threshold_fas") or current_fas

    max_imp = eer_summary.get("max_impostor_score")
    if max_imp is not None:
        # Soft reject minimal +0.05 di atas skor impostor tertinggi, dibatasi [0.25, 0.40]
        rec_soft = round(min(0.40, max(0.25, math.ceil((float(max_imp) + 0.05) * 20) / 20.0)), 2)

        # Cari threshold >= max(0.40, rec_soft + 0.15) dengan FAR == 0 dan FRR serendah mungkin
        safe_floor = max(0.40, round(rec_soft + 0.15, 2))
        safe_rows = [
            r for r in far_frr_curve if r["threshold"] >= safe_floor and r["FAR"] == 0.0
        ]
        if safe_rows:
            # Pilih FRR minimum, namun utamakan sekitar 0.45-0.50 bila FRR setara agar aman untuk populasi > sampel uji
            min_frr = min(r["FRR"] for r in safe_rows)
            best_candidates = [r for r in safe_rows if abs(r["FRR"] - min_frr) <= 1e-9]
            near_default = [r for r in best_candidates if r["threshold"] <= 0.50]
            rec_accept = (near_default[-1] if near_default else best_candidates[0])["threshold"]

    return {
        "recommended_threshold_accept": round(float(rec_accept), 2),
        "recommended_threshold_soft_reject": round(float(rec_soft), 2),
        "recommended_threshold_fas": round(float(rec_fas), 2),
    }


def _write_csv(path: Path, rows: Sequence[dict[str, Any]], fieldnames: Sequence[str] | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if not fieldnames:
        fieldnames = list(rows[0].keys()) if rows else []
    with path.open("w", encoding="utf-8", newline="") as f:
        if not fieldnames:
            return
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        for r in rows:
            writer.writerow(r)


def _render_dual_curve_png(
    out_path: Path,
    title: str,
    xs: Sequence[float],
    y1s: Sequence[float],
    y2s: Sequence[float],
    label1: str,
    label2: str,
    x_label: str,
    y_label: str,
    op_threshold: float | None = None,
) -> None:
    """Merender grafik kurva PNG resolusi bersih menggunakan Pillow (tanpa wajib matplotlib)."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    w, h = 900, 540
    pad_l, pad_r, pad_t, pad_b = 80, 40, 65, 75
    plot_w = w - pad_l - pad_r
    plot_h = h - pad_t - pad_b

    img = Image.new("RGB", (w, h), (255, 255, 255))
    draw = ImageDraw.Draw(img)
    font = ImageFont.load_default()

    draw.text((pad_l, 22), title, fill=(24, 24, 27), font=font)

    # Grid & axes
    for i in range(6):
        gy = pad_t + int(plot_h * i / 5)
        val_pct = 100 - i * 20
        draw.line([(pad_l, gy), (w - pad_r, gy)], fill=(228, 228, 231), width=1)
        draw.text((28, gy - 6), f"{val_pct}%", fill=(113, 113, 122), font=font)

    draw.rectangle([(pad_l, pad_t), (w - pad_r, h - pad_b)], outline=(161, 161, 170), width=1)
    draw.text((w // 2 - 40, h - 30), x_label, fill=(63, 63, 70), font=font)
    draw.text((14, 22), y_label, fill=(113, 113, 122), font=font)

    if len(xs) >= 2:
        x_min, x_max = min(xs), max(xs)
        span_x = max(1e-6, x_max - x_min)

        def to_px(xv: float, y_pct: float) -> tuple[int, int]:
            px = pad_l + int(((xv - x_min) / span_x) * plot_w)
            clamped_y = max(0.0, min(100.0, y_pct))
            py = pad_t + plot_h - int((clamped_y / 100.0) * plot_h)
            return px, py

        for k in range(5):
            xv = x_min + span_x * k / 4.0
            px, _ = to_px(xv, 0)
            draw.line([(px, h - pad_b), (px, h - pad_b + 5)], fill=(113, 113, 122), width=1)
            draw.text((px - 12, h - pad_b + 10), f"{xv:.2f}", fill=(113, 113, 122), font=font)

        if op_threshold is not None and x_min <= op_threshold <= x_max:
            op_x, _ = to_px(op_threshold, 0)
            draw.line([(op_x, pad_t), (op_x, h - pad_b)], fill=(16, 185, 129), width=2)
            draw.text((op_x + 5, pad_t + 8), f"t={op_threshold:.2f}", fill=(5, 150, 105), font=font)

        pts1 = [to_px(x, y) for x, y in zip(xs, y1s)]
        pts2 = [to_px(x, y) for x, y in zip(xs, y2s)]
        draw.line(pts1, fill=(220, 38, 38), width=3)
        draw.line(pts2, fill=(37, 99, 235), width=3)

    # Legend
    lx = w - pad_r - 220
    ly = 22
    draw.line([(lx, ly + 6), (lx + 22, ly + 6)], fill=(220, 38, 38), width=3)
    draw.text((lx + 28, ly), label1, fill=(24, 24, 27), font=font)
    draw.line([(lx + 115, ly + 6), (lx + 137, ly + 6)], fill=(37, 99, 235), width=3)
    draw.text((lx + 143, ly), label2, fill=(24, 24, 27), font=font)

    img.save(out_path, format="PNG")


def _render_confusion_png(out_path: Path, cm: dict[str, Any]) -> None:
    """Merender gambar PNG ringkasan confusion matrix verifikasi & anti-spoofing."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.new("RGB", (880, 360), (255, 255, 255))
    draw = ImageDraw.Draw(img)
    font = ImageFont.load_default()

    ver = cm["verification_binary"]
    fas = cm["anti_spoofing_passive"]

    panels = [
        (
            40,
            "Confusion Matrix Verifikasi Wajah",
            ("Genuine", "Impostor"),
            ("Pred Accept", "Pred Reject"),
            (
                (f"TP = {ver['TP_genuine_accepted']}", (220, 252, 231)),
                (f"FN = {ver['FN_genuine_rejected']}", (254, 226, 226)),
                (f"FP = {ver['FP_impostor_accepted']}", (254, 226, 226)),
                (f"TN = {ver['TN_impostor_rejected']}", (220, 252, 231)),
            ),
        ),
        (
            460,
            "Confusion Matrix Anti-Spoofing (FAS)",
            ("Spoof Attack", "Bona Fide"),
            ("Blocked (Spoof)", "Passed (Live)"),
            (
                (f"TP = {fas['TP_spoof_blocked']}", (220, 252, 231)),
                (f"FN = {fas['FN_spoof_bypassed']}", (254, 226, 226)),
                (f"FP = {fas['FP_live_blocked']}", (254, 226, 226)),
                (f"TN = {fas['TN_live_passed']}", (220, 252, 231)),
            ),
        ),
    ]

    for ox, title, row_labels, col_labels, cells in panels:
        draw.text((ox, 25), title, fill=(24, 24, 27), font=font)
        draw.text((ox + 120, 65), col_labels[0], fill=(82, 82, 91), font=font)
        draw.text((ox + 260, 65), col_labels[1], fill=(82, 82, 91), font=font)
        draw.text((ox, 130), row_labels[0], fill=(82, 82, 91), font=font)
        draw.text((ox, 230), row_labels[1], fill=(82, 82, 91), font=font)

        coords = [
            (ox + 105, 90, cells[0]),
            (ox + 245, 90, cells[1]),
            (ox + 105, 190, cells[2]),
            (ox + 245, 190, cells[3]),
        ]
        for cx, cy, (txt, bg) in coords:
            draw.rectangle([(cx, cy), (cx + 130, cy + 90)], fill=bg, outline=(161, 161, 170), width=1)
            draw.text((cx + 32, cy + 38), txt, fill=(24, 24, 27), font=font)

    img.save(out_path, format="PNG")


def analyze_csv(
    input_csv: Path,
    output_dir: Path,
    threshold_accept: float = 0.50,
    threshold_soft_reject: float = 0.30,
    threshold_fas: float = 0.50,
) -> dict[str, Any]:
    """Menjalankan seluruh pipeline analisis Bab 4 dan menulis berkas CSV, PNG, serta Markdown."""
    records = load_records(input_csv)
    output_dir.mkdir(parents=True, exist_ok=True)

    distributions = compute_score_distributions(records)
    far_frr_curve, eer_summary = compute_far_frr_curve(records)
    fas_curve, fas_summary = compute_fas_metrics(records, threshold_fas=threshold_fas)
    cm = compute_confusion_matrices(
        records,
        threshold_accept=threshold_accept,
        threshold_soft_reject=threshold_soft_reject,
        threshold_fas=threshold_fas,
    )
    latencies = compute_latency_summary(records)
    recommendations = recommend_thresholds(
        far_frr_curve=far_frr_curve,
        eer_summary=eer_summary,
        fas_summary=fas_summary,
        current_accept=threshold_accept,
        current_soft_reject=threshold_soft_reject,
        current_fas=threshold_fas,
    )

    _write_csv(
        output_dir / "score_distribution.csv",
        distributions,
        fieldnames=[
            "group",
            "total_samples",
            "cosine_count",
            "cosine_min",
            "cosine_p5",
            "cosine_median",
            "cosine_mean",
            "cosine_std",
            "cosine_max",
            "fas_count",
            "fas_min",
            "fas_median",
            "fas_mean",
            "fas_std",
            "fas_max",
            "det_mean",
        ],
    )
    if far_frr_curve:
        _write_csv(output_dir / "far_frr_curve.csv", far_frr_curve)
        _render_dual_curve_png(
            out_path=output_dir / "far_frr_curve.png",
            title="Kurva FAR vs FRR Verifikasi Wajah (ArcFace buffalo_l 512-D)",
            xs=[r["threshold"] for r in far_frr_curve],
            y1s=[r["FAR_pct"] for r in far_frr_curve],
            y2s=[r["FRR_pct"] for r in far_frr_curve],
            label1="FAR (%)",
            label2="FRR (%)",
            x_label="Threshold Cosine Similarity",
            y_label="Error (%)",
            op_threshold=threshold_accept,
        )

    if fas_curve:
        _write_csv(output_dir / "fas_curve.csv", fas_curve)
        _render_dual_curve_png(
            out_path=output_dir / "fas_curve.png",
            title="Kurva APCER vs BPCER Anti-Spoofing (MiniFASNet ONNX)",
            xs=[r["threshold_fas"] for r in fas_curve],
            y1s=[r["APCER_pct"] for r in fas_curve],
            y2s=[r["BPCER_pct"] for r in fas_curve],
            label1="APCER (%)",
            label2="BPCER (%)",
            x_label="Threshold FAS Score",
            y_label="Error (%)",
            op_threshold=threshold_fas,
        )

    cm_rows = [
        {"matrix": "verification", "cell": k, "count": v}
        for k, v in cm["verification_binary"].items()
    ] + [
        {"matrix": "anti_spoofing_passive", "cell": k, "count": v}
        for k, v in cm["anti_spoofing_passive"].items()
    ]
    _write_csv(output_dir / "confusion_matrix.csv", cm_rows, fieldnames=["matrix", "cell", "count"])
    _render_confusion_png(output_dir / "confusion_matrix.png", cm)

    _write_csv(
        output_dir / "latency_summary.csv",
        latencies,
        fieldnames=["stage", "count", "mean_ms", "std_ms", "min_ms", "median_ms", "p95_ms", "max_ms"],
    )

    report_md = _build_markdown_report(
        total_records=len(records),
        threshold_accept=threshold_accept,
        threshold_soft_reject=threshold_soft_reject,
        threshold_fas=threshold_fas,
        eer_summary=eer_summary,
        fas_summary=fas_summary,
        cm=cm,
        latencies=latencies,
        recommendations=recommendations,
    )
    (output_dir / "summary_report.md").write_text(report_md, encoding="utf-8")

    return {
        "total_records": len(records),
        "eer_summary": eer_summary,
        "fas_summary": fas_summary,
        "confusion_matrices": cm,
        "latencies": latencies,
        "recommendations": recommendations,
    }


def _build_markdown_report(
    total_records: int,
    threshold_accept: float,
    threshold_soft_reject: float,
    threshold_fas: float,
    eer_summary: dict[str, Any],
    fas_summary: dict[str, Any],
    cm: dict[str, Any],
    latencies: Sequence[dict[str, Any]],
    recommendations: dict[str, Any],
) -> str:
    ver = cm["verification_binary"]
    zones_g = cm["verification_zones"]["genuine"]
    zones_i = cm["verification_zones"]["impostor"]
    pas = fas_summary["passive"]
    hyb = fas_summary["hybrid"]

    n_gen = max(1, eer_summary.get("n_genuine") or 0)
    n_imp = max(1, eer_summary.get("n_impostor") or 0)
    far_op = (ver["FP_impostor_accepted"] / n_imp * 100.0) if eer_summary.get("n_impostor") else None
    frr_op = (ver["FN_genuine_rejected"] / n_gen * 100.0) if eer_summary.get("n_genuine") else None

    lines = [
        "# Ringkasan Hasil Evaluasi Bab 4 Skripsi",
        "",
        f"- **Total baris log dievaluasi:** `{total_records}`",
        f"- **Policy dievaluasi:** `threshold_accept={threshold_accept:.2f}`, "
        f"`threshold_soft_reject={threshold_soft_reject:.2f}`, `threshold_fas={threshold_fas:.2f}`",
        "",
        "## 1. Evaluasi Pengenalan Wajah (ArcFace `buffalo_l` 512-D)",
        f"- **Sampel Genuine / Impostor:** `{eer_summary.get('n_genuine', 0)}` / `{eer_summary.get('n_impostor', 0)}`",
        f"- **Equal Error Rate (EER):** `{eer_summary.get('eer_pct')}%` pada threshold `{eer_summary.get('eer_threshold')}`",
        f"- **Threshold minimum `FAR = 0%`:** `{eer_summary.get('zero_far_min_threshold')}`",
        f"- **FAR / FRR pada `threshold_accept={threshold_accept:.2f}`:** "
        f"`{f'{far_op:.2f}%' if far_op is not None else '-'}` / `{f'{frr_op:.2f}%' if frr_op is not None else '-'}`",
        f"- **Distribusi Zona Genuine:** ACCEPT=`{zones_g['ACCEPT']}`, SOFT_REJECT=`{zones_g['SOFT_REJECT']}`, REJECT=`{zones_g['REJECT']}`",
        f"- **Distribusi Zona Impostor:** ACCEPT=`{zones_i['ACCEPT']}`, SOFT_REJECT=`{zones_i['SOFT_REJECT']}`, REJECT=`{zones_i['REJECT']}`",
        "",
        "## 2. Evaluasi Anti-Spoofing (ISO/IEC 30107-3)",
        "### A. Passive Anti-Spoofing (MiniFASNet ONNX)",
        f"- **Sampel Bona Fide / Spoof:** `{pas['n_bona_fide_fas']}` / `{pas['n_spoof_fas']}`",
        f"- **APCER (ISO worst-case PAI):** `{pas['apcer_iso_pct']}%` (pooled: `{pas['apcer_pooled_pct']}%`)",
        f"- **BPCER:** `{pas['bpcer_pct']}%`",
        f"- **ACER:** `{pas['acer_pct']}%`",
        "",
        "### B. End-to-End Hybrid Liveness (Active ML Kit + Passive MiniFASNet)",
        f"- **Sampel Bona Fide / Spoof Hybrid:** `{hyb['n_bona_fide_hybrid']}` / `{hyb['n_spoof_hybrid']}`",
        f"- **Hybrid APCER / BPCER / ACER:** `{hyb['hybrid_apcer_pooled_pct']}%` / `{hyb['hybrid_bpcer_pct']}%` / `{hyb['hybrid_acer_pct']}%`",
        "",
        "## 3. Statistik Latensi Pipeline AI Service (ms)",
        "| Tahap | N | Mean | Std | Min | Median | P95 | Max |",
        "| :--- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |",
    ]
    for row in latencies:
        lines.append(
            f"| `{row['stage']}` | {row['count']} | {row['mean_ms'] or '-'} | {row['std_ms'] or '-'} | "
            f"{row['min_ms'] or '-'} | {row['median_ms'] or '-'} | {row['p95_ms'] or '-'} | {row['max_ms'] or '-'} |"
        )

    lines.extend(
        [
            "",
            "## 4. Rekomendasi Kalibrasi Threshold Final (Task 4.4)",
            f"- `threshold_accept`: **`{recommendations['recommended_threshold_accept']:.2f}`**",
            f"- `threshold_soft_reject`: **`{recommendations['recommended_threshold_soft_reject']:.2f}`**",
            f"- `threshold_fas`: **`{recommendations['recommended_threshold_fas']:.2f}`**",
            "",
        ]
    )
    return "\n".join(lines)


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Olah CSV ekspor evaluasi Bab 4 (FAR/FRR/EER, APCER/BPCER/ACER, confusion matrix, latensi)."
    )
    parser.add_argument("--input", required=True, type=Path, help="Path file CSV ekspor dari Web Admin.")
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("evaluation/output"),
        help="Folder keluaran hasil analisis (default: evaluation/output).",
    )
    parser.add_argument("--threshold-accept", type=float, default=0.50)
    parser.add_argument("--threshold-soft-reject", type=float, default=0.30)
    parser.add_argument("--threshold-fas", type=float, default=0.50)

    args = parser.parse_args(argv)
    result = analyze_csv(
        input_csv=args.input,
        output_dir=args.output_dir,
        threshold_accept=args.threshold_accept,
        threshold_soft_reject=args.threshold_soft_reject,
        threshold_fas=args.threshold_fas,
    )
    print(
        f"[OK] Evaluasi selesai ({result['total_records']} sampel). "
        f"EER={result['eer_summary'].get('eer_pct')}% @ t={result['eer_summary'].get('eer_threshold')}. "
        f"Output: {args.output_dir.resolve()}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
