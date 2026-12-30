<?php

namespace App\Livewire\Admin;

use App\Enums\AuditAction;
use App\Enums\FaceStatus;
use App\Enums\VerificationDecision;
use App\Livewire\Concerns\WithTablePagination;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\EvaluationLog;
use App\Services\AttendancePolicy;
use App\Services\AttendanceReportService;
use App\Services\AuditLogger;
use Livewire\Attributes\Layout;
use Livewire\Component;

#[Layout('layouts.app')]
class SoftRejectReviewQueue extends Component
{
    use WithTablePagination;

    public string $search = '';

    public string $requestFilter = '';

    public bool $showOverrideModal = false;

    public ?int $selectedEventId = null;

    public string $overrideReason = '';

    public function updatingSearch(): void
    {
        $this->resetPage();
    }

    public function updatingRequestFilter(): void
    {
        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $this->reset(['search', 'requestFilter']);
        $this->resetPage();
    }

    public function openOverride(int $eventId): void
    {
        $this->selectedEventId = $eventId;
        $this->overrideReason = '';
        $this->resetValidation();
        $this->showOverrideModal = true;
    }

    public function closeOverride(): void
    {
        $this->reset(['showOverrideModal', 'selectedEventId', 'overrideReason']);
        $this->resetValidation();
    }

    public function approveOverride(AttendancePolicy $policy, AuditLogger $auditLogger): void
    {
        $validated = $this->validate([
            'selectedEventId' => ['required', 'integer', 'exists:attendance_events,id'],
            'overrideReason' => ['required', 'string', 'min:5', 'max:500'],
        ]);

        $event = AttendanceEvent::query()->with('user')->findOrFail($validated['selectedEventId']);
        $setting = AttendanceSetting::current();
        $attendanceStatus = $policy->resolveAttendanceStatus(
            $event->type,
            $event->captured_at,
            $setting,
        );

        $oldDecision = $event->decision?->value;
        $event->update([
            'decision' => VerificationDecision::OVERRIDE_APPROVED,
            'attendance_status' => $attendanceStatus,
            'override_by' => auth()->id(),
            'override_reason' => $validated['overrideReason'],
            'override_at' => now(),
        ]);

        AttendanceReportService::forgetPendingSoftRejectCount();

        EvaluationLog::query()
            ->where('attendance_event_id', $event->id)
            ->update([
                'decision' => VerificationDecision::OVERRIDE_APPROVED->value,
            ]);

        $auditLogger->log(
            action: AuditAction::OVERRIDE_APPROVED,
            actor: auth()->user(),
            targetUser: $event->user,
            requestId: $event->request_id,
            deviceId: $event->device_id,
            oldValue: ['decision' => $oldDecision],
            newValue: [
                'decision' => VerificationDecision::OVERRIDE_APPROVED->value,
                'attendance_status' => $attendanceStatus->value,
            ],
            reason: $validated['overrideReason'],
        );

        $this->reset(['showOverrideModal', 'selectedEventId', 'overrideReason']);
        session()->flash('status', 'Event absensi berhasil di-override (OVERRIDE_APPROVED).');
    }

    public function suggestReEnroll(int $eventId, AuditLogger $auditLogger): void
    {
        $event = AttendanceEvent::query()->with('user')->findOrFail($eventId);
        $user = $event->user;
        $oldStatus = $user->face_status?->value;

        $user->update(['face_status' => FaceStatus::REENROLL_REQUIRED]);

        $auditLogger->log(
            action: AuditAction::FACE_DISABLED,
            actor: auth()->user(),
            targetUser: $user,
            requestId: $event->request_id,
            oldValue: ['face_status' => $oldStatus],
            newValue: ['face_status' => FaceStatus::REENROLL_REQUIRED->value],
            reason: "Disarankan RE_ENROLL setelah SOFT_REJECT pada event #{$event->id}",
        );

        session()->flash('status', "{$user->name} ditandai perlu RE_ENROLL.");
    }

    public function render()
    {
        $setting = AttendanceSetting::current();

        $events = $this->paginateQuery(
            AttendanceEvent::query()
                ->with('user')
                ->where('decision', VerificationDecision::SOFT_REJECT->value)
                ->when($this->search !== '', function ($query): void {
                    $term = '%'.mb_strtolower(trim($this->search)).'%';
                    $query->whereHas('user', function ($q) use ($term): void {
                        $q->whereRaw('LOWER(name) LIKE ?', [$term])
                            ->orWhereRaw("LOWER(COALESCE(employee_number, '')) LIKE ?", [$term]);
                    });
                })
                ->when($this->requestFilter === 'requested', function ($query): void {
                    $query->whereNotNull('review_requested_at');
                })
                ->orderByRaw('review_requested_at IS NULL ASC')
                ->orderByDesc('captured_at')
        );

        $selectedEvent = $this->selectedEventId
            ? AttendanceEvent::query()->with('user')->find($this->selectedEventId)
            : null;

        return view('livewire.admin.soft-reject-review-queue', [
            'events' => $events,
            'setting' => $setting,
            'selectedEvent' => $selectedEvent,
        ]);
    }
}
