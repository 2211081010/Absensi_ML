<?php

namespace Tests\Feature;

use App\Enums\AttendanceStatus;
use App\Enums\AttendanceType;
use App\Enums\AuditAction;
use App\Enums\HolidayType;
use App\Enums\VerificationDecision;
use App\Livewire\Admin\EvaluationExport;
use App\Livewire\Admin\Reports;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\AuditLog;
use App\Models\EvaluationLog;
use App\Models\Holiday;
use App\Models\User;
use App\Services\AttendanceReportService;
use App\Services\EvaluationCleanupService;
use App\Services\EvaluationCsvExporter;
use Carbon\CarbonImmutable;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Storage;
use Livewire\Livewire;
use Tests\TestCase;

class ReportsAndEvaluationExportTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $employeeA;

    private User $employeeB;

    protected function setUp(): void
    {
        parent::setUp();

        $this->seed(RoleSeeder::class);

        AttendanceSetting::query()->create([
            'work_start_time' => '08:00:00',
            'work_end_time' => '17:00:00',
            'check_in_open_time' => '06:00:00',
            'check_out_close_time' => '21:00:00',
            'late_tolerance_minutes' => 10,
            'early_leave_tolerance_minutes' => 10,
            'work_days' => [1, 2, 3, 4, 5],
            'threshold_accept' => 0.50,
            'threshold_soft_reject' => 0.30,
            'threshold_fas' => 0.50,
            'min_det_score' => 0.65,
        ]);

        $this->admin = User::factory()->create(['name' => 'Admin Test']);
        $this->admin->assignRole('admin');

        $this->employeeA = User::factory()->create([
            'name' => 'Budi Santoso',
            'employee_number' => 'EMP-101',
        ]);
        $this->employeeA->assignRole('employee');

        $this->employeeB = User::factory()->create([
            'name' => 'Siti Aminah',
            'employee_number' => 'EMP-102',
        ]);
        $this->employeeB->assignRole('employee');
    }

    public function test_non_admin_cannot_access_reports_and_evaluation_export(): void
    {
        $this->actingAs($this->employeeA)->get('/admin/reports')->assertForbidden();
        $this->actingAs($this->employeeA)->get('/admin/evaluation-export')->assertForbidden();
    }

    public function test_daily_report_resolves_present_incomplete_absent_holiday_and_off_day(): void
    {
        // 2026-12-14 (Senin), 2026-12-15 (Selasa), 2026-12-16 (Rabu - Libur), 2026-12-19 (Sabtu - Off Day)
        Holiday::query()->create([
            'date' => '2026-12-16',
            'name' => 'Libur Uji',
            'type' => HolidayType::CUSTOM,
            'is_active' => true,
            'created_by' => $this->admin->id,
        ]);

        // Employee A: 2026-12-14 check_in + check_out (OVERRIDE_APPROVED) => present
        $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '07:55:00');
        $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_OUT, VerificationDecision::OVERRIDE_APPROVED, AttendanceStatus::ON_TIME, '17:05:00');

        // Employee B: 2026-12-14 hanya check_in => incomplete
        $this->createEvent($this->employeeB, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::LATE, '08:25:00');

        // Employee A: 2026-12-15 hanya SOFT_REJECT tanpa ACCEPT => absent
        $this->createEvent($this->employeeA, '2026-12-15', AttendanceType::CHECK_IN, VerificationDecision::SOFT_REJECT, null, '08:00:00');

        $service = app(AttendanceReportService::class);
        $report = $service->buildDailyReport(
            CarbonImmutable::parse('2026-12-14'),
            CarbonImmutable::parse('2026-12-19'),
        );

        // 6 hari * 2 employee = 12 baris
        // Hari kerja tanpa libur: 14 (Senin), 15 (Selasa), 17 (Kamis), 18 (Jumat) = 4 hari * 2 = 8 slot kerja
        // 14: A=present (1), B=incomplete (1)
        // 15, 17, 18: 6 slot absent
        // 16 (Rabu libur): 2 holiday
        // 19 (Sabtu): 2 off_day
        $this->assertSame([
            'present' => 1,
            'incomplete' => 1,
            'absent' => 6,
            'holiday' => 2,
            'off_day' => 2,
            'total' => 12,
        ], $report['summary']);
    }

    public function test_reports_component_renders_and_exports_daily_csv(): void
    {
        $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '07:58:00');
        $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_OUT, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '17:02:00');

        $this->actingAs($this->admin);

        $this->get('/admin/reports')->assertOk();

        Livewire::test(Reports::class)
            ->set('dateFrom', '2026-12-14')
            ->set('dateTo', '2026-12-14')
            ->set('statusFilter', 'present')
            ->assertSee('Budi Santoso')
            ->assertDontSee('Siti Aminah')
            ->call('exportCsv')
            ->assertFileDownloaded('rekap-kehadiran-20261214-20261214.csv');
    }

    public function test_evaluation_csv_exporter_outputs_exact_columns_timings_and_filters(): void
    {
        $ev1 = $this->createEvent(
            user: $this->employeeA,
            date: '2026-12-14',
            type: AttendanceType::CHECK_IN,
            decision: VerificationDecision::ACCEPT,
            attendanceStatus: AttendanceStatus::ON_TIME,
            time: '08:00:00',
            testLabel: 'genuine',
            timing: [
                'decode' => 4.12,
                'fas' => 18.45,
                'detect_align' => 24.30,
                'embed' => 31.80,
                'total' => 78.67,
            ],
        );

        $this->createEvent(
            user: $this->employeeB,
            date: '2026-12-14',
            type: AttendanceType::CHECK_IN,
            decision: VerificationDecision::REJECT,
            attendanceStatus: null,
            time: '08:05:00',
            testLabel: '=spoof_photo',
            timing: null,
            reasonCode: 'FACE_MISMATCH',
        );

        $exporter = app(EvaluationCsvExporter::class);
        $stream = fopen('php://temp', 'r+');
        $this->assertNotFalse($stream);

        $exporter->writeToStream($stream);
        rewind($stream);
        $lines = [];
        while (($row = fgetcsv($stream)) !== false) {
            $lines[] = $row;
        }
        fclose($stream);

        $this->assertCount(3, $lines);
        $this->assertSame(EvaluationCsvExporter::HEADERS, $lines[0]);

        $row1 = array_combine(EvaluationCsvExporter::HEADERS, $lines[1]);
        $this->assertSame((string) $ev1->id, $row1['event_id']);
        $this->assertSame('genuine', $row1['test_label']);
        $this->assertSame('4.12', $row1['timing_decode_ms']);
        $this->assertSame('18.45', $row1['timing_fas_ms']);
        $this->assertSame('24.30', $row1['timing_detect_align_ms']);
        $this->assertSame('31.80', $row1['timing_embed_ms']);
        $this->assertSame('78.67', $row1['timing_total_ms']);
        $this->assertSame('buffalo_l', $row1['model_version']);
        $this->assertSame('minifasnet_v2_onnx', $row1['fas_model_version']);

        // Sanitasi CSV formula injection & null timing
        $row2 = array_combine(EvaluationCsvExporter::HEADERS, $lines[2]);
        $this->assertSame("'=spoof_photo", $row2['test_label']);
        $this->assertSame('FACE_MISMATCH', $row2['reason_code']);
        $this->assertSame('', $row2['timing_total_ms']);

        $this->actingAs($this->admin);
        $this->get('/admin/evaluation-export')->assertOk();

        Livewire::test(EvaluationExport::class)
            ->set('testLabelFilter', 'genuine')
            ->assertSee('78.67 ms')
            ->assertDontSee('FACE_MISMATCH')
            ->call('downloadCsv')
            ->assertFileDownloaded();
    }

    public function test_evaluation_cleanup_controls_are_hidden_and_forbidden_when_evaluation_mode_disabled(): void
    {
        config()->set('services.evaluation.enabled', false);

        $ev = $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '08:00:00');
        $log = EvaluationLog::query()->where('attendance_event_id', $ev->id)->firstOrFail();

        $this->actingAs($this->admin);

        Livewire::test(EvaluationExport::class)
            ->assertDontSee('Hapus Data Uji')
            ->assertDontSee('Mode Evaluasi Aktif')
            ->call('openBatchDeleteModal', EvaluationCleanupService::SCOPE_PROBE_ONLY)
            ->assertForbidden();

        Livewire::test(EvaluationExport::class)
            ->call('openSingleDeleteModal', $log->id)
            ->assertForbidden();

        Livewire::test(EvaluationExport::class)
            ->set('deleteScope', EvaluationCleanupService::SCOPE_SINGLE)
            ->set('deletingLogId', $log->id)
            ->set('deleteConfirmText', 'HAPUS')
            ->call('deleteEvaluationData')
            ->assertForbidden();

        $this->assertDatabaseHas('evaluation_logs', ['id' => $log->id]);
        $this->assertDatabaseHas('attendance_events', ['id' => $ev->id]);
    }

    public function test_evaluation_cleanup_requires_exact_confirm_keyword(): void
    {
        config()->set('services.evaluation.enabled', true);

        $probe = EvaluationLog::query()->create([
            'user_id' => $this->employeeA->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-probe-confirm',
            'nonce' => 'nonce-probe-confirm',
            'device_id' => 'dev-test-01',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:00:00',
            'is_evaluation_probe' => true,
            'active_liveness_passed' => true,
            'http_status' => 200,
            'decision' => 'ACCEPT',
            'test_label' => 'genuine',
        ]);

        $this->actingAs($this->admin);

        Livewire::test(EvaluationExport::class)
            ->assertSee('Hapus Data Uji')
            ->call('openBatchDeleteModal', EvaluationCleanupService::SCOPE_PROBE_ONLY)
            ->set('deleteConfirmText', 'hapus')
            ->call('deleteEvaluationData')
            ->assertHasErrors(['deleteConfirmText']);

        $this->assertDatabaseHas('evaluation_logs', ['id' => $probe->id]);
        $this->assertDatabaseCount('audit_logs', 0);
    }

    public function test_evaluation_cleanup_probe_only_deletes_filtered_probes_and_debug_dirs_only(): void
    {
        config()->set('services.evaluation.enabled', true);
        config()->set('filesystems.private_media_disk', 'local');
        Storage::fake('local');

        $officialEvent = $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '08:00:00', 'genuine');
        $officialEvent->update(['photo_path' => 'attendances/1/2026-12-14/official.jpg']);
        EvaluationLog::query()->where('attendance_event_id', $officialEvent->id)->update(['photo_path' => 'attendances/1/2026-12-14/official.jpg']);
        Storage::disk('local')->put('attendances/1/2026-12-14/official.jpg', 'img');
        Storage::disk('local')->put('enrollments/1/req-init/sample.jpg', 'sample');

        $probeTarget = EvaluationLog::query()->create([
            'user_id' => $this->employeeA->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-probe-target',
            'nonce' => 'nonce-probe-target',
            'device_id' => 'dev-test-01',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:10:00',
            'is_evaluation_probe' => true,
            'active_liveness_passed' => true,
            'http_status' => 422,
            'decision' => 'HARD_REJECT',
            'reason_code' => 'SPOOF_DETECTED',
            'test_label' => 'spoof_photo',
        ]);
        $probeDir = "evaluation_debug/{$probeTarget->id}";
        $probeTarget->update(['debug_crops_dir' => $probeDir]);
        Storage::disk('local')->put("{$probeDir}/1_loose_precrop.jpg", 'crop1');
        Storage::disk('local')->put("{$probeDir}/2_fas_context_crop.jpg", 'crop2');

        $probeOther = EvaluationLog::query()->create([
            'user_id' => $this->employeeB->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-probe-other',
            'nonce' => 'nonce-probe-other',
            'device_id' => 'dev-test-01',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:15:00',
            'is_evaluation_probe' => true,
            'active_liveness_passed' => true,
            'http_status' => 200,
            'decision' => 'ACCEPT',
            'test_label' => 'genuine',
        ]);

        $this->actingAs($this->admin);

        Livewire::test(EvaluationExport::class)
            ->set('testLabelFilter', 'spoof_photo')
            ->call('openBatchDeleteModal', EvaluationCleanupService::SCOPE_PROBE_ONLY)
            ->set('deleteReason', 'Bersihkan probe spoof uji coba')
            ->set('deleteConfirmText', 'HAPUS')
            ->call('deleteEvaluationData')
            ->assertHasNoErrors();

        $this->assertDatabaseMissing('evaluation_logs', ['id' => $probeTarget->id]);
        $this->assertDatabaseHas('evaluation_logs', ['id' => $probeOther->id]);
        $this->assertDatabaseHas('attendance_events', ['id' => $officialEvent->id]);

        Storage::disk('local')->assertMissing("{$probeDir}/1_loose_precrop.jpg");
        Storage::disk('local')->assertExists('attendances/1/2026-12-14/official.jpg');
        Storage::disk('local')->assertExists('enrollments/1/req-init/sample.jpg');

        $audit = AuditLog::query()->where('action', AuditAction::EVALUATION_DATA_DELETED->value)->first();
        $this->assertNotNull($audit);
        $this->assertSame($this->admin->id, $audit->actor_id);
        $this->assertSame('probe_only', $audit->new_value_json['scope']);
        $this->assertSame(1, $audit->new_value_json['deleted_evaluation_logs']);
        $this->assertSame(0, $audit->new_value_json['deleted_attendance_events']);
    }

    public function test_evaluation_cleanup_filtered_all_deletes_linked_events_photos_and_refreshes_soft_reject_cache(): void
    {
        config()->set('services.evaluation.enabled', true);
        config()->set('filesystems.private_media_disk', 'local');
        Storage::fake('local');

        $softRejectEvent = $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::SOFT_REJECT, null, '08:00:00', 'uji_awal');
        $softRejectEvent->update([
            'review_requested_at' => now(),
            'photo_path' => 'attendances/1/2026-12-14/soft.jpg',
        ]);
        $softLog = EvaluationLog::query()->where('attendance_event_id', $softRejectEvent->id)->firstOrFail();
        $softDir = "evaluation_debug/{$softLog->id}";
        $softLog->update([
            'photo_path' => 'attendances/1/2026-12-14/soft.jpg',
            'debug_crops_dir' => $softDir,
        ]);
        Storage::disk('local')->put('attendances/1/2026-12-14/soft.jpg', 'soft');
        Storage::disk('local')->put("{$softDir}/1_loose_precrop.jpg", 'crop');

        $keepEvent = $this->createEvent($this->employeeB, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '08:02:00', 'genuine');
        $keepEvent->update(['photo_path' => 'attendances/2/2026-12-14/keep.jpg']);
        EvaluationLog::query()->where('attendance_event_id', $keepEvent->id)->update(['photo_path' => 'attendances/2/2026-12-14/keep.jpg']);
        Storage::disk('local')->put('attendances/2/2026-12-14/keep.jpg', 'keep');

        // Prime cache badge SOFT_REJECT
        $this->assertSame(1, AttendanceReportService::cachedPendingSoftRejectCount());

        $this->actingAs($this->admin);

        Livewire::test(EvaluationExport::class)
            ->set('testLabelFilter', 'uji_awal')
            ->call('openBatchDeleteModal', EvaluationCleanupService::SCOPE_FILTERED_ALL)
            ->set('deleteConfirmText', 'HAPUS')
            ->call('deleteEvaluationData')
            ->assertHasNoErrors();

        $this->assertDatabaseMissing('evaluation_logs', ['id' => $softLog->id]);
        $this->assertDatabaseMissing('attendance_events', ['id' => $softRejectEvent->id]);
        $this->assertDatabaseHas('attendance_events', ['id' => $keepEvent->id]);

        Storage::disk('local')->assertMissing('attendances/1/2026-12-14/soft.jpg');
        Storage::disk('local')->assertMissing("{$softDir}/1_loose_precrop.jpg");
        Storage::disk('local')->assertExists('attendances/2/2026-12-14/keep.jpg');

        $this->assertSame(0, AttendanceReportService::cachedPendingSoftRejectCount());
    }

    public function test_evaluation_cleanup_single_row_preserves_event_when_other_log_still_references_it_and_deletes_when_last(): void
    {
        config()->set('services.evaluation.enabled', true);
        config()->set('filesystems.private_media_disk', 'local');
        Storage::fake('local');

        $event = $this->createEvent($this->employeeA, '2026-12-14', AttendanceType::CHECK_IN, VerificationDecision::ACCEPT, AttendanceStatus::ON_TIME, '08:05:00', 'genuine');
        $event->update(['photo_path' => 'attendances/1/2026-12-14/final.jpg']);
        Storage::disk('local')->put('attendances/1/2026-12-14/final.jpg', 'final');

        $finalLog = EvaluationLog::query()->where('attendance_event_id', $event->id)->firstOrFail();
        $finalLog->update(['photo_path' => 'attendances/1/2026-12-14/final.jpg']);

        $retryLog = EvaluationLog::query()->create([
            'attendance_event_id' => $event->id,
            'user_id' => $this->employeeA->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-retry-old',
            'nonce' => 'nonce-retry-old',
            'device_id' => 'dev-test-01',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:00:00',
            'is_evaluation_probe' => false,
            'active_liveness_passed' => true,
            'http_status' => 200,
            'decision' => 'SOFT_REJECT',
            'photo_path' => 'attendances/1/2026-12-14/final.jpg',
        ]);

        $this->actingAs($this->admin);

        // Hapus retry log dulu -> attendance_event & photo harus tetap ada karena masih dirujuk $finalLog
        Livewire::test(EvaluationExport::class)
            ->call('openSingleDeleteModal', $retryLog->id)
            ->set('deleteConfirmText', 'HAPUS')
            ->call('deleteEvaluationData')
            ->assertHasNoErrors();

        $this->assertDatabaseMissing('evaluation_logs', ['id' => $retryLog->id]);
        $this->assertDatabaseHas('evaluation_logs', ['id' => $finalLog->id]);
        $this->assertDatabaseHas('attendance_events', ['id' => $event->id]);
        Storage::disk('local')->assertExists('attendances/1/2026-12-14/final.jpg');

        // Hapus log terakhir -> attendance_event & photo ikut bersih
        Livewire::test(EvaluationExport::class)
            ->call('openSingleDeleteModal', $finalLog->id)
            ->set('deleteConfirmText', 'HAPUS')
            ->call('deleteEvaluationData')
            ->assertHasNoErrors();

        $this->assertDatabaseMissing('evaluation_logs', ['id' => $finalLog->id]);
        $this->assertDatabaseMissing('attendance_events', ['id' => $event->id]);
        Storage::disk('local')->assertMissing('attendances/1/2026-12-14/final.jpg');
    }

    /**
     * @param  array<string, float>|null  $timing
     */
    private function createEvent(
        User $user,
        string $date,
        AttendanceType $type,
        VerificationDecision $decision,
        ?AttendanceStatus $attendanceStatus,
        string $time,
        ?string $testLabel = null,
        ?array $timing = null,
        ?string $reasonCode = null,
    ): AttendanceEvent {
        $event = AttendanceEvent::query()->create([
            'user_id' => $user->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => $reqId = 'req-'.uniqid('', true),
            'nonce' => $nonce = 'nonce-'.uniqid('', true),
            'device_id' => 'dev-test-01',
            'date' => $date,
            'type' => $type,
            'captured_at' => "{$date} {$time}",
            'cosine_similarity' => $decision === VerificationDecision::REJECT ? 0.1800 : 0.7250,
            'fas_score' => 0.9100,
            'det_score' => 0.8800,
            'decision' => $decision,
            'reason_code' => $reasonCode,
            'attendance_status' => $attendanceStatus,
            'is_outlier_suspect' => false,
            'suggest_re_enrollment' => false,
            'timing_ms_json' => $timing,
            'test_label' => $testLabel,
        ]);

        EvaluationLog::query()->create([
            'attendance_event_id' => $event->id,
            'user_id' => $user->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => $reqId,
            'nonce' => $nonce,
            'device_id' => 'dev-test-01',
            'date' => $date,
            'type' => $type,
            'captured_at' => "{$date} {$time}",
            'is_evaluation_probe' => false,
            'active_liveness_passed' => true,
            'http_status' => 200,
            'cosine_similarity' => $event->cosine_similarity,
            'fas_score' => $event->fas_score,
            'det_score' => $event->det_score,
            'decision' => $decision->value,
            'reason_code' => $reasonCode,
            'is_outlier_suspect' => false,
            'suggest_re_enrollment' => false,
            'timing_ms_json' => $timing,
            'test_label' => $testLabel,
        ]);

        return $event;
    }
}
