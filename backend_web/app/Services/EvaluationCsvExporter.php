<?php

namespace App\Services;

use App\Models\EvaluationLog;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;

class EvaluationCsvExporter
{
    /**
     * Kolom resmi CSV evaluasi Bab 4 skripsi (18 kolom PRD 2 + 4 kolom metadata percobaan di akhir).
     *
     * @var list<string>
     */
    public const HEADERS = [
        'event_id',
        'user_id',
        'type',
        'date',
        'cosine_similarity',
        'fas_score',
        'det_score',
        'decision',
        'reason_code',
        'is_outlier_suspect',
        'test_label',
        'timing_decode_ms',
        'timing_fas_ms',
        'timing_detect_align_ms',
        'timing_embed_ms',
        'timing_total_ms',
        'model_version',
        'fas_model_version',
        'http_status',
        'active_liveness_passed',
        'is_evaluation_probe',
        'attendance_event_id',
    ];

    /**
     * Membangun query dasar log evaluasi append-only untuk pratinjau maupun ekspor CSV.
     *
     * @return Builder<EvaluationLog>
     */
    public function filteredQuery(
        ?string $from = null,
        ?string $to = null,
        ?int $userId = null,
        ?string $decision = null,
        ?string $testLabel = null,
        ?string $mode = null,
    ): Builder {
        return EvaluationLog::query()
            ->with('user')
            ->when($from !== null && $from !== '', fn (Builder $q) => $q->whereDate('date', '>=', $from))
            ->when($to !== null && $to !== '', fn (Builder $q) => $q->whereDate('date', '<=', $to))
            ->when($userId !== null, fn (Builder $q) => $q->where('user_id', $userId))
            ->when($decision !== null && $decision !== '', fn (Builder $q) => $q->where('decision', $decision))
            ->when($testLabel !== null && $testLabel !== '', function (Builder $q) use ($testLabel): void {
                if ($testLabel === '__unlabeled__') {
                    $q->where(function (Builder $inner): void {
                        $inner->whereNull('test_label')->orWhere('test_label', '');
                    });
                } else {
                    $q->where('test_label', $testLabel);
                }
            })
            ->when($mode !== null && $mode !== '', function (Builder $q) use ($mode): void {
                if ($mode === 'probe') {
                    $q->where('is_evaluation_probe', true);
                } elseif ($mode === 'official') {
                    $q->where('is_evaluation_probe', false);
                }
            })
            ->orderBy('id');
    }

    /**
     * Menghitung ringkasan metrik evaluasi Bab 4 dari dataset terfilter.
     *
     * @return array{
     *   total: int,
     *   accept: int,
     *   soft_reject: int,
     *   reject: int,
     *   hard_reject: int,
     *   spoof_detected: int,
     *   override_approved: int,
     *   outlier_suspect: int,
     *   avg_cosine: float|null,
     *   avg_fas: float|null,
     *   avg_det: float|null,
     *   avg_total_ms: float|null
     * }
     */
    public function summarize(
        ?string $from = null,
        ?string $to = null,
        ?int $userId = null,
        ?string $decision = null,
        ?string $testLabel = null,
        ?string $mode = null,
    ): array {
        /** @var Collection<int, EvaluationLog> $logs */
        $logs = $this->filteredQuery($from, $to, $userId, $decision, $testLabel, $mode)->get();

        $totalMsValues = $logs
            ->map(fn (EvaluationLog $e) => $e->timing_ms_json['total'] ?? null)
            ->filter(fn ($v) => is_numeric($v))
            ->map(fn ($v) => (float) $v);

        $cosines = $logs->pluck('cosine_similarity')->filter(fn ($v) => $v !== null);
        $fasScores = $logs->pluck('fas_score')->filter(fn ($v) => $v !== null);
        $detScores = $logs->pluck('det_score')->filter(fn ($v) => $v !== null);

        return [
            'total' => $logs->count(),
            'accept' => $logs->where('decision', 'ACCEPT')->count(),
            'soft_reject' => $logs->where('decision', 'SOFT_REJECT')->count(),
            'reject' => $logs->where('decision', 'REJECT')->count(),
            'hard_reject' => $logs->where('decision', 'HARD_REJECT')->count(),
            'spoof_detected' => $logs->where('reason_code', 'SPOOF_DETECTED')->count(),
            'override_approved' => $logs->where('decision', 'OVERRIDE_APPROVED')->count(),
            'outlier_suspect' => $logs->where('is_outlier_suspect', true)->count(),
            'avg_cosine' => $cosines->isNotEmpty() ? round((float) $cosines->avg(), 4) : null,
            'avg_fas' => $fasScores->isNotEmpty() ? round((float) $fasScores->avg(), 4) : null,
            'avg_det' => $detScores->isNotEmpty() ? round((float) $detScores->avg(), 4) : null,
            'avg_total_ms' => $totalMsValues->isNotEmpty() ? round((float) $totalMsValues->avg(), 2) : null,
        ];
    }

