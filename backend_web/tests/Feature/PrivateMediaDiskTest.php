<?php

namespace Tests\Feature;

use App\Enums\FaceStatus;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\EvaluationLog;
use App\Models\FaceTemplateSample;
use App\Models\User;
use Carbon\CarbonImmutable;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class PrivateMediaDiskTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $employee;

    protected function setUp(): void
    {
        parent::setUp();

        Cache::flush();
        Storage::fake('local');
        Storage::fake('s3');

        config()->set('app.timezone', 'Asia/Jakarta');
        config()->set('filesystems.private_media_disk', 's3');
        config()->set('services.ai_service.url', 'http://ai-service.test');
        config()->set('services.ai_service.token', 'secret-token');
        config()->set('services.evaluation.save_debug_crops', true);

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

        $this->admin = User::factory()->create(['name' => 'Admin Cloud']);
        $this->admin->assignRole('admin');

        $this->employee = User::factory()->create([
            'employee_number' => 'EMP-901',
            'face_status' => FaceStatus::UNREGISTERED,
        ]);
        $this->employee->assignRole('employee');
    }

    protected function tearDown(): void
    {
        CarbonImmutable::setTestNow();
        parent::tearDown();
    }

    public function test_enrollment_attendance_debug_crops_and_admin_preview_use_configured_s3_private_disk(): void
    {
        CarbonImmutable::setTestNow(CarbonImmutable::parse('2026-12-22 08:05:00', 'Asia/Jakarta'));

        Sanctum::actingAs($this->employee);

        $fakeJpgBase64 = base64_encode('fake-jpeg-binary-crop');

        Http::fake([
            'http://ai-service.test/internal/ai/enroll' => Http::response([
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
                'timing_ms' => ['decode' => 5.0, 'fas' => 20.0, 'detect_align' => 30.0, 'embed' => 35.0, 'total' => 90.0],
            ], 200),
            'http://ai-service.test/internal/ai/verify' => Http::sequence()
                ->push($this->fakeVerifyPayload('SOFT_REJECT', 0.41, null, $fakeJpgBase64), 200)
                ->push($this->fakeVerifyPayload('ACCEPT', 0.72, null, $fakeJpgBase64), 200),
        ]);

        // 1. Enrollment stores samples on S3 disk (not local)
        $enrollNonce = (string) $this->postJson('/api/v1/session/challenge', ['purpose' => 'enroll'])->json('nonce');

        $this->withHeaders([
            'X-Request-Id' => 'req-s3-enroll-1',
            'X-Device-Id' => 'device-cloud-1',
        ])->post('/api/v1/face/enroll', [
            'mode' => 'INITIAL',
            'nonce' => $enrollNonce,
            'liveness_verified' => true,
            'photos' => [
                UploadedFile::fake()->image('p1.jpg', 320, 400),
                UploadedFile::fake()->image('p2.jpg', 320, 400),
                UploadedFile::fake()->image('p3.jpg', 320, 400),
            ],
        ])->assertCreated();

        $samples = FaceTemplateSample::all();
        $this->assertCount(3, $samples);

        foreach ($samples as $sample) {
            Storage::disk('s3')->assertExists($sample->sample_photo_path);
        }
        $this->assertSame([], Storage::disk('local')->allFiles());

        // 2. First attendance (SOFT_REJECT) + debug crops stored on S3
        $attNonce1 = (string) $this->postJson('/api/v1/session/challenge', ['purpose' => 'attendance'])->json('nonce');

        $this->withHeaders([
            'X-Request-Id' => 'req-s3-att-1',
            'X-Device-Id' => 'device-cloud-1',
        ])->post('/api/v1/attendance/submit', [
            'type' => 'check_in',
            'nonce' => $attNonce1,
            'liveness_verified' => true,
            'captured_at' => '2026-12-22T08:05:00+07:00',
            'photo' => UploadedFile::fake()->image('att1.jpg', 320, 400),
        ])->assertOk()->assertJsonPath('decision', 'SOFT_REJECT');

        $event = AttendanceEvent::query()->firstOrFail();
        $firstPhotoPath = (string) $event->photo_path;
        Storage::disk('s3')->assertExists($firstPhotoPath);

        $firstLog = EvaluationLog::query()->where('request_id', 'req-s3-att-1')->firstOrFail();
        Storage::disk('s3')->assertExists("evaluation_debug/{$firstLog->id}/1_loose_precrop.jpg");
        Storage::disk('s3')->assertExists("evaluation_debug/{$firstLog->id}/2_fas_context_crop.jpg");
        Storage::disk('s3')->assertExists("evaluation_debug/{$firstLog->id}/3_aligned_112x112.jpg");

        // 3. Retry attendance (ACCEPT) replaces photo on S3 and cleans up old photo on S3
        $attNonce2 = (string) $this->postJson('/api/v1/session/challenge', ['purpose' => 'attendance'])->json('nonce');

        $this->withHeaders([
            'X-Request-Id' => 'req-s3-att-2',
            'X-Device-Id' => 'device-cloud-1',
        ])->post('/api/v1/attendance/submit', [
            'type' => 'check_in',
            'nonce' => $attNonce2,
            'liveness_verified' => true,
            'captured_at' => '2026-12-22T08:06:00+07:00',
            'photo' => UploadedFile::fake()->image('att2.jpg', 320, 400),
        ])->assertOk()->assertJsonPath('decision', 'ACCEPT');

        $event->refresh();
        $secondPhotoPath = (string) $event->photo_path;
        $this->assertNotSame($firstPhotoPath, $secondPhotoPath);
        Storage::disk('s3')->assertMissing($firstPhotoPath);
        Storage::disk('s3')->assertExists($secondPhotoPath);
        $this->assertSame([], Storage::disk('local')->allFiles());

        // 4. Non-admin is forbidden from viewing private media routes; Admin streams from S3
        $this->actingAs($this->employee, 'web')
            ->get(route('admin.media.attendance', $event))
            ->assertForbidden();

        $firstSample = $samples->firstOrFail();

        $this->actingAs($this->admin, 'web')
            ->get(route('admin.media.attendance', $event))
            ->assertOk();

        $this->actingAs($this->admin, 'web')
            ->get(route('admin.media.sample', $firstSample))
            ->assertOk();

        Storage::disk('s3')->delete($secondPhotoPath);

        $this->actingAs($this->admin, 'web')
            ->get(route('admin.media.attendance', $event))
            ->assertNotFound();
    }

    /**
     * @return array<string, mixed>
     */
    private function fakeVerifyPayload(
        string $decision,
        float $cosine,
        ?string $reasonCode,
        string $cropBase64,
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
                'is_outlier_suspect' => false,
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
            'debug_crops' => [
                'fas_crop_base64' => $cropBase64,
                'aligned_face_base64' => $cropBase64,
            ],
        ];
    }
}
