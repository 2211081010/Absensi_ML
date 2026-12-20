<?php

namespace Tests\Feature\Api;

use App\Enums\AuditAction;
use App\Enums\EnrollMode;
use App\Enums\FaceStatus;
use App\Models\AttendanceSetting;
use App\Models\FaceTemplate;
use App\Models\User;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class FaceEnrollmentApiTest extends TestCase
{
    use RefreshDatabase;

    private User $employee;

    protected function setUp(): void
    {
        parent::setUp();

        Cache::flush();
        Storage::fake('local');
        $this->seed(RoleSeeder::class);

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
            'employee_number' => 'EMP-201',
            'face_status' => FaceStatus::UNREGISTERED,
        ]);
        $this->employee->assignRole('employee');
    }

    public function test_initial_enroll_activates_face_automatically_and_supports_idempotency_and_nonce_replay_guard(): void
    {
        Sanctum::actingAs($this->employee);

        Http::fake([
            'http://ai-service.test/internal/ai/enroll' => Http::response($this->fakeEnrollSuccessPayload(), 200),
        ]);

        $nonce = $this->issueChallengeNonce('enroll');
        $requestId = 'req-enroll-001';

        $response = $this->withHeaders([
            'X-Request-Id' => $requestId,
            'X-Device-Id' => 'pixel-8-01',
        ])->post('/api/v1/face/enroll', [
            'mode' => 'INITIAL',
            'nonce' => $nonce,
            'liveness_verified' => true,
            'photos' => $this->fakePhotos(3),
        ]);

        $response->assertCreated()
            ->assertJsonPath('face_status', FaceStatus::APPROVED->value)
            ->assertJsonPath('enroll_mode', EnrollMode::INITIAL->value)
            ->assertJsonPath('model_version', 'buffalo_l')
            ->assertJsonPath('request_id', $requestId);

        $this->employee->refresh();
        $this->assertSame(FaceStatus::APPROVED, $this->employee->face_status);
        $this->assertNotNull($this->employee->active_template_id);
        $this->assertDatabaseCount('face_template_samples', 3);
        $this->assertDatabaseHas('audit_logs', [
            'target_user_id' => $this->employee->id,
            'action' => AuditAction::INITIAL_ENROLL->value,
            'request_id' => $requestId,
            'device_id' => 'pixel-8-01',
        ]);

        // Retry dengan X-Request-Id sama -> idempotent replay (tidak panggil AI Service lagi)
        $retry = $this->withHeaders([
            'X-Request-Id' => $requestId,
        ])->post('/api/v1/face/enroll', [
            'mode' => 'INITIAL',
            'nonce' => $nonce,
            'liveness_verified' => true,
            'photos' => $this->fakePhotos(3),
        ]);

        $retry->assertCreated()
            ->assertJsonPath('template_id', $response->json('template_id'));
        Http::assertSentCount(1);

        // Nonce yang sama dengan X-Request-Id baru -> 409 NONCE_REPLAY_OR_EXPIRED
        $this->withHeaders([
            'X-Request-Id' => 'req-enroll-002',
        ])->post('/api/v1/face/enroll', [
            'mode' => 'INITIAL',
            'nonce' => $nonce,
            'liveness_verified' => true,
            'photos' => $this->fakePhotos(3),
        ])->assertStatus(409)->assertJsonPath('error_code', 'NONCE_REPLAY_OR_EXPIRED');
    }

    public function test_re_enroll_requires_valid_password_and_archives_previous_template(): void
    {
        Sanctum::actingAs($this->employee);

        $oldTemplate = FaceTemplate::query()->create([
            'user_id' => $this->employee->id,
            'model_version' => 'buffalo_l',
            'embedding_dim' => 512,
            'centroid_vector' => base64_encode(str_repeat("\x00\x00\x00\x00", 512)),
            'l2_normalized' => true,
            'enroll_mode' => EnrollMode::INITIAL,
            'enroll_count' => 3,
            'is_active' => true,
        ]);

        $this->employee->update([
            'face_status' => FaceStatus::APPROVED,
            'active_template_id' => $oldTemplate->id,
        ]);

        // Password salah -> 422 INVALID_PASSWORD
        $badNonce = $this->issueChallengeNonce('enroll');
        $this->withHeaders(['X-Request-Id' => 'req-reenroll-bad'])
            ->post('/api/v1/face/enroll', [
                'mode' => 'RE_ENROLL',
                'password' => 'wrong-password',
                'nonce' => $badNonce,
                'liveness_verified' => true,
                'photos' => $this->fakePhotos(3),
            ])
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'INVALID_PASSWORD');

        // Password benar -> 201, template lama jadi is_active=false
        Http::fake([
            'http://ai-service.test/internal/ai/enroll' => Http::response($this->fakeEnrollSuccessPayload(), 200),
        ]);

        $goodNonce = $this->issueChallengeNonce('enroll');
        $res = $this->withHeaders(['X-Request-Id' => 'req-reenroll-ok'])
            ->post('/api/v1/face/enroll', [
                'mode' => 'RE_ENROLL',
                'password' => 'password',
                'nonce' => $goodNonce,
                'liveness_verified' => true,
                'photos' => $this->fakePhotos(3),
            ]);

        $res->assertCreated()->assertJsonPath('enroll_mode', EnrollMode::RE_ENROLL->value);

        $oldTemplate->refresh();
        $this->employee->refresh();

        $this->assertFalse($oldTemplate->is_active);
        $this->assertNotSame($oldTemplate->id, $this->employee->active_template_id);
        $this->assertDatabaseHas('audit_logs', [
            'target_user_id' => $this->employee->id,
            'action' => AuditAction::RE_ENROLL->value,
            'request_id' => 'req-reenroll-ok',
        ]);
    }

    public function test_enroll_maps_spoof_detected_422_and_ai_timeout_504(): void
    {
        Sanctum::actingAs($this->employee);

        Http::fake([
            'http://ai-service.test/internal/ai/enroll' => Http::response([
                'error_code' => 'SPOOF_DETECTED',
                'message' => 'Terindikasi serangan spoof pada foto pendaftaran.',
                'details' => ['fas_score' => 0.12],
                'request_id' => 'req-enroll-spoof',
            ], 422),
        ]);

        $this->withHeaders(['X-Request-Id' => 'req-enroll-spoof'])
            ->post('/api/v1/face/enroll', [
                'mode' => 'INITIAL',
                'nonce' => $this->issueChallengeNonce('enroll'),
                'liveness_verified' => true,
                'photos' => $this->fakePhotos(3),
            ])
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'SPOOF_DETECTED');

        Http::fake([
            'http://ai-service.test/internal/ai/enroll' => function (): void {
                throw new ConnectionException('Connection timed out');
            },
        ]);

        $this->withHeaders(['X-Request-Id' => 'req-enroll-timeout'])
            ->post('/api/v1/face/enroll', [
                'mode' => 'INITIAL',
                'nonce' => $this->issueChallengeNonce('enroll'),
                'liveness_verified' => true,
                'photos' => $this->fakePhotos(3),
            ])
            ->assertStatus(504)
            ->assertJsonPath('error_code', 'SERVICE_TIMEOUT');
    }

    private function issueChallengeNonce(string $purpose): string
    {
        $res = $this->postJson('/api/v1/session/challenge', ['purpose' => $purpose]);

        return (string) $res->json('nonce');
    }

    /**
     * @return list<UploadedFile>
     */
    private function fakePhotos(int $count): array
    {
        $files = [];
        for ($i = 1; $i <= $count; $i++) {
            $files[] = UploadedFile::fake()->image("pose_{$i}.jpg", 320, 400);
        }

        return $files;
    }

    /**
     * @return array<string, mixed>
     */
    private function fakeEnrollSuccessPayload(): array
    {
        return [
            'model_info' => [
                'name' => 'buffalo_l',
                'version' => 'buffalo_l',
                'embedding_dim' => 512,
            ],
            'fas_info' => [
                'name' => 'minifasnet_v2',
                'version' => 'minifasnet_v2_onnx',
            ],
            'centroid' => [
                'float32_base64' => base64_encode(str_repeat("\x00\x00\x80\x3f", 512)),
                'norm' => 1.0,
                'count' => 3,
            ],
            'per_frame_summary' => [
                ['det_score' => 0.91, 'fas_score' => 0.93, 'geometry' => ['bbox' => [10, 20, 200, 260], 'landmarks' => [[70, 100]]]],
                ['det_score' => 0.90, 'fas_score' => 0.92, 'geometry' => ['bbox' => [12, 22, 202, 262], 'landmarks' => [[72, 102]]]],
                ['det_score' => 0.89, 'fas_score' => 0.94, 'geometry' => ['bbox' => [11, 21, 201, 261], 'landmarks' => [[71, 101]]]],
            ],
            'timing_ms' => [
                'decode' => 5.0,
                'fas' => 20.0,
                'detect_align' => 30.0,
                'embed' => 35.0,
                'total' => 90.0,
            ],
        ];
    }
}
