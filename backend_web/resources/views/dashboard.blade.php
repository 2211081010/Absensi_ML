@php
    use App\Enums\FaceStatus;
    use App\Enums\VerificationDecision;
    use App\Models\AttendanceEvent;
    use App\Models\AttendanceSetting;
    use App\Models\Holiday;
    use App\Models\User;
    use App\Services\AttendancePolicy;
    use App\Services\AttendanceReportService;
    use Carbon\CarbonImmutable;

    $authUser = auth()->user();
    $isAdmin = $authUser?->hasRole('admin') ?? false;

    $setting = AttendanceSetting::current();
    $todayImmutable = CarbonImmutable::now();
    $dayStatus = app(AttendancePolicy::class)->evaluateDay($todayImmutable, $setting);

    $reportService = app(AttendanceReportService::class);
    $todaySummary = $isAdmin
        ? $reportService->buildDailyReport($todayImmutable, $todayImmutable)['summary']
        : ['present' => 0, 'incomplete' => 0, 'absent' => 0, 'holiday' => 0, 'off_day' => 0, 'total' => 0];
    $verificationStats = $isAdmin
        ? $reportService->getVerificationStats(7)
        : ['total' => 0, 'accept' => 0, 'override_approved' => 0, 'soft_reject' => 0, 'reject' => 0, 'soft_reject_ratio' => 0.0];

    $employeeCounts = $isAdmin
        ? User::query()
            ->whereHas('roles', fn ($q) => $q->where('name', 'employee'))
            ->toBase()
            ->selectRaw(
                'COUNT(*) as total_count, '
                .'COALESCE(SUM(CASE WHEN face_status = ? THEN 1 ELSE 0 END), 0) as approved_count, '
                .'COALESCE(SUM(CASE WHEN face_status IN (?, ?) THEN 1 ELSE 0 END), 0) as pending_count, '
                .'COALESCE(SUM(CASE WHEN face_status = ? THEN 1 ELSE 0 END), 0) as disabled_count',
                [
                    FaceStatus::APPROVED->value,
                    FaceStatus::UNREGISTERED->value,
                    FaceStatus::REENROLL_REQUIRED->value,
                    FaceStatus::DISABLED->value,
                ],
            )
            ->first()
        : null;

    $totalEmployees = (int) ($employeeCounts->total_count ?? 0);
    $approvedFaces = (int) ($employeeCounts->approved_count ?? 0);
    $pendingFaces = (int) ($employeeCounts->pending_count ?? 0);
    $disabledFaces = (int) ($employeeCounts->disabled_count ?? 0);

    $reviewCounts = $isAdmin
        ? AttendanceEvent::query()
            ->toBase()
            ->where('decision', VerificationDecision::SOFT_REJECT->value)
            ->selectRaw(
                'COUNT(*) as pending_count, '
                .'COALESCE(SUM(CASE WHEN review_requested_at IS NOT NULL THEN 1 ELSE 0 END), 0) as requested_count'
            )
            ->first()
        : null;

    $pendingReviewCount = (int) ($reviewCounts->pending_count ?? 0);
    $requestedReviewCount = (int) ($reviewCounts->requested_count ?? 0);

    if ($isAdmin) {
        \Illuminate\Support\Facades\Cache::put(
            AttendanceReportService::SOFT_REJECT_BADGE_CACHE_KEY,
            $pendingReviewCount,
            15,
        );
    }

    $upcomingHolidays = $isAdmin
        ? Holiday::query()
            ->where('is_active', true)
            ->whereDate('date', '>=', $todayImmutable->toDateString())
            ->orderBy('date')
            ->limit(3)
            ->get()
        : collect();

    $dayNames = [1 => 'Sen', 2 => 'Sel', 3 => 'Rab', 4 => 'Kam', 5 => 'Jum', 6 => 'Sab', 7 => 'Min'];
    $activeWorkDayLabels = collect($setting->work_days ?? [1, 2, 3, 4, 5])
        ->map(fn ($d) => $dayNames[(int) $d] ?? (string) $d)
        ->implode(', ');
@endphp

