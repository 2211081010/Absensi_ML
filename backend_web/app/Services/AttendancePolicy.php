<?php

namespace App\Services;

use App\Enums\AttendanceStatus;
use App\Enums\AttendanceType;
use App\Enums\FaceStatus;
use App\Enums\VerificationDecision;
use App\Exceptions\ApiException;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\Holiday;
use App\Models\User;
use Carbon\CarbonImmutable;
use Carbon\CarbonInterface;

class AttendancePolicy
{
    /**
     * Mengevaluasi apakah tanggal tertentu merupakan hari kerja aktif (bukan libur/off day).
     *
     * @return array{is_working_day: bool, holiday: Holiday|null, attendance_enabled: bool, reason_code: string|null, message: string|null}
     */
    public function evaluateDay(CarbonInterface $now, ?AttendanceSetting $setting = null): array
    {
        $setting ??= AttendanceSetting::current();
        $workDays = array_map('intval', $setting->work_days ?? [1, 2, 3, 4, 5]);
        $isoDay = $now->dayOfWeekIso;

        if (! in_array($isoDay, $workDays, true)) {
            return [
                'is_working_day' => false,
                'holiday' => null,
                'attendance_enabled' => false,
                'reason_code' => 'NON_WORKING_DAY',
                'message' => 'Hari ini bukan hari kerja yang dikonfigurasi Admin.',
            ];
        }

        $holiday = Holiday::query()
            ->whereDate('date', $now->toDateString())
            ->where('is_active', true)
            ->first();

        if ($holiday !== null) {
            return [
                'is_working_day' => true,
                'holiday' => $holiday,
                'attendance_enabled' => false,
                'reason_code' => 'HOLIDAY',
                'message' => "Hari ini adalah hari libur: {$holiday->name}.",
            ];
        }

        return [
            'is_working_day' => true,
            'holiday' => null,
            'attendance_enabled' => true,
            'reason_code' => null,
            'message' => null,
        ];
    }

    /**
     * Memvalidasi apakah user diizinkan melakukan absensi check_in / check_out saat ini.
     */
    public function assertCanSubmit(
        User $user,
        AttendanceType $type,
        CarbonInterface $now,
        ?AttendanceSetting $setting = null,
    ): AttendanceSetting {
        $setting ??= AttendanceSetting::current();

        if ($user->face_status !== FaceStatus::APPROVED) {
            throw new ApiException(
                errorCode: 'FACE_NOT_APPROVED',
                statusCode: 403,
                message: 'Status wajah belum aktif untuk melakukan absensi.',
                details: ['face_status' => $user->face_status?->value],
            );
        }

        $day = $this->evaluateDay($now, $setting);
        if (! $day['attendance_enabled']) {
            throw new ApiException(
                errorCode: (string) $day['reason_code'],
                statusCode: 403,
                message: (string) $day['message'],
            );
        }

        $this->assertWithinWorkHours($type, $now, $setting);

        $dateStr = $now->toDateString();
        $accepted = [VerificationDecision::ACCEPT->value, VerificationDecision::OVERRIDE_APPROVED->value];

        $hasCheckIn = AttendanceEvent::query()
            ->where('user_id', $user->id)
            ->whereDate('date', $dateStr)
            ->where('type', AttendanceType::CHECK_IN->value)
            ->whereIn('decision', $accepted)
            ->exists();

        if ($type === AttendanceType::CHECK_IN && $hasCheckIn) {
            throw new ApiException(
                errorCode: 'ALREADY_CHECKED_IN',
                statusCode: 409,
                message: 'Anda sudah melakukan check-in hari ini.',
            );
        }

        if ($type === AttendanceType::CHECK_OUT) {
            if (! $hasCheckIn) {
                throw new ApiException(
                    errorCode: 'CHECK_IN_REQUIRED',
                    statusCode: 409,
                    message: 'Silakan lakukan check-in terlebih dahulu sebelum check-out.',
                );
            }

            $hasCheckOut = AttendanceEvent::query()
                ->where('user_id', $user->id)
                ->whereDate('date', $dateStr)
                ->where('type', AttendanceType::CHECK_OUT->value)
                ->whereIn('decision', $accepted)
                ->exists();

            if ($hasCheckOut) {
                throw new ApiException(
                    errorCode: 'ALREADY_CHECKED_OUT',
                    statusCode: 409,
                    message: 'Anda sudah melakukan check-out hari ini.',
                );
            }
        }

        return $setting;
    }

    /**
     * Menghitung status ketepatan waktu event absensi (on_time, late, early_leave).
     */
    public function resolveAttendanceStatus(
        AttendanceType $type,
        CarbonInterface $capturedAt,
        AttendanceSetting $setting,
    ): AttendanceStatus {
        $date = $capturedAt->toDateString();

        if ($type === AttendanceType::CHECK_IN) {
            $deadline = CarbonImmutable::parse("{$date} {$setting->work_start_time}", $capturedAt->getTimezone())
                ->addMinutes($setting->late_tolerance_minutes);

            return $capturedAt->greaterThan($deadline)
                ? AttendanceStatus::LATE
                : AttendanceStatus::ON_TIME;
        }

        $earliestNormalOut = CarbonImmutable::parse("{$date} {$setting->work_end_time}", $capturedAt->getTimezone())
            ->subMinutes($setting->early_leave_tolerance_minutes);

        return $capturedAt->lessThan($earliestNormalOut)
            ? AttendanceStatus::EARLY_LEAVE
            : AttendanceStatus::ON_TIME;
    }

    /**
     * Menentukan status rekap harian untuk Dashboard & Laporan Admin.
     */
    public function resolveDailySummaryStatus(
        bool $hasCheckIn,
        bool $hasCheckOut,
        CarbonInterface $date,
        ?AttendanceSetting $setting = null,
    ): string {
        $day = $this->evaluateDay($date, $setting);

        return $this->resolveDailySummaryStatusFromDay(
            hasCheckIn: $hasCheckIn,
            hasCheckOut: $hasCheckOut,
            isWorkingDay: (bool) $day['is_working_day'],
            isHoliday: $day['holiday'] !== null,
        );
    }

    /**
     * Menentukan status rekap harian dari status hari kerja dan libur yang sudah dievaluasi.
     */
    public function resolveDailySummaryStatusFromDay(
        bool $hasCheckIn,
        bool $hasCheckOut,
        bool $isWorkingDay,
        bool $isHoliday,
    ): string {
        if (! $isWorkingDay) {
            return 'off_day';
        }
        if ($isHoliday) {
            return 'holiday';
        }
        if ($hasCheckIn && $hasCheckOut) {
            return 'present';
        }
        if ($hasCheckIn) {
            return 'incomplete';
        }

        return 'absent';
    }

    private function assertWithinWorkHours(
        AttendanceType $type,
        CarbonInterface $now,
        AttendanceSetting $setting,
    ): void {
        $date = $now->toDateString();
        $tz = $now->getTimezone();

        $open = CarbonImmutable::parse("{$date} {$setting->check_in_open_time}", $tz);
        $close = CarbonImmutable::parse("{$date} {$setting->check_out_close_time}", $tz);

        if ($now->lessThan($open) || $now->greaterThan($close)) {
            throw new ApiException(
                errorCode: 'OUTSIDE_WORK_HOURS',
                statusCode: 403,
                message: 'Waktu saat ini berada di luar jendela jam absensi yang diizinkan.',
                details: [
                    'type' => $type->value,
                    'check_in_open_time' => $setting->check_in_open_time,
                    'check_out_close_time' => $setting->check_out_close_time,
                ],
            );
        }
    }
}
