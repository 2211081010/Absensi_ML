<?php

namespace Tests\Feature\Api;

use App\Enums\AttendanceStatus;
use App\Enums\AttendanceType;
use App\Enums\EnrollMode;
use App\Enums\FaceStatus;
use App\Enums\HolidayType;
use App\Enums\VerificationDecision;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\FaceTemplate;
use App\Models\Holiday;
use App\Models\User;
use Carbon\CarbonImmutable;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class AttendanceApiTest extends TestCase
{
    use RefreshDatabase;

    private User $employee;

    private FaceTemplate $template;

    protected function setUp(): void
    {
        parent::setUp();

        Cache::flush();
        Storage::fake('local');
        $this->seed(RoleSeeder::class);

        config()->set('app.timezone', 'Asia/Jakarta');
        config()->set('services.ai_service.url', 'http://ai-service.test');
        config()->set('services.ai_service.token', 'secret-token');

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

        $this->employee = User::factory()->create([
            'employee_number' => 'EMP-301',
            'face_status' => FaceStatus::APPROVED,
        ]);
        $this->employee->assignRole('employee');

        $this->template = FaceTemplate::query()->create([
            'user_id' => $this->employee->id,
            'model_version' => 'buffalo_l',
            'embedding_dim' => 512,
            'centroid_vector' => base64_encode(str_repeat("\x00\x00\x80\x3f", 512)),
            'l2_normalized' => true,
            'enroll_mode' => EnrollMode::INITIAL,
            'enroll_count' => 3,
            'is_active' => true,
        ]);

        $this->employee->update(['active_template_id' => $this->template->id]);
    }

    protected function tearDown(): void
    {
        CarbonImmutable::setTestNow();
        parent::tearDown();
    }

    public function test_check_in_and_check_out_resolve_late_and_early_leave_and_prevent_duplicates(): void
    {
        Sanctum::actingAs($this->employee);

        // Tidak boleh check_out sebelum check_in -> 409 CHECK_IN_REQUIRED
        $this->submitAttendance('check_out', '2026-12-14T16:40:00+07:00', 'req-att-00')
            ->assertStatus(409)
            ->assertJsonPath('error_code', 'CHECK_IN_REQUIRED');

        Http::fake([
            'http://ai-service.test/internal/ai/verify' => Http::response($this->fakeVerifyPayload('ACCEPT', 0.78), 200),
        ]);

        // Check-in 08:15 (lewat toleransi 10 menit dari 08:00) -> late
        $this->submitAttendance('check_in', '2026-12-14T08:15:00+07:00', 'req-att-01')
            ->assertOk()
            ->assertJsonPath('decision', 'ACCEPT')
            ->assertJsonPath('attendance_status', AttendanceStatus::LATE->value);

        // Check-in ulang pada hari sama -> 409 ALREADY_CHECKED_IN
        $this->submitAttendance('check_in', '2026-12-14T08:20:00+07:00', 'req-att-02')
            ->assertStatus(409)
            ->assertJsonPath('error_code', 'ALREADY_CHECKED_IN');

        // Check-out 16:40 (lebih awal > 10 menit sebelum 17:00) -> early_leave
        $this->submitAttendance('check_out', '2026-12-14T16:40:00+07:00', 'req-att-03')
            ->assertOk()
            ->assertJsonPath('decision', 'ACCEPT')
            ->assertJsonPath('attendance_status', AttendanceStatus::EARLY_LEAVE->value);
    }

    public function test_soft_reject_and_reject_return_200_and_allow_retry_until_accepted(): void
    {
        Sanctum::actingAs($this->employee);

        Http::fake([
            'http://ai-service.test/internal/ai/verify' => Http::sequence()
                ->push($this->fakeVerifyPayload('REJECT', 0.18, 'FACE_MISMATCH'), 200)
                ->push($this->fakeVerifyPayload('SOFT_REJECT', 0.42, null, true), 200)
                ->push($this->fakeVerifyPayload('ACCEPT', 0.74), 200),
        ]);

        $this->submitAttendance('check_in', '2026-12-14T08:05:00+07:00', 'req-zone-1')
            ->assertOk()
            ->assertJsonPath('decision', 'REJECT')
            ->assertJsonPath('flags.reason_code', 'FACE_MISMATCH')
            ->assertJsonPath('attendance_status', null);

        $this->submitAttendance('check_in', '2026-12-14T08:06:00+07:00', 'req-zone-2')
            ->assertOk()
            ->assertJsonPath('decision', 'SOFT_REJECT')
            ->assertJsonPath('flags.is_outlier_suspect', true);

        // Retry masih diizinkan dan menimpa baris (user_id, date, type) yang sama
        $this->submitAttendance('check_in', '2026-12-14T08:07:00+07:00', 'req-zone-3')
            ->assertOk()
            ->assertJsonPath('decision', 'ACCEPT')
            ->assertJsonPath('attendance_status', AttendanceStatus::ON_TIME->value);

        $this->assertDatabaseCount('attendance_events', 1);
    }

    public function test_attendance_enforces_holiday_non_working_day_outside_hours_and_face_status_403(): void
    {
        Sanctum::actingAs($this->employee);

        // Di luar window check_in_open_time (06:00) - check_out_close_time (21:00)
        $this->submitAttendance('check_in', '2026-12-14T05:30:00+07:00', 'req-pol-1')
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'OUTSIDE_WORK_HOURS');

        // Sabtu -> NON_WORKING_DAY
        $this->submitAttendance('check_in', '2026-12-19T08:00:00+07:00', 'req-pol-2')
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'NON_WORKING_DAY');

        // Hari libur aktif -> HOLIDAY
        Holiday::query()->create([
            'date' => '2026-12-15',
            'name' => 'Libur Nasional Uji',
            'type' => HolidayType::NATIONAL,
            'is_active' => true,
        ]);

        $this->submitAttendance('check_in', '2026-12-15T08:00:00+07:00', 'req-pol-3')
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'HOLIDAY');

        // Face disabled -> FACE_NOT_APPROVED
        $this->employee->update(['face_status' => FaceStatus::DISABLED]);

        $this->submitAttendance('check_in', '2026-12-14T08:00:00+07:00', 'req-pol-4')
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'FACE_NOT_APPROVED');
    }

    public function test_attendance_maps_422_and_504_from_liveness_and_ai_service(): void
    {
        Sanctum::actingAs($this->employee);

        // liveness_verified=false -> 422 LIVENESS_FAILED
        $this->withHeaders(['X-Request-Id' => 'req-err-liveness'])
            ->post('/api/v1/attendance/submit', [
                'type' => 'check_in',
                'photo' => UploadedFile::fake()->image('probe.jpg', 320, 400),
                'liveness_verified' => false,
                'nonce' => $this->issueChallengeNonce(),
                'captured_at' => '2026-12-14T08:00:00+07:00',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'LIVENESS_FAILED');

        Http::fake([
            'http://ai-service.test/internal/ai/verify' => Http::response([
                'error_code' => 'SPOOF_DETECTED',
                'message' => 'Terindikasi serangan spoofing.',
                'details' => ['fas_score' => 0.15],
                'request_id' => 'req-err-spoof',
            ], 422),
        ]);

        $this->submitAttendance('check_in', '2026-12-14T08:00:00+07:00', 'req-err-spoof')
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'SPOOF_DETECTED');

        Http::fake([
            'http://ai-service.test/internal/ai/verify' => function (): void {
                throw new ConnectionException('Read timed out');
            },
        ]);

        $this->submitAttendance('check_in', '2026-12-14T08:00:00+07:00', 'req-err-timeout')
            ->assertStatus(504)
            ->assertJsonPath('error_code', 'SERVICE_TIMEOUT');
    }

    public function test_history_and_request_review_endpoints_enforce_ownership_and_decision(): void
    {
        $otherEmployee = User::factory()->create();
        $otherEmployee->assignRole('employee');

        $softRejectEvent = AttendanceEvent::query()->create([
            'user_id' => $this->employee->id,
            'template_id' => $this->template->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-hist-1',
            'nonce' => 'nonce-hist-1',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:02:00',
            'cosine_similarity' => 0.41,
            'fas_score' => 0.90,
            'det_score' => 0.89,
            'decision' => VerificationDecision::SOFT_REJECT,
        ]);

        $acceptEvent = AttendanceEvent::query()->create([
            'user_id' => $this->employee->id,
            'template_id' => $this->template->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-hist-2',
            'nonce' => 'nonce-hist-2',
            'date' => '2026-12-15',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-15 08:00:00',
            'decision' => VerificationDecision::ACCEPT,
            'attendance_status' => AttendanceStatus::ON_TIME,
        ]);

        Sanctum::actingAs($otherEmployee);
        $this->postJson("/api/v1/attendance/{$softRejectEvent->id}/request-review")
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'FORBIDDEN');

        Sanctum::actingAs($this->employee);
        $this->postJson("/api/v1/attendance/{$acceptEvent->id}/request-review")
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'VALIDATION_ERROR');

        $this->postJson("/api/v1/attendance/{$softRejectEvent->id}/request-review", [
            'note' => 'Pencahayaan lorong agak gelap.',
        ])
            ->assertOk()
            ->assertJsonPath('event_id', $softRejectEvent->id);

        $this->assertNotNull($softRejectEvent->fresh()->review_requested_at);

        $this->getJson('/api/v1/attendance/history?from=2026-12-14&to=2026-12-14')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.event_id', $softRejectEvent->id);
    }

    private function submitAttendance(string $type, string $capturedAt, string $requestId)
    {
        return $this->withHeaders([
            'X-Request-Id' => $requestId,
            'X-Device-Id' => 'pixel-8-01',
        ])->post('/api/v1/attendance/submit', [
            'type' => $type,
            'photo' => UploadedFile::fake()->image('probe.jpg', 320, 400),
            'liveness_verified' => true,
            'nonce' => $this->issueChallengeNonce(),
            'captured_at' => $capturedAt,
        ]);
    }

    private function issueChallengeNonce(): string
    {
        $res = $this->postJson('/api/v1/session/challenge', ['purpose' => 'attendance']);

        return (string) $res->json('nonce');
    }

    /**
     * @return array<string, mixed>
     */
    private function fakeVerifyPayload(
        string $decision,
        float $cosine,
        ?string $reasonCode = null,
        bool $isOutlier = false,
    ): array {
        return [
            'decision' => $decision,
            'scores' => [
                'cosine_similarity' => $cosine,
                'fas_score' => 0.92,
                'det_score' => 0.89,
            ],
            'geometry' => [
                'bbox' => [20, 30, 220, 280],
                'landmarks' => [[80, 110], [140, 110], [110, 145], [85, 185], [135, 185]],
            ],
            'flags' => [
                'is_outlier_suspect' => $isOutlier,
                'suggest_re_enrollment' => $decision === 'SOFT_REJECT',
                'reason_code' => $reasonCode,
            ],
            'model_info' => [
                'name' => 'buffalo_l',
                'version' => 'buffalo_l',
            ],
            'fas_info' => [
                'name' => 'minifasnet_v2',
                'version' => 'minifasnet_v2_onnx',
            ],
            'timing_ms' => [
                'decode' => 4.5,
                'fas' => 17.2,
                'detect_align' => 22.1,
                'embed' => 29.4,
                'total' => 73.2,
            ],
        ];
    }
}