<x-app-layout>
    <div class="space-y-6">
        <div class="flex flex-wrap items-start justify-between gap-4">
            <div class="space-y-1">
                <flux:heading size="xl">Dashboard Operasional</flux:heading>
                <flux:subheading>
                    Halo, <span class="font-medium text-zinc-900 dark:text-zinc-100">{{ $authUser?->name }}</span> &bull;
                    {{ $todayImmutable->locale('id')->translatedFormat('l, d F Y') }}
                </flux:subheading>
            </div>

            <div class="flex items-center gap-2">
                @if ($dayStatus['attendance_enabled'])
                    <flux:badge size="lg" variant="pill" color="green" icon="check-circle">
                        Hari Kerja Aktif
                    </flux:badge>
                @elseif ($dayStatus['reason_code'] === 'HOLIDAY')
                    <flux:badge size="lg" variant="pill" color="amber" icon="calendar-days">
                        Libur: {{ $dayStatus['holiday']?->name }}
                    </flux:badge>
                @else
                    <flux:badge size="lg" variant="pill" color="zinc" icon="clock">
                        Bukan Hari Kerja
                    </flux:badge>
                @endif
            </div>
        </div>

        @if ($isAdmin)
            <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
                <div class="rounded-xl border border-zinc-200 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                    <div class="flex items-center justify-between text-xs font-medium uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                        <span>Total Karyawan</span>
                        <flux:icon name="users" class="size-4 text-zinc-400 dark:text-zinc-500" />
                    </div>
                    <div class="mt-2 flex items-baseline gap-2">
                        <span class="text-2xl font-bold tabular-nums text-zinc-900 dark:text-white">{{ $totalEmployees }}</span>
                        <span class="text-xs text-zinc-500 dark:text-zinc-400">karyawan</span>
                    </div>
                    <div class="mt-2 text-xs text-emerald-700 dark:text-emerald-400">
                        {{ $approvedFaces }} wajah terverifikasi aktif
                    </div>
                </div>

                <div class="rounded-xl border border-zinc-200 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                    <div class="flex items-center justify-between text-xs font-medium uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                        <span>Status Biometrik</span>
                        <flux:icon name="identification" class="size-4 text-zinc-400 dark:text-zinc-500" />
                    </div>
                    <div class="mt-2 flex items-baseline gap-2">
                        <span class="text-2xl font-bold tabular-nums text-zinc-900 dark:text-white">{{ $pendingFaces }}</span>
                        <span class="text-xs text-zinc-500 dark:text-zinc-400">belum / re-enroll</span>
                    </div>
                    <div class="mt-2 text-xs text-zinc-500 dark:text-zinc-400">
                        {{ $disabledFaces }} akun wajah dinonaktifkan
                    </div>
                </div>

                <div class="rounded-xl border border-zinc-200 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                    <div class="flex items-center justify-between text-xs font-medium uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                        <span>Antrean Review</span>
                        <flux:icon name="shield-exclamation" class="size-4 text-amber-500" />
                    </div>
                    <div class="mt-2 flex items-baseline gap-2">
                        <span class="text-2xl font-bold tabular-nums text-zinc-900 dark:text-white">{{ $pendingReviewCount }}</span>
                        <span class="text-xs text-zinc-500 dark:text-zinc-400">SOFT_REJECT</span>
                    </div>
                    <div class="mt-2 text-xs text-amber-700 dark:text-amber-400">
                        {{ $requestedReviewCount }} diajukan untuk ditinjau
                    </div>
                </div>

                <div class="rounded-xl border border-zinc-200 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                    <div class="flex items-center justify-between text-xs font-medium uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                        <span>Jadwal Kerja</span>
                        <flux:icon name="clock" class="size-4 text-zinc-400 dark:text-zinc-500" />
                    </div>
                    <div class="mt-2 flex items-baseline gap-2">
                        <span class="text-2xl font-bold tabular-nums text-zinc-900 dark:text-white">
                            {{ substr((string) $setting->work_start_time, 0, 5) }}&ndash;{{ substr((string) $setting->work_end_time, 0, 5) }}
                        </span>
                    </div>
                    <div class="mt-2 text-xs text-zinc-500 dark:text-zinc-400">
                        Toleransi: {{ $setting->late_tolerance_minutes }}m masuk / {{ $setting->early_leave_tolerance_minutes }}m pulang
                    </div>
                </div>
            </div>

            <div class="rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900 space-y-4">
                <div class="flex flex-wrap items-center justify-between gap-3">
                    <div>
                        <flux:heading size="lg">Rekap Kehadiran Hari Ini</flux:heading>
                        <flux:subheading>Distribusi status kehadiran karyawan (subjek role employee) &amp; rasio keputusan verifikasi 7 hari terakhir.</flux:subheading>
                    </div>
                    <div class="flex items-center gap-2">
                        <flux:button size="sm" icon="chart-bar" :href="route('admin.reports')" wire:navigate>
                            Buka Laporan Lengkap
                        </flux:button>
                        <flux:button size="sm" variant="primary" icon="arrow-down-tray" :href="route('admin.evaluation-export')" wire:navigate>
                            Ekspor Evaluasi CSV
                        </flux:button>
                    </div>
                </div>

                <div class="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6">
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                        <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Present</div>
                        <div class="mt-1 text-xl font-bold tabular-nums text-emerald-700 dark:text-emerald-400">{{ $todaySummary['present'] }}</div>
                    </div>
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                        <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Incomplete</div>
                        <div class="mt-1 text-xl font-bold tabular-nums text-amber-700 dark:text-amber-400">{{ $todaySummary['incomplete'] }}</div>
                    </div>
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                        <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Absent</div>
                        <div class="mt-1 text-xl font-bold tabular-nums text-red-700 dark:text-red-400">{{ $todaySummary['absent'] }}</div>
                    </div>
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                        <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Holiday</div>
                        <div class="mt-1 text-xl font-bold tabular-nums text-blue-700 dark:text-blue-400">{{ $todaySummary['holiday'] }}</div>
                    </div>
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                        <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Off Day</div>
                        <div class="mt-1 text-xl font-bold tabular-nums text-zinc-700 dark:text-zinc-300">{{ $todaySummary['off_day'] }}</div>
                    </div>
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                        <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Rasio Soft Reject (7h)</div>
                        <div class="mt-1 text-xl font-bold tabular-nums text-amber-700 dark:text-amber-400">{{ number_format($verificationStats['soft_reject_ratio'], 1) }}%</div>
                        <div class="text-[11px] text-zinc-500 dark:text-zinc-400">{{ $verificationStats['soft_reject'] }}/{{ $verificationStats['total'] }} event</div>
                    </div>
                </div>
            </div>

            <div class="grid grid-cols-1 gap-6 lg:grid-cols-12">
                <div class="space-y-4 lg:col-span-7">
                    <div class="space-y-4 rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                        <div>
                            <flux:heading size="lg">Aksi Cepat Portal</flux:heading>
                            <flux:subheading>Akses langsung modul administrasi, laporan, dan peninjauan biometrik.</flux:subheading>
                        </div>

                        <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
                            <a href="{{ route('admin.users') }}" wire:navigate class="group flex items-start gap-3 rounded-xl border border-zinc-200 p-4 transition hover:border-zinc-300 hover:bg-zinc-50/80 dark:border-zinc-800 dark:hover:border-zinc-700 dark:hover:bg-zinc-800/60">
                                <div class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-zinc-100 text-zinc-700 transition group-hover:bg-zinc-900 group-hover:text-white dark:bg-zinc-800 dark:text-zinc-300 dark:group-hover:bg-white dark:group-hover:text-zinc-900">
                                    <flux:icon name="users" class="size-5" />
                                </div>
                                <div>
                                    <div class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Karyawan &amp; Akun</div>
                                    <div class="text-xs text-zinc-500 dark:text-zinc-400">Buat akun baru &amp; kelola role</div>
                                </div>
                            </a>

                            <a href="{{ route('admin.settings') }}" wire:navigate class="group flex items-start gap-3 rounded-xl border border-zinc-200 p-4 transition hover:border-zinc-300 hover:bg-zinc-50/80 dark:border-zinc-800 dark:hover:border-zinc-700 dark:hover:bg-zinc-800/60">
                                <div class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-zinc-100 text-zinc-700 transition group-hover:bg-zinc-900 group-hover:text-white dark:bg-zinc-800 dark:text-zinc-300 dark:group-hover:bg-white dark:group-hover:text-zinc-900">
                                    <flux:icon name="cog-6-tooth" class="size-5" />
                                </div>
                                <div>
                                    <div class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Jadwal &amp; Threshold</div>
                                    <div class="text-xs text-zinc-500 dark:text-zinc-400">Atur jam kerja &amp; skor CNN</div>
                                </div>
                            </a>

                            <a href="{{ route('admin.holidays') }}" wire:navigate class="group flex items-start gap-3 rounded-xl border border-zinc-200 p-4 transition hover:border-zinc-300 hover:bg-zinc-50/80 dark:border-zinc-800 dark:hover:border-zinc-700 dark:hover:bg-zinc-800/60">
                                <div class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-zinc-100 text-zinc-700 transition group-hover:bg-zinc-900 group-hover:text-white dark:bg-zinc-800 dark:text-zinc-300 dark:group-hover:bg-white dark:group-hover:text-zinc-900">
                                    <flux:icon name="calendar-days" class="size-5" />
                                </div>
                                <div>
                                    <div class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Hari Libur</div>
                                    <div class="text-xs text-zinc-500 dark:text-zinc-400">Kelola libur nasional &amp; custom</div>
                                </div>
                            </a>

                            <a href="{{ route('admin.face-audit') }}" wire:navigate class="group flex items-start gap-3 rounded-xl border border-zinc-200 p-4 transition hover:border-zinc-300 hover:bg-zinc-50/80 dark:border-zinc-800 dark:hover:border-zinc-700 dark:hover:bg-zinc-800/60">
                                <div class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-zinc-100 text-zinc-700 transition group-hover:bg-zinc-900 group-hover:text-white dark:bg-zinc-800 dark:text-zinc-300 dark:group-hover:bg-white dark:group-hover:text-zinc-900">
                                    <flux:icon name="identification" class="size-5" />
                                </div>
                                <div>
                                    <div class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Audit Wajah</div>
                                    <div class="text-xs text-zinc-500 dark:text-zinc-400">Riwayat template &amp; rollback</div>
                                </div>
                            </a>

                            <a href="{{ route('admin.soft-reject-queue') }}" wire:navigate class="group flex items-start gap-3 rounded-xl border border-amber-200 bg-amber-50/40 p-4 transition hover:border-amber-300 hover:bg-amber-50/80 dark:border-amber-900/60 dark:bg-amber-950/20 dark:hover:border-amber-800 dark:hover:bg-amber-950/40 sm:col-span-2">
                                <div class="flex size-9 shrink-0 items-center justify-center rounded-lg bg-amber-100 text-amber-800 transition group-hover:bg-amber-600 group-hover:text-white dark:bg-amber-900/50 dark:text-amber-300">
                                    <flux:icon name="shield-exclamation" class="size-5" />
                                </div>
                                <div class="flex-1">
                                    <div class="flex items-center justify-between">
                                        <span class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Antrean Review SOFT_REJECT</span>
                                        @if ($pendingReviewCount > 0)
                                            <flux:badge size="sm" variant="pill" color="amber">{{ $pendingReviewCount }} Menunggu</flux:badge>
                                        @endif
                                    </div>
                                    <div class="text-xs text-zinc-600 dark:text-zinc-400">Tinjau bukti foto, BBox SCRFD, serta lakukan override atau saran re-enroll.</div>
                                </div>
                            </a>
                        </div>
                    </div>
                </div>

                <div class="space-y-4 lg:col-span-5">
                    <div class="space-y-4 rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                        <div class="flex items-center justify-between">
                            <flux:heading size="lg">Policy Biometrik Aktif</flux:heading>
                            <flux:link :href="route('admin.settings')" wire:navigate class="text-xs">Ubah</flux:link>
                        </div>

                        <dl class="divide-y divide-zinc-100 text-sm dark:divide-zinc-800">
                            <div class="flex items-center justify-between py-2">
                                <dt class="text-zinc-600 dark:text-zinc-400">Hari Kerja</dt>
                                <dd class="font-medium text-zinc-900 dark:text-zinc-100">{{ $activeWorkDayLabels }}</dd>
                            </div>
                            <div class="flex items-center justify-between py-2">
                                <dt class="text-zinc-600 dark:text-zinc-400">Window Absensi</dt>
                                <dd class="font-mono text-xs tabular-nums text-zinc-900 dark:text-zinc-100">
                                    {{ substr((string) $setting->check_in_open_time, 0, 5) }} &ndash; {{ substr((string) $setting->check_out_close_time, 0, 5) }}
                                </dd>
                            </div>
                            <div class="flex items-center justify-between py-2">
                                <dt class="text-zinc-600 dark:text-zinc-400">Threshold Accept (ArcFace)</dt>
                                <dd class="font-mono text-xs font-semibold tabular-nums text-emerald-700 dark:text-emerald-400">&ge; {{ number_format((float) $setting->threshold_accept, 2) }}</dd>
                            </div>
                            <div class="flex items-center justify-between py-2">
                                <dt class="text-zinc-600 dark:text-zinc-400">Threshold Soft Reject</dt>
                                <dd class="font-mono text-xs font-semibold tabular-nums text-amber-700 dark:text-amber-400">
                                    {{ number_format((float) $setting->threshold_soft_reject, 2) }} &ndash; {{ number_format((float) $setting->threshold_accept, 2) }}
                                </dd>
                            </div>
                            <div class="flex items-center justify-between py-2">
                                <dt class="text-zinc-600 dark:text-zinc-400">Threshold FAS (MiniFASNet)</dt>
                                <dd class="font-mono text-xs font-semibold tabular-nums text-zinc-900 dark:text-zinc-100">&ge; {{ number_format((float) $setting->threshold_fas, 2) }}</dd>
                            </div>
                            <div class="flex items-center justify-between py-2">
                                <dt class="text-zinc-600 dark:text-zinc-400">Min Det Score (SCRFD)</dt>
                                <dd class="font-mono text-xs font-semibold tabular-nums text-zinc-900 dark:text-zinc-100">&ge; {{ number_format((float) $setting->min_det_score, 2) }}</dd>
                            </div>
                        </dl>
                    </div>

                    <div class="space-y-3 rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                        <div class="flex items-center justify-between">
                            <flux:heading size="lg">Hari Libur Terdekat</flux:heading>
                            <flux:link :href="route('admin.holidays')" wire:navigate class="text-xs">Kelola</flux:link>
                        </div>

                        @forelse ($upcomingHolidays as $holiday)
                            <div class="flex items-center justify-between rounded-lg border border-zinc-100 bg-zinc-50 px-3 py-2 text-sm dark:border-zinc-800 dark:bg-zinc-950/60">
                                <div>
                                    <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $holiday->name }}</div>
                                    <div class="text-xs text-zinc-500 dark:text-zinc-400">{{ $holiday->date->locale('id')->translatedFormat('l, d M Y') }}</div>
                                </div>
                                <flux:badge size="sm" variant="pill">{{ $holiday->type->value }}</flux:badge>
                            </div>
                        @empty
                            <p class="text-xs text-zinc-500 dark:text-zinc-400">Belum ada jadwal hari libur aktif mendatang.</p>
                        @endforelse
                    </div>
                </div>
            </div>
        @else
            <div class="space-y-4 rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                <flux:heading size="lg">Informasi Akun</flux:heading>
                <p class="text-sm text-zinc-600 dark:text-zinc-400">
                    Absensi harian (<em>check-in</em> &amp; <em>check-out</em>) dilakukan melalui aplikasi Mobile dengan verifikasi liveness dan pengenalan wajah.
                </p>
                <div class="flex flex-wrap items-center gap-3 text-xs text-zinc-600 dark:text-zinc-400">
                    <span>Status wajah Anda:</span>
                    <flux:badge size="sm" variant="pill" color="{{ $authUser?->face_status === FaceStatus::APPROVED ? 'green' : 'amber' }}">
                        {{ $authUser?->face_status?->value ?? '-' }}
                    </flux:badge>
                </div>
                <div>
                    <flux:button variant="primary" size="sm" :href="route('profile')" wire:navigate>
                        Kelola Profil Akun
                    </flux:button>
                </div>
            </div>
        @endif
    </div>
</x-app-layout>
