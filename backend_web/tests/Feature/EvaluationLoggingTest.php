<?php

namespace Tests\Feature;

use App\Enums\EnrollMode;
use App\Enums\FaceStatus;
use App\Livewire\Admin\SoftRejectReviewQueue;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\EvaluationLog;
use App\Models\FaceTemplate;
use App\Models\User;
use App\Services\EvaluationCsvExporter;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Livewire\Livewire;
use Tests\TestCase;

class EvaluationLoggingTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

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
        config()->set('services.evaluation.enabled', false);
        config()->set('services.evaluation.save_debug_crops', false);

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

        $this->admin = User::factory()->create(['name' => 'Admin Eval']);
        $this->admin->assignRole('admin');

        $this->employee = User::factory()->create([
            'employee_number' => 'EMP-401',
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

    public function test_retries_and_422_spoof_are_logged_append_only_without_overwriting(): void
    {
        Sanctum::actingAs($this->employee);

        Http::fake([
            'http://ai-service.test/internal/ai/verify' => Http::sequence()
                ->push([
                    'error_code' => 'SPOOF_DETECTED',
                    'message' => 'Wajah terindikasi spoof.',
                    'details' => [
                        'fas_score' => 0.1425,
                        'det_score' => 0.8840,
                        'cosine_similarity' => 0.6710,
                        'model_version' => 'buffalo_l',
                        'fas_model_version' => 'minifasnet_v2_onnx',
                        'timing_ms' => [
                            'decode' => 3.1,
                            'detect_align' => 19.4,
                            'fas' => 12.6,
                            'embed' => 0.2,
                            'total' => 35.3,
                        ],
                    ],
                    'request_id' => 'req-eval-1',
                ], 422)
                ->push($this->fakeVerifyPayload('SOFT_REJECT', 0.4100, 'BORDERLINE_SCORE'), 200)
                ->push($this->fakeVerifyPayload('ACCEPT', 0.7650), 200),
        ]);

        // 1) Spoof 422
        $this->submit('check_in', '2026-12-14T08:01:00+07:00', 'req-eval-1', 'spoof_screen')
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'SPOOF_DETECTED');

        // 2) Soft reject 200
        $this->submit('check_in', '2026-12-14T08:02:00+07:00', 'req-eval-2', 'genuine_low_light')
            ->assertOk()
            ->assertJsonPath('decision', 'SOFT_REJECT');

        // 3) Retry Accept 200 (overwrites AttendanceEvent, appends EvaluationLog)
        $this->submit('check_in', '2026-12-14T08:03:00+07:00', 'req-eval-3', 'genuine')
            ->assertOk()
            ->assertJsonPath('decision', 'ACCEPT');

        $this->assertDatabaseCount('attendance_events', 1);
        $this->assertDatabaseCount('evaluation_logs', 3);

        $spoofLog = EvaluationLog::query()->where('request_id', 'req-eval-1')->firstOrFail();
        $this->assertSame('HARD_REJECT', $spoofLog->decision);
        $this->assertSame('SPOOF_DETECTED', $spoofLog->reason_code);
        $this->assertSame(422, $spoofLog->http_status);
        $this->assertEqualsWithDelta(0.1425, $spoofLog->fas_score, 1e-4);
        $this->assertEqualsWithDelta(0.6710, $spoofLog->cosine_similarity, 1e-4);
        $this->assertSame(35.3, $spoofLog->timing_ms_json['total']);

        // Verifikasi terekspor lengkap di CSV
        $exporter = app(EvaluationCsvExporter::class);
        $summary = $exporter->summarize();
        $this->assertSame(3, $summary['total']);
        $this->assertSame(1, $summary['hard_reject']);
        $this->assertSame(1, $summary['spoof_detected']);
    }

    public function test_evaluation_only_probe_mode_is_protected_and_supports_repeatable_samples_and_debug_crops(): void
    {
        Sanctum::actingAs($this->employee);

        // Saat EVALUATION_MODE_ENABLED=false -> wajib ditolak 403 FORBIDDEN
        $this->submit('check_in', '2026-12-19T22:30:00+07:00', 'req-probe-blocked', 'genuine', evaluationOnly: true)
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'FORBIDDEN');

        config()->set('services.evaluation.enabled', true);
        config()->set('services.evaluation.save_debug_crops', true);

        $tinyJpgB64 = base64_encode('fake-jpeg-bytes');
        Http::fake([
            'http://ai-service.test/internal/ai/verify' => Http::sequence()
                ->push($this->fakeVerifyPayload('ACCEPT', 0.8120, debugCrops: [
                    'fas_crop_base64' => $tinyJpgB64,
                    'aligned_face_base64' => $tinyJpgB64,
                ]), 200)
                ->push($this->fakeVerifyPayload('ACCEPT', 0.7950), 200)
                ->push([
                    'error_code' => 'SPOOF_DETECTED',
                    'message' => 'Spoof kertas terdeteksi MiniFASNet.',
                    'details' => [
                        'fas_score' => 0.0812,
                        'det_score' => 0.9010,
                        'cosine_similarity' => 0.7100,
                        'timing_ms' => ['decode' => 2.0, 'detect_align' => 15.0, 'fas' => 9.0, 'embed' => 0.1, 'total' => 26.1],
                        'debug_crops' => [
                            'fas_crop_base64' => $tinyJpgB64,
                            'aligned_face_base64' => $tinyJpgB64,
                        ],
                    ],
                ], 422),
        ]);

        // Sabtu malam 22:30 (di luar hari & jam kerja) tetap bisa ambil banyak sampel beruntun tanpa menyentuh attendance_events
        $res1 = $this->submit('check_in', '2026-12-19T22:30:00+07:00', 'req-probe-1', 'genuine', evaluationOnly: true)
            ->assertOk()
            ->assertJsonPath('event_id', 0)
            ->assertJsonPath('is_evaluation_probe', true)
            ->assertJsonPath('decision', 'ACCEPT');

        $logId1 = (int) $res1->json('evaluation_log_id');
        Storage::disk('local')->assertExists("evaluation_debug/{$logId1}/1_loose_precrop.jpg");
        Storage::disk('local')->assertExists("evaluation_debug/{$logId1}/2_fas_context_crop.jpg");
        Storage::disk('local')->assertExists("evaluation_debug/{$logId1}/3_aligned_112x112.jpg");

        // Sampel ACCEPT ke-2 beruntun tidak terblokir ALREADY_CHECKED_IN
        $this->submit('check_in', '2026-12-19T22:31:00+07:00', 'req-probe-2', 'genuine_glasses', evaluationOnly: true)
            ->assertOk()
            ->assertJsonPath('decision', 'ACCEPT');

        // Uji Passive MiniFASNet murni (liveness_verified=false + ada foto)
        $this->submit(
            'check_in',
            '2026-12-19T22:32:00+07:00',
            'req-probe-3',
            'spoof_photo',
            evaluationOnly: true,
            livenessVerified: false,
        )
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'SPOOF_DETECTED');

        // Uji kegagalan Active Liveness on-device tanpa foto pada Mode Probe Evaluasi
        $this->withHeaders(['X-Request-Id' => 'req-probe-4', 'X-Device-Id' => 'pixel-8'])
            ->post('/api/v1/attendance/submit', [
                'type' => 'check_in',
                'liveness_verified' => false,
                'evaluation_only' => true,
                'nonce' => $this->issueNonce(),
                'captured_at' => '2026-12-19T22:33:00+07:00',
                'test_label' => 'spoof_photo',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'LIVENESS_FAILED');

        $this->assertDatabaseCount('attendance_events', 0);
        $this->assertDatabaseCount('evaluation_logs', 4);
    }

    public function test_admin_override_syncs_evaluation_log_decision(): void
    {
        Sanctum::actingAs($this->employee);

        Http::fake([
            'http://ai-service.test/internal/ai/verify' => Http::response(
                $this->fakeVerifyPayload('SOFT_REJECT', 0.4300, 'BORDERLINE_SCORE'),
                200,
            ),
        ]);

        $this->submit('check_in', '2026-12-14T08:00:00+07:00', 'req-ovr-1', 'genuine_aging')
            ->assertOk();

        $event = AttendanceEvent::query()->firstOrFail();

        $this->actingAs($this->admin);
        Livewire::test(SoftRejectReviewQueue::class)
            ->call('openOverride', $event->id)
            ->set('overrideReason', 'Verifikasi manual foto bukti valid.')
            ->call('approveOverride')
            ->assertHasNoErrors();

        $this->assertDatabaseHas('evaluation_logs', [
            'attendance_event_id' => $event->id,
            'decision' => 'OVERRIDE_APPROVED',
        ]);
    }

    private function submit(
        string $type,
        string $capturedAt,
        string $requestId,
        string $testLabel,
        bool $evaluationOnly = false,
        bool $livenessVerified = true,
    ) {
        return $this->withHeaders([
            'X-Request-Id' => $requestId,
            'X-Device-Id' => 'pixel-8-eval',
        ])->post('/api/v1/attendance/submit', [
            'type' => $type,
            'photo' => UploadedFile::fake()->image('probe.jpg', 320, 400),
            'liveness_verified' => $livenessVerified,
            'evaluation_only' => $evaluationOnly,
            'nonce' => $this->issueNonce(),
            'captured_at' => $capturedAt,
            'test_label' => $testLabel,
        ]);
    }

    private function issueNonce(): string
    {
        return (string) $this->postJson('/api/v1/session/challenge', ['purpose' => 'attendance'])->json('nonce');
    }

    /**
     * @param  array<string, string>|null  $debugCrops
     * @return array<string, mixed>
     */
    private function fakeVerifyPayload(
        string $decision,
        float $cosine,
        ?string $reasonCode = null,
        ?array $debugCrops = null,
    ): array {
        $payload = [
            'decision' => $decision,
            'scores' => [
                'cosine_similarity' => $cosine,
                'fas_score' => 0.93,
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
                'name' => 'MiniFASNet',
                'version' => 'minifasnet_v2_onnx',
            ],
            'timing_ms' => [
                'decode' => 4.2,
                'detect_align' => 21.0,
                'fas' => 15.8,
                'embed' => 0.3,
                'total' => 41.3,
            ],
        ];

        if ($debugCrops !== null) {
            $payload['debug_crops'] = $debugCrops;
        }

        return $payload;
    }
}
