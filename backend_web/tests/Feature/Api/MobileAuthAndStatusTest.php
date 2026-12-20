<?php

namespace Tests\Feature\Api;

use App\Enums\AttendanceStatus;
use App\Enums\AttendanceType;
use App\Enums\FaceStatus;
use App\Enums\HolidayType;
use App\Enums\VerificationDecision;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\Holiday;
use App\Models\User;
use Carbon\CarbonImmutable;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class MobileAuthAndStatusTest extends TestCase
{
    use RefreshDatabase;

    private User $employee;

    protected function setUp(): void
    {
        parent::setUp();

        Cache::flush();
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

        $this->employee = User::factory()->create([
            'employee_number' => 'EMP-001',
            'email' => 'karyawan@absensi.local',
            'face_status' => FaceStatus::APPROVED,
        ]);
        $this->employee->assignRole('employee');
    }

    protected function tearDown(): void
    {
        CarbonImmutable::setTestNow();
        parent::tearDown();
    }

    public function test_mobile_user_can_login_with_email_or_employee_number_and_logout(): void
    {
        $resEmail = $this->postJson('/api/v1/auth/login', [
            'login' => 'karyawan@absensi.local',
            'password' => 'password',
            'device_id' => 'android-pixel-01',
        ]);

        $resEmail->assertOk()
            ->assertJsonStructure(['token', 'token_type', 'user'])
            ->assertJsonPath('user.employee_number', 'EMP-001');

        $resNik = $this->postJson('/api/v1/auth/login', [
            'login' => 'EMP-001',
            'password' => 'password',
        ]);

        $resNik->assertOk();
        $token = (string) $resNik->json('token');

        $this->postJson('/api/v1/auth/login', [
            'login' => 'EMP-001',
            'password' => 'wrong-password',
        ])->assertStatus(401)->assertJsonPath('error_code', 'UNAUTHENTICATED');

        $this->withToken($token)
            ->postJson('/api/v1/auth/logout')
            ->assertOk()
            ->assertJsonPath('message', 'Logout berhasil.');

        $this->assertDatabaseCount('personal_access_tokens', 1);
    }

    public function test_me_status_reflects_working_day_holiday_off_day_and_check_in_out_flags(): void
    {
        Sanctum::actingAs($this->employee);

        // Senin 08:00 (hari kerja aktif)
        CarbonImmutable::setTestNow(CarbonImmutable::parse('2026-12-14 08:00:00', config('app.timezone')));

        $this->getJson('/api/v1/me/status')
            ->assertOk()
            ->assertJsonPath('is_working_day', true)
            ->assertJsonPath('attendance_enabled', true)
            ->assertJsonPath('can_check_in', true)
            ->assertJsonPath('can_check_out', false);

        // Setelah check_in sah, can_check_in=false dan can_check_out=true
        AttendanceEvent::query()->create([
            'user_id' => $this->employee->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-status-01',
            'nonce' => 'nonce-status-01',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:00:00',
            'decision' => VerificationDecision::ACCEPT,
            'attendance_status' => AttendanceStatus::ON_TIME,
        ]);

        $this->getJson('/api/v1/me/status')
            ->assertOk()
            ->assertJsonPath('can_check_in', false)
            ->assertJsonPath('can_check_out', true);

        // Hari libur aktif -> attendance_enabled=false & HOLIDAY
        Holiday::query()->create([
            'date' => '2026-12-14',
            'name' => 'Hari Libur Uji',
            'type' => HolidayType::NATIONAL,
            'is_active' => true,
        ]);

        $this->getJson('/api/v1/me/status')
            ->assertOk()
            ->assertJsonPath('attendance_enabled', false)
            ->assertJsonPath('disabled_reason_code', 'HOLIDAY')
            ->assertJsonPath('holiday.name', 'Hari Libur Uji');

        // Sabtu -> NON_WORKING_DAY
        CarbonImmutable::setTestNow(CarbonImmutable::parse('2026-12-19 08:00:00', config('app.timezone')));

        $this->getJson('/api/v1/me/status')
            ->assertOk()
            ->assertJsonPath('is_working_day', false)
            ->assertJsonPath('attendance_enabled', false)
            ->assertJsonPath('disabled_reason_code', 'NON_WORKING_DAY');
    }

    public function test_session_challenge_issues_nonce_and_liveness_instructions(): void
    {
        Sanctum::actingAs($this->employee);

        $response = $this->postJson('/api/v1/session/challenge', [
            'purpose' => 'attendance',
        ]);

        $response->assertOk()
            ->assertJsonStructure(['nonce', 'purpose', 'expires_at', 'challenges'])
            ->assertJsonPath('purpose', 'attendance');

        $nonce = (string) $response->json('nonce');
        $challenges = $response->json('challenges');

        $this->assertContains($challenges[0], ['TURN_LEFT', 'TURN_RIGHT']);
        $this->assertSame('BLINK', $challenges[1]);
        $this->assertNotNull(Cache::get("challenge_nonce:{$this->employee->id}:{$nonce}"));
    }
}
