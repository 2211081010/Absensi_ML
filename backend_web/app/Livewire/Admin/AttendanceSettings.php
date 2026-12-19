<?php

namespace App\Livewire\Admin;

use App\Enums\AuditAction;
use App\Models\AttendanceSetting;
use App\Services\AuditLogger;
use Livewire\Attributes\Layout;
use Livewire\Component;

#[Layout('layouts.app')]
class AttendanceSettings extends Component
{
    public string $work_start_time = '08:00';

    public string $work_end_time = '17:00';

    public string $check_in_open_time = '06:00';

    public string $check_out_close_time = '21:00';

    public int $late_tolerance_minutes = 10;

    public int $early_leave_tolerance_minutes = 10;

    /** @var array<int, int|string> */
    public array $work_days = [1, 2, 3, 4, 5];

    public float $threshold_accept = 0.50;

    public float $threshold_soft_reject = 0.30;

    public float $threshold_fas = 0.50;

    public float $min_det_score = 0.65;

    public function mount(): void
    {
        $setting = AttendanceSetting::current();
        $this->work_start_time = substr((string) $setting->work_start_time, 0, 5);
        $this->work_end_time = substr((string) $setting->work_end_time, 0, 5);
        $this->check_in_open_time = substr((string) $setting->check_in_open_time, 0, 5);
        $this->check_out_close_time = substr((string) $setting->check_out_close_time, 0, 5);
        $this->late_tolerance_minutes = (int) $setting->late_tolerance_minutes;
        $this->early_leave_tolerance_minutes = (int) $setting->early_leave_tolerance_minutes;
        $this->work_days = array_map('intval', $setting->work_days ?? [1, 2, 3, 4, 5]);
        $this->threshold_accept = (float) $setting->threshold_accept;
        $this->threshold_soft_reject = (float) $setting->threshold_soft_reject;
        $this->threshold_fas = (float) $setting->threshold_fas;
        $this->min_det_score = (float) $setting->min_det_score;
    }

    public function resetToDefaults(): void
    {
        $this->work_start_time = '08:00';
        $this->work_end_time = '17:00';
        $this->check_in_open_time = '06:00';
        $this->check_out_close_time = '21:00';
        $this->late_tolerance_minutes = 10;
        $this->early_leave_tolerance_minutes = 10;
        $this->work_days = [1, 2, 3, 4, 5];
        $this->threshold_accept = 0.50;
        $this->threshold_soft_reject = 0.30;
        $this->threshold_fas = 0.50;
        $this->min_det_score = 0.65;
        $this->resetValidation();
        session()->flash('info', 'Nilai formulir diisi ke Default Policy. Klik "Simpan Pengaturan" untuk menerapkan.');
    }

    public function save(AuditLogger $auditLogger): void
    {
        $validated = $this->validate([
            'work_start_time' => ['required', 'date_format:H:i'],
            'work_end_time' => ['required', 'date_format:H:i'],
            'check_in_open_time' => ['required', 'date_format:H:i'],
            'check_out_close_time' => ['required', 'date_format:H:i'],
            'late_tolerance_minutes' => ['required', 'integer', 'min:0', 'max:180'],
            'early_leave_tolerance_minutes' => ['required', 'integer', 'min:0', 'max:180'],
            'work_days' => ['required', 'array', 'min:1'],
            'work_days.*' => ['integer', 'between:1,7'],
            'threshold_accept' => ['required', 'numeric', 'between:0.1,0.99'],
            'threshold_soft_reject' => ['required', 'numeric', 'between:0.05,0.95', 'lt:threshold_accept'],
            'threshold_fas' => ['required', 'numeric', 'between:0.1,0.99'],
            'min_det_score' => ['required', 'numeric', 'between:0.1,0.99'],
        ]);

        $setting = AttendanceSetting::current();
        $oldValues = $setting->only([
            'work_start_time',
            'work_end_time',
            'check_in_open_time',
            'check_out_close_time',
            'late_tolerance_minutes',
            'early_leave_tolerance_minutes',
            'work_days',
            'threshold_accept',
            'threshold_soft_reject',
            'threshold_fas',
            'min_det_score',
        ]);

        $workDays = array_values(array_unique(array_map('intval', $validated['work_days'])));
        sort($workDays);

        $setting->update([
            'work_start_time' => $validated['work_start_time'].':00',
            'work_end_time' => $validated['work_end_time'].':00',
            'check_in_open_time' => $validated['check_in_open_time'].':00',
            'check_out_close_time' => $validated['check_out_close_time'].':00',
            'late_tolerance_minutes' => $validated['late_tolerance_minutes'],
            'early_leave_tolerance_minutes' => $validated['early_leave_tolerance_minutes'],
            'work_days' => $workDays,
            'threshold_accept' => $validated['threshold_accept'],
            'threshold_soft_reject' => $validated['threshold_soft_reject'],
            'threshold_fas' => $validated['threshold_fas'],
            'min_det_score' => $validated['min_det_score'],
        ]);

        $auditLogger->log(
            action: AuditAction::SETTINGS_UPDATED,
            actor: auth()->user(),
            oldValue: $oldValues,
            newValue: $setting->fresh()->only(array_keys($oldValues)),
        );

        session()->flash('status', 'Pengaturan jam kerja & threshold biometrik berhasil disimpan.');
    }

    public function render()
    {
        return view('livewire.admin.attendance-settings');
    }
}
