<?php

namespace Tests\Feature\Admin;

use App\Enums\AttendanceType;
use App\Enums\EnrollMode;
use App\Enums\FaceStatus;
use App\Enums\HolidayType;
use App\Enums\VerificationDecision;
use App\Livewire\Admin\EvaluationExport;
use App\Livewire\Admin\FaceAuditHistory;
use App\Livewire\Admin\Holidays;
use App\Livewire\Admin\Reports;
use App\Livewire\Admin\SoftRejectReviewQueue;
use App\Livewire\Admin\Users;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\EvaluationLog;
use App\Models\FaceTemplate;
use App\Models\Holiday;
use App\Models\User;
use Carbon\CarbonImmutable;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Livewire\Livewire;
use Tests\TestCase;

class TablePaginationTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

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

        $this->admin = User::factory()->create(['name' => 'Admin Paginasi']);
        $this->admin->assignRole('admin');
    }

    public function test_users_pagination_shows_footer_on_single_page_and_hides_on_empty_result(): void
    {
        $this->actingAs($this->admin);

        // 1 user (admin saja) -> footer tetap tampil (info total & dropdown perPage)
        Livewire::test(Users::class)
            ->assertSet('perPage', 10)
            ->assertSeeHtml('data-table-pagination')
            ->assertSee('Hal. 1 dari 1')
            ->assertSee('Per halaman')
            // Filter tanpa hasil -> footer disembunyikan, empty state tampil
            ->set('search', 'tidak-akan-ditemukan-xyz')
            ->assertDontSeeHtml('data-table-pagination')
            ->assertSee('Tidak ada data karyawan yang sesuai');
    }

    public function test_users_pagination_recalculates_page_on_per_page_change_and_sanitizes_invalid_values(): void
    {
        $this->actingAs($this->admin);

        // Total 36 user (1 admin + 35 employee)
        User::factory()->count(35)->create()->each(fn (User $u) => $u->assignRole('employee'));

        // Uji sanitasi query string ilegal (angka di luar whitelist & non-numerik)
        Livewire::withQueryParams(['per_page' => '99999'])
            ->test(Users::class)
            ->assertSet('perPage', 10);

        Livewire::withQueryParams(['per_page' => 'abc'])
            ->test(Users::class)
            ->assertSet('perPage', 10);

        // Pindah ke halaman 4 (item #31-#36 dengan perPage=10)
        // Ganti perPage ke 25 -> item #31 berada di halaman 2 (item #26-#36)
        // Ganti perPage kembali ke 10 -> item #26 berada di halaman 3 (item #21-#30)
        Livewire::test(Users::class)
            ->call('gotoPage', 4)
            ->assertSet('paginators.page', 4)
            ->assertSeeHtml('aria-current="page"')
            ->assertSee('Hal. 4 / 4')
            ->set('perPage', 25)
            ->assertSet('perPage', 25)
            ->assertSet('paginators.page', 2)
            ->assertSee('Hal. 2 / 2')
            ->set('perPage', 10)
            ->assertSet('perPage', 10)
            ->assertSet('paginators.page', 3)
            ->assertSee('Hal. 3 / 4');
    }

    public function test_users_pagination_renders_compact_ellipsis_window_for_many_pages(): void
    {
        $this->actingAs($this->admin);

        // Total 120 user -> 12 halaman pada perPage=10
        User::factory()->count(119)->create()->each(fn (User $u) => $u->assignRole('employee'));

        Livewire::test(Users::class)
            ->call('gotoPage', 6)
            ->assertSeeHtml('aria-label="Navigasi halaman tabel"')
            ->assertSeeHtml('aria-label="Halaman 6, halaman saat ini"')
            ->assertSeeHtml('aria-label="Ke halaman 1"')
            ->assertSeeHtml('aria-label="Ke halaman 5"')
            ->assertSeeHtml('aria-label="Ke halaman 7"')
            ->assertSeeHtml('aria-label="Ke halaman 12"')
            ->assertDontSeeHtml('aria-label="Ke halaman 4"')
            ->assertDontSeeHtml('aria-label="Ke halaman 8"')
            ->assertSeeHtml('&hellip;');
    }

    public function test_users_pagination_clamps_out_of_range_page_and_after_deleting_last_row(): void
    {
        $this->actingAs($this->admin);

        // Total 11 user (admin + 10 employee) -> halaman 2 berisi 1 user
        $employees = User::factory()->count(10)->create();
        $employees->each(fn (User $u) => $u->assignRole('employee'));

        // URL ?page=99 otomatis di-clamp ke halaman 2 (tidak tampil kosong)
        Livewire::withQueryParams(['page' => '99'])
            ->test(Users::class)
            ->assertSet('paginators.page', 2)
            ->assertDontSee('Tidak ada data karyawan yang sesuai');

        // Hapus 1 employee saat berada di halaman 2 -> tersisa 10 user -> otomatis mundur ke halaman 1
        Livewire::test(Users::class)
            ->call('gotoPage', 2)
            ->assertSet('paginators.page', 2)
            ->call('confirmDelete', $employees->first()->id)
            ->call('deleteConfirmed')
            ->assertSet('paginators.page', 1)
            ->assertDontSee('Tidak ada data karyawan yang sesuai');
    }

    public function test_holidays_pagination_clamps_after_delete_and_supports_per_page(): void
    {
        $this->actingAs($this->admin);

        $baseDate = CarbonImmutable::parse('2026-01-01');
        $holidays = collect();
        for ($i = 0; $i < 11; $i++) {
            $holidays->push(Holiday::query()->create([
                'date' => $baseDate->addDays($i)->toDateString(),
                'name' => "Libur Uji {$i}",
                'type' => HolidayType::NATIONAL,
                'is_active' => true,
                'created_by' => $this->admin->id,
            ]));
        }

        // Halaman 2 berisi 1 item (tanggal paling awal karena orderByDesc('date'))
        Livewire::test(Holidays::class)
            ->assertSet('perPage', 10)
            ->call('gotoPage', 2)
            ->assertSet('paginators.page', 2)
            ->assertSee('Libur Uji 0')
            ->call('confirmDelete', $holidays->first()->id)
            ->call('deleteConfirmed')
            ->assertSet('paginators.page', 1)
            ->assertDontSee('Belum ada hari libur terdaftar');
    }

    public function test_face_audit_history_pagination_and_filter_reset(): void
    {
        $this->actingAs($this->admin);

        $employee = User::factory()->create(['name' => 'Pegawai Audit']);
        $employee->assignRole('employee');
        $centroid = base64_encode(str_repeat("\x00\x00\x80\x3f", 512));

        for ($i = 1; $i <= 12; $i++) {
            FaceTemplate::query()->create([
                'user_id' => $employee->id,
                'model_version' => 'buffalo_l',
                'embedding_dim' => 512,
                'centroid_vector' => $centroid,
                'l2_normalized' => true,
                'enroll_mode' => $i === 1 ? EnrollMode::INITIAL : EnrollMode::RE_ENROLL,
                'enroll_count' => 3,
                'is_active' => $i === 12,
            ]);
        }

        Livewire::test(FaceAuditHistory::class)
            ->assertSet('perPage', 10)
            ->assertSee('Hal. 1 / 2')
            ->call('gotoPage', 2)
            ->assertSet('paginators.page', 2)
            ->set('modeFilter', 'INITIAL')
            ->assertSet('paginators.page', 1)
            ->assertSee('Hal. 1 dari 1');
    }

    public function test_soft_reject_queue_clamps_page_after_overriding_last_row_on_last_page(): void
    {
        $this->actingAs($this->admin);

        $employee = User::factory()->create(['name' => 'Pegawai Review', 'face_status' => FaceStatus::APPROVED]);
        $employee->assignRole('employee');

        $baseDate = CarbonImmutable::parse('2026-11-01');
        $events = collect();
        for ($i = 0; $i < 11; $i++) {
            $dateStr = $baseDate->addDays($i)->toDateString();
            $events->push(AttendanceEvent::query()->create([
                'user_id' => $employee->id,
                'model_version' => 'buffalo_l',
                'fas_model_version' => 'minifasnet_v2_onnx',
                'request_id' => "req-sr-{$i}",
                'nonce' => "nonce-sr-{$i}",
                'date' => $dateStr,
                'type' => AttendanceType::CHECK_IN,
                'captured_at' => "{$dateStr} 08:05:00",
                'cosine_similarity' => 0.42,
                'fas_score' => 0.90,
                'det_score' => 0.88,
                'decision' => VerificationDecision::SOFT_REJECT,
            ]));
        }

        // Halaman 2 memuat 1 antrean; setelah di-override, tersisa 10 -> clamp ke halaman 1
        Livewire::test(SoftRejectReviewQueue::class)
            ->assertSet('perPage', 10)
            ->call('gotoPage', 2)
            ->assertSet('paginators.page', 2)
            ->call('openOverride', $events->first()->id)
            ->set('overrideReason', 'Verifikasi visual wajah cocok oleh Admin.')
            ->call('approveOverride')
            ->assertHasNoErrors()
            ->assertSet('paginators.page', 1)
            ->assertDontSee('Tidak ada antrean SOFT_REJECT saat ini');
    }

    public function test_reports_collection_pagination_uses_default_25_clamps_page_and_preserves_item_on_per_page_change(): void
    {
        $this->actingAs($this->admin);

        // 3 employee x 10 hari = 30 baris rekap -> 2 halaman pada default perPage=25
        User::factory()->count(3)->create()->each(fn (User $u) => $u->assignRole('employee'));

        Livewire::test(Reports::class)
            ->assertSet('perPage', 25)
            ->set('dateFrom', '2026-12-01')
            ->set('dateTo', '2026-12-10')
            ->assertSee('Hal. 1 / 2')
            ->call('gotoPage', 99)
            ->assertSet('paginators.page', 2)
            ->assertSee('Hal. 2 / 2')
            // Dari halaman 2 (item #26-#30, perPage=25) pindah ke perPage=10 -> item #26 ada di halaman 3
            ->set('perPage', 10)
            ->assertSet('paginators.page', 3)
            ->assertSee('Hal. 3 / 3')
            ->assertDontSee('/livewire/update');
    }

    public function test_evaluation_export_uses_default_25_and_clamps_after_single_delete_on_last_page(): void
    {
        config()->set('services.evaluation.enabled', true);
        $this->actingAs($this->admin);

        $employee = User::factory()->create(['name' => 'Subjek Evaluasi']);
        $employee->assignRole('employee');

        $logs = collect();
        for ($i = 1; $i <= 26; $i++) {
            $logs->push(EvaluationLog::query()->create([
                'user_id' => $employee->id,
                'model_version' => 'buffalo_l',
                'fas_model_version' => 'minifasnet_v2_onnx',
                'request_id' => "req-eval-pag-{$i}",
                'nonce' => "nonce-eval-pag-{$i}",
                'device_id' => 'dev-pag-01',
                'date' => '2026-12-14',
                'type' => AttendanceType::CHECK_IN,
                'captured_at' => '2026-12-14 08:00:00',
                'is_evaluation_probe' => true,
                'active_liveness_passed' => true,
                'http_status' => 200,
                'decision' => 'ACCEPT',
                'test_label' => 'genuine',
            ]));
        }

        // Default 25/hal -> 26 log = 2 halaman (halaman 2 hanya berisi log #1 karena orderBy id desc)
        Livewire::test(EvaluationExport::class)
            ->assertSet('perPage', 25)
            ->assertSee('Hal. 1 / 2')
            ->call('gotoPage', 2)
            ->assertSet('paginators.page', 2)
            ->call('openSingleDeleteModal', $logs->first()->id)
            ->set('deleteConfirmText', 'HAPUS')
            ->call('deleteEvaluationData')
            ->assertHasNoErrors()
            ->assertSet('paginators.page', 1)
            ->assertSee('Hal. 1 dari 1')
            ->assertDontSee('Belum ada data evaluasi yang sesuai');
    }
}
