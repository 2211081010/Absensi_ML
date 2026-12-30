<div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <flux:heading size="xl">Laporan Kehadiran Harian</flux:heading>
            <flux:subheading>Rekap status kehadiran karyawan (present, incomplete, absent, holiday, off_day) pada periode {{ $rangeFrom }} &ndash; {{ $rangeTo }}.</flux:subheading>
        </div>

        <div class="flex flex-wrap items-center gap-2">
            <flux:button size="sm" variant="ghost" wire:click="setPreset('today')">Hari Ini</flux:button>
            <flux:button size="sm" variant="ghost" wire:click="setPreset('7d')">7 Hari</flux:button>
            <flux:button size="sm" variant="ghost" wire:click="setPreset('month')">Bulan Ini</flux:button>
            <flux:button variant="primary" icon="arrow-down-tray" wire:click="exportCsv" wire:loading.attr="disabled">
                Unduh CSV Laporan
            </flux:button>
        </div>
    </div>

    @if ($rangeClamped)
        <flux:callout variant="warning" icon="information-circle" heading="Rentang tanggal dibatasi maksimal 31 hari per tampilan agar pemuatan tetap cepat." />
    @endif

    <div class="grid grid-cols-2 gap-3 lg:grid-cols-5">
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Present (Lengkap)</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-emerald-700 dark:text-emerald-400">{{ $summary['present'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Incomplete (Check-In)</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-amber-700 dark:text-amber-400">{{ $summary['incomplete'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Absent</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-red-700 dark:text-red-400">{{ $summary['absent'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Holiday</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-blue-700 dark:text-blue-400">{{ $summary['holiday'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Off Day</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-zinc-700 dark:text-zinc-300">{{ $summary['off_day'] }}</div>
        </div>
    </div>

    <div data-table-card class="scroll-mt-4 rounded-xl border border-zinc-200 bg-white shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
        <div class="flex flex-wrap items-end justify-between gap-3 border-b border-zinc-100 p-4 dark:border-zinc-800">
            <div class="flex flex-wrap items-end gap-3">
                <div class="w-full sm:w-40">
                    <flux:input label="Dari Tanggal" type="date" wire:model.live="dateFrom" />
                </div>
                <div class="w-full sm:w-40">
                    <flux:input label="Sampai Tanggal" type="date" wire:model.live="dateTo" />
                </div>
                <div class="w-full sm:w-64">
                    <flux:input
                        label="Cari Karyawan"
                        icon="magnifying-glass"
                        placeholder="Nama, email, atau NIK..."
                        wire:model.live.debounce.300ms="search"
                        clearable
                    />
                </div>
                <div class="w-full sm:w-44">
                    <flux:select label="Status Harian" wire:model.live="statusFilter">
                        <option value="">Semua Status</option>
                        <option value="present">Present</option>
                        <option value="incomplete">Incomplete</option>
                        <option value="absent">Absent</option>
                        <option value="holiday">Holiday</option>
                        <option value="off_day">Off Day</option>
                    </flux:select>
                </div>
            </div>

            @if ($search !== '' || $statusFilter !== '')
                <flux:button size="sm" variant="ghost" icon="x-mark" wire:click="resetFilters">
                    Reset Filter
                </flux:button>
            @endif
        </div>

        <div class="overflow-x-auto">
            <table class="min-w-full divide-y divide-zinc-200 text-sm dark:divide-zinc-800">
                <thead class="bg-zinc-50 text-left text-xs font-semibold uppercase tracking-wider text-zinc-500 dark:bg-zinc-950/60 dark:text-zinc-400">
                    <tr>
                        <th class="px-5 py-3">Tanggal</th>
                        <th class="px-5 py-3">Karyawan</th>
                        <th class="px-5 py-3">Status Harian</th>
                        <th class="px-5 py-3">Check-In</th>
                        <th class="px-5 py-3">Check-Out</th>
                        <th class="px-5 py-3 text-right">Bukti</th>
                    </tr>
                </thead>
                <tbody
                    class="divide-y divide-zinc-100 bg-white transition-opacity dark:divide-zinc-800 dark:bg-zinc-900"
                    wire:loading.class="opacity-50 pointer-events-none"
                    wire:target="dateFrom,dateTo,search,statusFilter,setPreset,resetFilters,previousPage,nextPage,gotoPage,setPage,perPage"
                >
                    @forelse ($rows as $row)
                        @php
                            $emp = $row['user'];
                            $checkIn = $row['check_in'];
                            $checkOut = $row['check_out'];
                            $statusColor = match ($row['status']) {
                                'present' => 'green',
                                'incomplete' => 'amber',
                                'absent' => 'red',
                                'holiday' => 'blue',
                                default => 'zinc',
                            };
                        @endphp
                        <tr wire:key="report-row-{{ $emp->id }}-{{ $row['date'] }}" class="transition hover:bg-zinc-50/80 dark:hover:bg-zinc-800/50">
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $row['day_name'] }}, {{ $row['date_formatted'] }}</div>
                                <div class="font-mono text-xs tabular-nums text-zinc-500 dark:text-zinc-400">{{ $row['date'] }}</div>
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="flex items-center gap-2.5">
                                    <flux:avatar name="{{ $emp->name }}" color="auto" size="xs" />
                                    <div>
                                        <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $emp->name }}</div>
                                        <div class="font-mono text-xs text-zinc-500 dark:text-zinc-400">{{ $emp->employee_number ?? '-' }}</div>
                                    </div>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $statusColor }}">
                                    {{ $row['status'] }}
                                </flux:badge>
                                @if ($row['holiday_name'])
                                    <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">{{ $row['holiday_name'] }}</div>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                @if ($checkIn)
                                    <div class="font-mono text-xs font-semibold tabular-nums text-zinc-900 dark:text-zinc-100">
                                        {{ $checkIn->captured_at->format('H:i:s') }}
                                    </div>
                                    <div class="mt-0.5 flex items-center gap-1">
                                        <flux:badge size="sm" variant="pill" color="{{ $checkIn->attendance_status?->value === 'on_time' ? 'green' : 'amber' }}">
                                            {{ $checkIn->attendance_status?->value ?? '-' }}
                                        </flux:badge>
                                        @if ($checkIn->decision?->value === 'OVERRIDE_APPROVED')
                                            <flux:badge size="sm" variant="pill" color="blue">Override</flux:badge>
                                        @endif
                                    </div>
                                @else
                                    <span class="text-xs text-zinc-400 dark:text-zinc-500">-</span>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                @if ($checkOut)
                                    <div class="font-mono text-xs font-semibold tabular-nums text-zinc-900 dark:text-zinc-100">
                                        {{ $checkOut->captured_at->format('H:i:s') }}
                                    </div>
                                    <div class="mt-0.5 flex items-center gap-1">
                                        <flux:badge size="sm" variant="pill" color="{{ $checkOut->attendance_status?->value === 'on_time' ? 'green' : 'amber' }}">
                                            {{ $checkOut->attendance_status?->value ?? '-' }}
                                        </flux:badge>
                                        @if ($checkOut->decision?->value === 'OVERRIDE_APPROVED')
                                            <flux:badge size="sm" variant="pill" color="blue">Override</flux:badge>
                                        @endif
                                    </div>
                                @else
                                    <span class="text-xs text-zinc-400 dark:text-zinc-500">-</span>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 text-right">
                                <div class="inline-flex items-center gap-1">
                                    @if ($checkIn)
                                        <flux:button size="xs" icon="eye" wire:click="$dispatch('open-attendance-evidence', { eventId: {{ $checkIn->id }} })">
                                            In
                                        </flux:button>
                                    @endif
                                    @if ($checkOut)
                                        <flux:button size="xs" icon="eye" wire:click="$dispatch('open-attendance-evidence', { eventId: {{ $checkOut->id }} })">
                                            Out
                                        </flux:button>
                                    @endif
                                    @if (! $checkIn && ! $checkOut)
                                        <span class="text-xs text-zinc-400 dark:text-zinc-500">-</span>
                                    @endif
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="6" class="px-5 py-12 text-center">
                                <div class="mx-auto max-w-sm space-y-2">
                                    <p class="text-sm font-medium text-zinc-700 dark:text-zinc-200">Tidak ada data rekap yang sesuai</p>
                                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Pastikan terdapat akun karyawan atau ubah filter tanggal dan status.</p>
                                    @if ($search !== '' || $statusFilter !== '')
                                        <div class="pt-2">
                                            <flux:button size="xs" wire:click="resetFilters">Reset Filter</flux:button>
                                        </div>
                                    @endif
                                </div>
                            </td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>

        <x-table-pagination
            :paginator="$rows"
            :per-page-options="$this->perPageOptions()"
            item-label="baris"
        />
    </div>

    <livewire:components.face-evidence-modal />
</div>
