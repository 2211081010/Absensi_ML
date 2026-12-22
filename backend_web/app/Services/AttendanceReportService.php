<?php

namespace App\Services;

use App\Enums\AttendanceType;
use App\Enums\VerificationDecision;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\Holiday;
use App\Models\User;
use Carbon\CarbonImmutable;
use Carbon\CarbonPeriod;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Cache;

class AttendanceReportService
{
    public const SOFT_REJECT_BADGE_CACHE_KEY = 'admin:soft_reject_pending_count';

    public function __construct(
        private readonly AttendancePolicy $policy,
    ) {}

    public static function cachedPendingSoftRejectCount(): int
    {
        return (int) Cache::remember(self::SOFT_REJECT_BADGE_CACHE_KEY, 15, static function (): int {
            return AttendanceEvent::query()
                ->where('decision', VerificationDecision::SOFT_REJECT->value)
                ->count();
        });
    }

    public static function forgetPendingSoftRejectCount(): void
    {
        Cache::forget(self::SOFT_REJECT_BADGE_CACHE_KEY);
    }

    /**
     * Menghasilkan rekap harian karyawan (present, incomplete, absent, holiday, off_day)
     * untuk rentang tanggal inklusif.
     *
     * @return array{
     *   rows: Collection<int, array<string, mixed>>,
     *   summary: array{present: int, incomplete: int, absent: int, holiday: int, off_day: int, total: int}
     * }
     */
    public function buildDailyReport(
        CarbonImmutable $from,
        CarbonImmutable $to,
        string $search = '',
        string $statusFilter = '',
    ): array {
        $setting = AttendanceSetting::current();

        $employees = User::query()
            ->whereHas('roles', fn ($q) => $q->where('name', 'employee'))
            ->when($search !== '', function ($query) use ($search): void {
                $term = '%'.mb_strtolower(trim($search)).'%';
                $query->where(function ($sub) use ($term): void {
                    $sub->whereRaw('LOWER(name) LIKE ?', [$term])
                        ->orWhereRaw('LOWER(email) LIKE ?', [$term])
                        ->orWhereRaw("LOWER(COALESCE(employee_number, '')) LIKE ?", [$term]);
                });
            })
            ->orderBy('name')
            ->get();

        $summary = [
            'present' => 0,
            'incomplete' => 0,
            'absent' => 0,
            'holiday' => 0,
            'off_day' => 0,
            'total' => 0,
        ];

        if ($employees->isEmpty() || $from->greaterThan($to)) {
            return [
                'rows' => collect(),
                'summary' => $summary,
            ];
        }

        $acceptedDecisions = [
            VerificationDecision::ACCEPT->value,
            VerificationDecision::OVERRIDE_APPROVED->value,
        ];

        $eventsByUserDateType = AttendanceEvent::query()
            ->whereIn('user_id', $employees->pluck('id'))
            ->whereDate('date', '>=', $from->toDateString())
            ->whereDate('date', '<=', $to->toDateString())
            ->whereIn('decision', $acceptedDecisions)
            ->get()
            ->keyBy(fn (AttendanceEvent $e) => "{$e->user_id}|{$e->date->toDateString()}|{$e->type->value}");

        $holidaysByDate = Holiday::query()
            ->where('is_active', true)
            ->whereDate('date', '>=', $from->toDateString())
            ->whereDate('date', '<=', $to->toDateString())
            ->get()
            ->keyBy(fn (Holiday $h) => $h->date->toDateString());

        $workDays = array_map('intval', $setting->work_days ?? [1, 2, 3, 4, 5]);
        $rows = collect();

        $period = CarbonPeriod::create($from->toDateString(), $to->toDateString());
        $dates = collect($period)->reverse()->values();

        foreach ($dates as $carbonDate) {
            $date = CarbonImmutable::instance($carbonDate);
            $dateStr = $date->toDateString();
            $isWorkingDay = in_array($date->dayOfWeekIso, $workDays, true);
            $holiday = $holidaysByDate->get($dateStr);

            foreach ($employees as $employee) {
                /** @var AttendanceEvent|null $checkIn */
                $checkIn = $eventsByUserDateType->get("{$employee->id}|{$dateStr}|".AttendanceType::CHECK_IN->value);
                /** @var AttendanceEvent|null $checkOut */
                $checkOut = $eventsByUserDateType->get("{$employee->id}|{$dateStr}|".AttendanceType::CHECK_OUT->value);

                $status = $this->policy->resolveDailySummaryStatusFromDay(
                    hasCheckIn: $checkIn !== null,
                    hasCheckOut: $checkOut !== null,
                    isWorkingDay: $isWorkingDay,
                    isHoliday: $holiday !== null,
                );

                $summary[$status]++;
                $summary['total']++;

                if ($statusFilter !== '' && $status !== $statusFilter) {
                    continue;
                }

                $rows->push([
                    'date' => $dateStr,
                    'date_formatted' => $date->locale('id')->translatedFormat('d M Y'),
                    'day_name' => $date->locale('id')->translatedFormat('l'),
                    'user' => $employee,
                    'status' => $status,
                    'holiday_name' => $holiday?->name,
                    'check_in' => $checkIn,
                    'check_out' => $checkOut,
                ]);
            }
        }

        return [
            'rows' => $rows,
            'summary' => $summary,
        ];
    }