    /**
     * Menulis baris CSV evaluasi langsung ke stream output PHP.
     *
     * @param  resource  $stream
     */
    public function writeToStream(
        $stream,
        ?string $from = null,
        ?string $to = null,
        ?int $userId = null,
        ?string $decision = null,
        ?string $testLabel = null,
        ?string $mode = null,
    ): void {
        fputcsv($stream, self::HEADERS);

        $this->filteredQuery($from, $to, $userId, $decision, $testLabel, $mode)
            ->chunkById(500, function (Collection $logs) use ($stream): void {
                foreach ($logs as $log) {
                    fputcsv($stream, $this->mapLogToRow($log));
                }
            });
    }

    /**
     * Mengonversi 1 EvaluationLog menjadi baris CSV sesuai kontrak kolom Bab 4.
     *
     * @return list<string>
     */
    public function mapLogToRow(EvaluationLog $log): array
    {
        $timing = is_array($log->timing_ms_json) ? $log->timing_ms_json : [];

        return [
            (string) $log->id,
            (string) $log->user_id,
            self::sanitizeCell($log->type?->value ?? ''),
            $log->date?->toDateString() ?? '',
            $this->formatMetric($log->cosine_similarity),
            $this->formatMetric($log->fas_score),
            $this->formatMetric($log->det_score),
            self::sanitizeCell($log->decision ?? ''),
            self::sanitizeCell($log->reason_code ?? ''),
            $log->is_outlier_suspect ? 'true' : 'false',
            self::sanitizeCell($log->test_label ?? ''),
            $this->formatTiming($timing['decode'] ?? null),
            $this->formatTiming($timing['fas'] ?? null),
            $this->formatTiming($timing['detect_align'] ?? null),
            $this->formatTiming($timing['embed'] ?? null),
            $this->formatTiming($timing['total'] ?? null),
            self::sanitizeCell($log->model_version ?? ''),
            self::sanitizeCell($log->fas_model_version ?? ''),
            (string) ($log->http_status ?? 200),
            $log->active_liveness_passed ? 'true' : 'false',
            $log->is_evaluation_probe ? 'true' : 'false',
            $log->attendance_event_id !== null ? (string) $log->attendance_event_id : '',
        ];
    }

    /**
     * Mencegah CSV formula injection pada aplikasi spreadsheet.
     */
    public static function sanitizeCell(mixed $value): string
    {
        $text = (string) ($value ?? '');
        if ($text !== '' && in_array($text[0], ['=', '+', '-', '@', "\t", "\r"], true)) {
            return "'".$text;
        }

        return $text;
    }

    private function formatMetric(?float $value): string
    {
        return $value !== null ? number_format($value, 4, '.', '') : '';
    }

    private function formatTiming(mixed $value): string
    {
        return is_numeric($value) ? number_format((float) $value, 2, '.', '') : '';
    }
}
