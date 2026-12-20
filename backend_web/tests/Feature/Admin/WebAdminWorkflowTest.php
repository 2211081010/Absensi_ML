<?php

namespace Tests\Feature\Admin;

use App\Enums\AttendanceStatus;
use App\Enums\AttendanceType;
use App\Enums\AuditAction;
use App\Enums\EnrollMode;
use App\Enums\FaceStatus;
use App\Enums\VerificationDecision;
use App\Livewire\Admin\AttendanceSettings;
use App\Livewire\Admin\FaceAuditHistory;
use App\Livewire\Admin\Holidays;
use App\Livewire\Admin\SoftRejectReviewQueue;
use App\Livewire\Admin\Users;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\FaceTemplate;
use App\Models\FaceTemplateSample;
use App\Models\Holiday;
use App\Models\User;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Livewire\Livewire;
use Tests\TestCase;

class WebAdminWorkflowTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $employee;

    protected function setUp(): void
    {
        parent::setUp();

        Storage::fake('local');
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

        $this->admin = User::factory()->create(['name' => 'Admin Utama']);
        $this->admin->assignRole('admin');

        $this->employee = User::factory()->create([
            'name' => 'Karyawan Satu',
            'employee_number' => 'EMP-401',
            'face_status' => FaceStatus::UNREGISTERED,
        ]);
        $this->employee->assignRole('employee');
    }

    public function test_admin_can_crud_users_and_cannot_delete_self(): void
    {
        $this->actingAs($this->admin);

        Livewire::test(Users::class)
            ->call('openCreate')
            ->set('employee_number', 'EMP-402')
            ->set('name', 'Karyawan Baru')
            ->set('email', 'baru@absensi.local')
            ->set('role', 'employee')
            ->set('password', 'secret123')
            ->call('save')
            ->assertHasNoErrors();

        $created = User::query()->where('email', 'baru@absensi.local')->first();
        $this->assertNotNull($created);
        $this->assertTrue($created->hasRole('employee'));
        $this->assertSame(FaceStatus::UNREGISTERED, $created->face_status);

        // Tidak boleh menghapus akun yang sedang login
        Livewire::test(Users::class)
            ->call('deleteUser', $this->admin->id);
        $this->assertNotNull($this->admin->fresh());

        // Hapus user lain berhasil
        Livewire::test(Users::class)
            ->call('confirmDelete', $created->id)
            ->call('deleteConfirmed');
        $this->assertNull($created->fresh());
    }

    public function test_admin_can_update_attendance_settings_and_validates_threshold_order(): void
    {
        $this->actingAs($this->admin);

        Livewire::test(AttendanceSettings::class)
            ->set('threshold_accept', 0.40)
            ->set('threshold_soft_reject', 0.45)
            ->call('save')
            ->assertHasErrors('threshold_soft_reject');

        Livewire::test(AttendanceSettings::class)
            ->set('work_start_time', '08:30')
            ->set('late_tolerance_minutes', 15)
            ->set('threshold_accept', 0.55)
            ->set('threshold_soft_reject', 0.35)
            ->call('save')
            ->assertHasNoErrors();

        $setting = AttendanceSetting::current();
        $this->assertSame('08:30:00', $setting->work_start_time);
        $this->assertSame(15, $setting->late_tolerance_minutes);
        $this->assertSame(0.55, $setting->threshold_accept);
        $this->assertDatabaseHas('audit_logs', [
            'actor_id' => $this->admin->id,
            'action' => AuditAction::SETTINGS_UPDATED->value,
        ]);
    }

    public function test_admin_can_manage_holidays(): void
    {
        $this->actingAs($this->admin);

        Livewire::test(Holidays::class)
            ->call('openCreate')
            ->set('date', '2026-12-25')
            ->set('name', 'Hari Natal')
            ->set('type', 'national')
            ->call('save')
            ->assertHasNoErrors();

        $holiday = Holiday::query()->whereDate('date', '2026-12-25')->first();
        $this->assertNotNull($holiday);
        $this->assertTrue($holiday->is_active);

        Livewire::test(Holidays::class)
            ->call('toggleActive', $holiday->id);
        $this->assertFalse($holiday->fresh()->is_active);

        Livewire::test(Holidays::class)
            ->call('confirmDelete', $holiday->id)
            ->call('deleteConfirmed');
        $this->assertNull($holiday->fresh());
    }

    public function test_admin_can_rollback_face_template_and_disable_face(): void
    {
        $this->actingAs($this->admin);

        $tplOld = FaceTemplate::query()->create([
            'user_id' => $this->employee->id,
            'model_version' => 'buffalo_l',
            'embedding_dim' => 512,
            'centroid_vector' => base64_encode(str_repeat("\x00\x00\x80\x3f", 512)),
            'l2_normalized' => true,
            'enroll_mode' => EnrollMode::INITIAL,
            'enroll_count' => 3,
            'is_active' => false,
        ]);

        $tplNew = FaceTemplate::query()->create([
            'user_id' => $this->employee->id,
            'model_version' => 'buffalo_l',
            'embedding_dim' => 512,
            'centroid_vector' => base64_encode(str_repeat("\x00\x00\x80\x3f", 512)),
            'l2_normalized' => true,
            'enroll_mode' => EnrollMode::RE_ENROLL,
            'enroll_count' => 3,
            'is_active' => true,
        ]);

        $this->employee->update([
            'face_status' => FaceStatus::APPROVED,
            'active_template_id' => $tplNew->id,
        ]);

        Livewire::test(FaceAuditHistory::class)
            ->call('rollbackTemplate', $tplOld->id);

        $this->assertTrue($tplOld->fresh()->is_active);
        $this->assertFalse($tplNew->fresh()->is_active);
        $this->assertSame($tplOld->id, $this->employee->fresh()->active_template_id);
        $this->assertDatabaseHas('audit_logs', [
            'actor_id' => $this->admin->id,
            'target_user_id' => $this->employee->id,
            'action' => AuditAction::TEMPLATE_ROLLBACK->value,
        ]);

        Livewire::test(FaceAuditHistory::class)
            ->call('setFaceStatus', $this->employee->id, 'disabled');

        $this->assertSame(FaceStatus::DISABLED, $this->employee->fresh()->face_status);
        $this->assertDatabaseHas('audit_logs', [
            'target_user_id' => $this->employee->id,
            'action' => AuditAction::FACE_DISABLED->value,
        ]);
    }

    public function test_admin_can_override_soft_reject_with_reason_and_access_private_media(): void
    {
        $photoPath = UploadedFile::fake()->image('evidence.jpg', 320, 400)->store('attendances/1', 'local');
        $samplePath = UploadedFile::fake()->image('sample.jpg', 320, 400)->store('enrollments/1', 'local');

        $tpl = FaceTemplate::query()->create([
            'user_id' => $this->employee->id,
            'model_version' => 'buffalo_l',
            'embedding_dim' => 512,
            'centroid_vector' => base64_encode(str_repeat("\x00\x00\x80\x3f", 512)),
            'l2_normalized' => true,
            'enroll_mode' => EnrollMode::INITIAL,
            'enroll_count' => 3,
            'is_active' => true,
        ]);

        $sample = FaceTemplateSample::query()->create([
            'template_id' => $tpl->id,
            'sample_photo_path' => $samplePath,
            'det_score' => 0.90,
            'fas_score' => 0.92,
            'bbox_json' => [10, 10, 100, 120],
            'landmarks_json' => [[30, 40]],
            'created_at' => now(),
        ]);

        $event = AttendanceEvent::query()->create([
            'user_id' => $this->employee->id,
            'template_id' => $tpl->id,
            'model_version' => 'buffalo_l',
            'fas_model_version' => 'minifasnet_v2_onnx',
            'request_id' => 'req-override-1',
            'nonce' => 'nonce-override-1',
            'date' => '2026-12-14',
            'type' => AttendanceType::CHECK_IN,
            'captured_at' => '2026-12-14 08:20:00',
            'cosine_similarity' => 0.41,
            'fas_score' => 0.91,
            'det_score' => 0.88,
            'decision' => VerificationDecision::SOFT_REJECT,
            'photo_path' => $photoPath,
        ]);

        // Employee tidak boleh akses media privat
        $this->actingAs($this->employee)->get("/admin/media/attendance/{$event->id}")->assertForbidden();
        $this->actingAs($this->employee)->get("/admin/media/sample/{$sample->id}")->assertForbidden();

        // Admin dapat akses media privat
        $this->actingAs($this->admin)->get("/admin/media/attendance/{$event->id}")->assertOk();
        $this->actingAs($this->admin)->get("/admin/media/sample/{$sample->id}")->assertOk();

        // Override wajib alasan minimal 5 karakter
        Livewire::test(SoftRejectReviewQueue::class)
            ->call('openOverride', $event->id)
            ->set('overrideReason', 'ok')
            ->call('approveOverride')
            ->assertHasErrors('overrideReason');

        Livewire::test(SoftRejectReviewQueue::class)
            ->call('openOverride', $event->id)
            ->set('overrideReason', 'Wajah terverifikasi secara visual oleh Admin.')
            ->call('approveOverride')
            ->assertHasNoErrors();

        $event->refresh();
        $this->assertSame(VerificationDecision::OVERRIDE_APPROVED, $event->decision);
        $this->assertSame(AttendanceStatus::LATE, $event->attendance_status);
        $this->assertSame($this->admin->id, $event->override_by);
        $this->assertDatabaseHas('audit_logs', [
            'actor_id' => $this->admin->id,
            'target_user_id' => $this->employee->id,
            'action' => AuditAction::OVERRIDE_APPROVED->value,
        ]);
    }
}