    /**
     * Statistik keputusan verifikasi biometrik untuk pemantauan rasio di Dashboard.
     *
     * @return array{
     *   total: int,
     *   accept: int,
     *   override_approved: int,
     *   soft_reject: int,
     *   reject: int,
     *   soft_reject_ratio: float
     * }
     */
    public function getVerificationStats(int $days = 7): array
    {
        $from = CarbonImmutable::now()->subDays(max(0, $days - 1))->toDateString();

        $counts = AttendanceEvent::query()
            ->toBase()
            ->whereDate('date', '>=', $from)
            ->selectRaw('decision, COUNT(*) as aggregate')
            ->groupBy('decision')
            ->pluck('aggregate', 'decision');

        $total = (int) $counts->sum();
        $softReject = (int) ($counts[VerificationDecision::SOFT_REJECT->value] ?? 0);

        return [
            'total' => $total,
            'accept' => (int) ($counts[VerificationDecision::ACCEPT->value] ?? 0),
            'override_approved' => (int) ($counts[VerificationDecision::OVERRIDE_APPROVED->value] ?? 0),
            'soft_reject' => $softReject,
            'reject' => (int) ($counts[VerificationDecision::REJECT->value] ?? 0),
            'soft_reject_ratio' => $total > 0 ? round(($softReject / $total) * 100, 1) : 0.0,
        ];
    }

    /**
     * Menulis laporan kehadiran harian ke stream CSV.
     *
     * @param  resource  $stream
     * @param  Collection<int, array<string, mixed>>  $rows
     */
    public function writeDailyCsvToStream($stream, Collection $rows): void
    {
        fputcsv($stream, [
            'date',
            'employee_number',
            'name',
            'email',
            'daily_status',
            'check_in_time',
            'check_in_status',
            'check_out_time',
            'check_out_status',
            'holiday_name',
        ]);

        foreach ($rows as $row) {
            /** @var User $user */
            $user = $row['user'];
            /** @var AttendanceEvent|null $checkIn */
            $checkIn = $row['check_in'];
            /** @var AttendanceEvent|null $checkOut */
            $checkOut = $row['check_out'];

            fputcsv($stream, [
                $row['date'],
                EvaluationCsvExporter::sanitizeCell($user->employee_number ?? ''),
                EvaluationCsvExporter::sanitizeCell($user->name),
                EvaluationCsvExporter::sanitizeCell($user->email),
                $row['status'],
                $checkIn?->captured_at?->format('H:i:s') ?? '',
                $checkIn?->attendance_status?->value ?? '',
                $checkOut?->captured_at?->format('H:i:s') ?? '',
                $checkOut?->attendance_status?->value ?? '',
                EvaluationCsvExporter::sanitizeCell($row['holiday_name'] ?? ''),
            ]);
        }
    }
}
