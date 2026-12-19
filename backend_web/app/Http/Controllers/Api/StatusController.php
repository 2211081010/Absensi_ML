<?php

namespace App\Http\Controllers\Api;

use App\Enums\AttendanceType;
use App\Enums\FaceStatus;
use App\Enums\VerificationDecision;
use App\Http\Controllers\Controller;
use App\Http\Resources\Api\AttendanceEventResource;
use App\Http\Resources\Api\UserStatusResource;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Services\AttendancePolicy;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class StatusController extends Controller
{
    public function __construct(
        private readonly AttendancePolicy $policy,
    ) {}

    public function meStatus(Request $request): JsonResponse
    {
        $user = $request->user();
        $now = now();
        $setting = AttendanceSetting::current();
        $day = $this->policy->evaluateDay($now, $setting);

        $todayEvents = AttendanceEvent::query()
            ->where('user_id', $user->id)
            ->whereDate('date', $now->toDateString())
            ->get()
            ->keyBy(fn (AttendanceEvent $event) => $event->type->value);

        $checkInEvent = $todayEvents->get(AttendanceType::CHECK_IN->value);
        $checkOutEvent = $todayEvents->get(AttendanceType::CHECK_OUT->value);

        $acceptedDecisions = [VerificationDecision::ACCEPT, VerificationDecision::OVERRIDE_APPROVED];
        $hasValidCheckIn = $checkInEvent !== null && in_array($checkInEvent->decision, $acceptedDecisions, true);
        $hasValidCheckOut = $checkOutEvent !== null && in_array($checkOutEvent->decision, $acceptedDecisions, true);

        $faceApproved = $user->face_status === FaceStatus::APPROVED;
        $attendanceEnabled = $faceApproved && $day['attendance_enabled'];

        return response()->json([
            'user' => new UserStatusResource($user),
            'face_status' => $user->face_status?->value,
            'work_schedule' => [
                'work_start_time' => $setting->work_start_time,
                'work_end_time' => $setting->work_end_time,
                'check_in_open_time' => $setting->check_in_open_time,
                'check_out_close_time' => $setting->check_out_close_time,
                'late_tolerance_minutes' => $setting->late_tolerance_minutes,
                'early_leave_tolerance_minutes' => $setting->early_leave_tolerance_minutes,
                'work_days' => $setting->work_days,
            ],
            'is_working_day' => $day['is_working_day'],
            'holiday' => $day['holiday'] ? [
                'date' => $day['holiday']->date->toDateString(),
                'name' => $day['holiday']->name,
                'type' => $day['holiday']->type->value,
            ] : null,
            'attendance_enabled' => $attendanceEnabled,
            'disabled_reason_code' => $attendanceEnabled ? null : ($faceApproved ? $day['reason_code'] : 'FACE_NOT_APPROVED'),
            'can_check_in' => $attendanceEnabled && ! $hasValidCheckIn,
            'can_check_out' => $attendanceEnabled && $hasValidCheckIn && ! $hasValidCheckOut,
            'today_events' => [
                'check_in' => $checkInEvent ? new AttendanceEventResource($checkInEvent) : null,
                'check_out' => $checkOutEvent ? new AttendanceEventResource($checkOutEvent) : null,
            ],
        ]);
    }
}
