<?php

namespace App\Services;

use App\Enums\VerificationDecision;
use App\Models\AttendanceEvent;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;

class EvaluationCsvExporter
{
    /**
     * Kolom resmi CSV evaluasi Bab 4 skripsi sesuai PRD 2.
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
    ];

    /**
     * Membangun query dasar event untuk pratinjau maupun ekspor CSV.
     *
     * @return Builder<AttendanceEvent>
     */
    public function filteredQuery(
        ?string $from = null,
        ?string $to = null,
        ?int $userId = null,
        ?string $decision = null,
        ?string $testLabel = null,
    ): Builder {
        return AttendanceEvent::query()
            ->with('user')
            ->when($from !== null && $from !== '', fn (Builder $q) => $q->whereDate('date', '>=', $from))
            ->when($to !== null && $to !== '', fn (Builder $q) => $q->whereDate('date', '<=', $to))
            ->when($userId !== null, fn (Builder $q) => $q->where('user_id', $userId))
            ->when($decision !== null && $decision !== '', fn (Builder $q) => $q->where('decision', $decision))
            ->when($testLabel !== null && $testLabel !== '', function (Builder $q) use ($testLabel): void {
                if ($testLabel === '__unlabeled__') {
                    $q->whereNull('test_label')->orWhere('test_label', '');
                } else {
                    $q->where('test_label', $testLabel);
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
    ): array {
        /** @var Collection<int, AttendanceEvent> $events */
        $events = $this->filteredQuery($from, $to, $userId, $decision, $testLabel)->get();

        $totalMsValues = $events
            ->map(fn (AttendanceEvent $e) => $e->timing_ms_json['total'] ?? null)
            ->filter(fn ($v) => is_numeric($v))
            ->map(fn ($v) => (float) $v);

        $cosines = $events->pluck('cosine_similarity')->filter(fn ($v) => $v !== null);
        $fasScores = $events->pluck('fas_score')->filter(fn ($v) => $v !== null);
        $detScores = $events->pluck('det_score')->filter(fn ($v) => $v !== null);

        return [
            'total' => $events->count(),
            'accept' => $events->where('decision', VerificationDecision::ACCEPT)->count(),
            'soft_reject' => $events->where('decision', VerificationDecision::SOFT_REJECT)->count(),
            'reject' => $events->where('decision', VerificationDecision::REJECT)->count(),
            'override_approved' => $events->where('decision', VerificationDecision::OVERRIDE_APPROVED)->count(),
            'outlier_suspect' => $events->where('is_outlier_suspect', true)->count(),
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
    ): void {
        fputcsv($stream, self::HEADERS);

        $this->filteredQuery($from, $to, $userId, $decision, $testLabel)
            ->chunkById(500, function (Collection $events) use ($stream): void {
                foreach ($events as $event) {
                    fputcsv($stream, $this->mapEventToRow($event));
                }
            });
    }

    /**
     * Mengonversi 1 AttendanceEvent menjadi baris CSV sesuai kontrak kolom Bab 4.
     *
     * @return list<string>
     */
    public function mapEventToRow(AttendanceEvent $event): array
    {
        $timing = is_array($event->timing_ms_json) ? $event->timing_ms_json : [];

        return [
            (string) $event->id,
            (string) $event->user_id,
            self::sanitizeCell($event->type?->value ?? ''),
            $event->date?->toDateString() ?? '',
            $this->formatMetric($event->cosine_similarity),
            $this->formatMetric($event->fas_score),
            $this->formatMetric($event->det_score),
            self::sanitizeCell($event->decision?->value ?? ''),
            self::sanitizeCell($event->reason_code ?? ''),
            $event->is_outlier_suspect ? 'true' : 'false',
            self::sanitizeCell($event->test_label ?? ''),
            $this->formatTiming($timing['decode'] ?? null),
            $this->formatTiming($timing['fas'] ?? null),
            $this->formatTiming($timing['detect_align'] ?? null),
            $this->formatTiming($timing['embed'] ?? null),
            $this->formatTiming($timing['total'] ?? null),
            self::sanitizeCell($event->model_version ?? ''),
            self::sanitizeCell($event->fas_model_version ?? ''),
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
