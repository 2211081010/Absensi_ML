<div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <div class="flex flex-wrap items-center gap-2">
                <flux:heading size="xl">Ekspor Log Evaluasi Skripsi (CSV)</flux:heading>
                @if ($evaluationModeEnabled)
                    <flux:badge size="sm" variant="pill" color="amber">Mode Evaluasi Aktif</flux:badge>
                @endif
            </div>
            <flux:subheading>Unduh seluruh log percobaan (append-only, termasuk SPOOF_DETECTED &amp; retry) untuk perhitungan FAR/FRR/EER, APCER/BPCER, confusion matrix, dan latensi Bab 4.</flux:subheading>
        </div>

        <div class="flex flex-wrap items-center gap-2">
            @if ($evaluationModeEnabled)
                <flux:button variant="danger" icon="trash" wire:click="openBatchDeleteModal('probe_only')" wire:loading.attr="disabled">
                    Hapus Data Uji
                </flux:button>
            @endif

            <flux:button variant="primary" icon="arrow-down-tray" wire:click="downloadCsv" wire:loading.attr="disabled">
                <span wire:loading.remove wire:target="downloadCsv">Unduh CSV Evaluasi ({{ $summary['total'] }} baris)</span>
                <span wire:loading wire:target="downloadCsv">Menyiapkan CSV...</span>
            </flux:button>
        </div>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif

    @if (session('warning'))
        <flux:callout variant="warning" icon="exclamation-triangle" heading="{{ session('warning') }}" />
    @endif

    <div class="grid grid-cols-2 gap-3 lg:grid-cols-6">
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Total Percobaan</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-zinc-900 dark:text-white">{{ $summary['total'] }}</div>
            <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">{{ $summary['outlier_suspect'] }} outlier suspect</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">ACCEPT / OVERRIDE</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-emerald-700 dark:text-emerald-400">{{ $summary['accept'] + $summary['override_approved'] }}</div>
            <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">{{ $summary['override_approved'] }} override</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">SOFT_REJECT / REJECT</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-amber-700 dark:text-amber-400">{{ $summary['soft_reject'] }} / <span class="text-red-700 dark:text-red-400">{{ $summary['reject'] }}</span></div>
            <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">Borderline / Mismatch</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">HARD REJECT (422)</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-rose-700 dark:text-rose-400">{{ $summary['hard_reject'] }}</div>
            <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">{{ $summary['spoof_detected'] }} spoof terdeteksi</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Rata-rata Cosine / FAS</div>
            <div class="mt-1 font-mono text-base font-bold tabular-nums text-zinc-900 dark:text-white">
                {{ $summary['avg_cosine'] !== null ? number_format($summary['avg_cosine'], 4) : '-' }}
                <span class="text-zinc-400">/</span>
                {{ $summary['avg_fas'] !== null ? number_format($summary['avg_fas'], 4) : '-' }}
            </div>
            <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">ArcFace / MiniFASNet</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Rata-rata Latensi Total</div>
            <div class="mt-1 font-mono text-xl font-bold tabular-nums text-zinc-900 dark:text-white">
                {{ $summary['avg_total_ms'] !== null ? number_format($summary['avg_total_ms'], 2).' ms' : '-' }}
            </div>
            <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">Pipeline AI Service</div>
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
                <div class="w-full sm:w-48">
                    <flux:select label="Karyawan" wire:model.live="userId">
                        <option value="">Semua Karyawan</option>
                        @foreach ($users as $u)
                            <option value="{{ $u->id }}">{{ $u->name }} ({{ $u->employee_number ?? '#'.$u->id }})</option>
                        @endforeach
                    </flux:select>
                </div>
                <div class="w-full sm:w-44">
                    <flux:select label="Decision" wire:model.live="decisionFilter">
                        <option value="">Semua Decision</option>
                        <option value="ACCEPT">ACCEPT</option>
                        <option value="SOFT_REJECT">SOFT_REJECT</option>
                        <option value="REJECT">REJECT</option>
                        <option value="HARD_REJECT">HARD_REJECT (422)</option>
                        <option value="OVERRIDE_APPROVED">OVERRIDE_APPROVED</option>
                    </flux:select>
                </div>
                <div class="w-full sm:w-44">
                    <flux:select label="Test Label" wire:model.live="testLabelFilter">
                        <option value="">Semua Label</option>
                        <option value="__unlabeled__">Tanpa Label</option>
                        @foreach ($testLabels as $lbl)
                            <option value="{{ $lbl }}">{{ $lbl }}</option>
                        @endforeach
                    </flux:select>
                </div>
                <div class="w-full sm:w-40">
                    <flux:select label="Sumber" wire:model.live="modeFilter">
                        <option value="">Semua Sumber</option>
                        <option value="official">Absensi Resmi</option>
                        <option value="probe">Probe Uji</option>
                    </flux:select>
                </div>
            </div>

            @if ($dateFrom !== '' || $dateTo !== '' || $userId !== '' || $decisionFilter !== '' || $testLabelFilter !== '' || $modeFilter !== '')
                <flux:button size="sm" variant="ghost" icon="x-mark" wire:click="resetFilters">
                    Reset Filter
                </flux:button>
            @endif
        </div>

        <div class="overflow-x-auto">
            <table class="min-w-full divide-y divide-zinc-200 text-sm dark:divide-zinc-800">
                <thead class="bg-zinc-50 text-left text-xs font-semibold uppercase tracking-wider text-zinc-500 dark:bg-zinc-950/60 dark:text-zinc-400">
                    <tr>
                        <th class="px-5 py-3">Log &amp; Tanggal</th>
                        <th class="px-5 py-3">Karyawan &amp; Tipe</th>
                        <th class="px-5 py-3">Skor (Cos / FAS / Det)</th>
                        <th class="px-5 py-3">Decision &amp; Reason</th>
                        <th class="px-5 py-3">Test Label</th>
                        <th class="px-5 py-3">Timing Total</th>
                        <th class="px-5 py-3 text-right">{{ $evaluationModeEnabled ? 'Aksi' : 'Bukti' }}</th>
                    </tr>
                </thead>
                <tbody
                    class="divide-y divide-zinc-100 bg-white transition-opacity dark:divide-zinc-800 dark:bg-zinc-900"
                    wire:loading.class="opacity-50 pointer-events-none"
                    wire:target="dateFrom,dateTo,userId,decisionFilter,testLabelFilter,modeFilter,resetFilters,previousPage,nextPage,gotoPage,setPage,perPage"
                >
                    @forelse ($events as $event)
                        @php
                            $decValue = $event->decision ?? '-';
                            $decColor = match ($decValue) {
                                'ACCEPT', 'OVERRIDE_APPROVED' => 'green',
                                'SOFT_REJECT' => 'amber',
                                'REJECT', 'HARD_REJECT' => 'red',
                                default => 'zinc',
                            };
                            $totalMs = $event->timing_ms_json['total'] ?? null;
                        @endphp
                        <tr wire:key="eval-row-{{ $event->id }}" class="transition hover:bg-zinc-50/80 dark:hover:bg-zinc-800/50">
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <div class="flex items-center gap-1.5 font-mono text-xs font-semibold text-zinc-900 dark:text-zinc-100">
                                    <span>#{{ $event->id }}</span>
                                    @if ($event->is_evaluation_probe)
                                        <flux:badge size="sm" variant="pill" color="purple">PROBE</flux:badge>
                                    @endif
                                </div>
                                <div class="font-mono text-xs tabular-nums text-zinc-500 dark:text-zinc-400">{{ $event->date?->toDateString() ?? '-' }}</div>
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $event->user?->name ?? 'User #'.$event->user_id }}</div>
                                <div class="mt-0.5 flex items-center gap-1.5 text-xs text-zinc-500 dark:text-zinc-400">
                                    <flux:badge size="sm" variant="pill">{{ $event->type?->value ?? '-' }}</flux:badge>
                                    <span class="font-mono">{{ $event->model_version }}</span>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 font-mono text-xs tabular-nums text-zinc-700 dark:text-zinc-300">
                                <div>cos: <span class="font-semibold text-zinc-900 dark:text-white">{{ $event->cosine_similarity !== null ? number_format($event->cosine_similarity, 4) : '-' }}</span></div>
                                <div>
                                    fas: {{ $event->fas_score !== null ? number_format($event->fas_score, 4) : '-' }}
                                    &bull;
                                    det: {{ $event->det_score !== null ? number_format($event->det_score, 4) : '-' }}
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $decColor }}">{{ $decValue }}</flux:badge>
                                @if ($event->reason_code)
                                    <div class="mt-0.5 font-mono text-[11px] text-zinc-500 dark:text-zinc-400">{{ $event->reason_code }}</div>
                                @endif
                                @if ($event->is_outlier_suspect)
                                    <div class="mt-0.5 text-[11px] font-medium text-amber-700 dark:text-amber-400">Outlier suspect</div>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                @if ($event->test_label)
                                    <flux:badge size="sm" variant="pill" color="blue">{{ $event->test_label }}</flux:badge>
                                @else
                                    <span class="text-xs text-zinc-400 dark:text-zinc-500">-</span>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 font-mono text-xs tabular-nums text-zinc-900 dark:text-zinc-100">
                                {{ is_numeric($totalMs) ? number_format((float) $totalMs, 2).' ms' : '-' }}
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 text-right">
                                <div class="inline-flex items-center justify-end gap-1.5">
                                    @if ($event->attendance_event_id !== null)
                                        <flux:button size="xs" icon="eye" wire:click="$dispatch('open-attendance-evidence', { eventId: {{ $event->attendance_event_id }} })">
                                            Inspeksi
                                        </flux:button>
                                    @endif

                                    @if ($evaluationModeEnabled)
                                        <flux:button size="xs" variant="danger" icon="trash" wire:click="openSingleDeleteModal({{ $event->id }})">
                                            Hapus
                                        </flux:button>
                                    @elseif ($event->attendance_event_id === null)
                                        <span class="text-xs text-zinc-400 dark:text-zinc-500">-</span>
                                    @endif
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="7" class="px-5 py-12 text-center">
                                <div class="mx-auto max-w-sm space-y-2">
                                    <p class="text-sm font-medium text-zinc-700 dark:text-zinc-200">Belum ada data evaluasi yang sesuai</p>
                                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Log evaluasi akan terisi otomatis setelah pengujian absensi dari perangkat Mobile berjalan.</p>
                                </div>
                            </td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>

        <x-table-pagination
            :paginator="$events"
            :per-page-options="$this->perPageOptions()"
            item-label="log"
        />
    </div>

    @if ($evaluationModeEnabled)
        <flux:modal wire:model="showDeleteModal" class="w-full max-w-lg">
            <form wire:submit="deleteEvaluationData" class="space-y-4">
                <div>
                    <flux:heading size="lg">
                        {{ $deleteScope === 'single' ? 'Hapus Log Evaluasi #'.$deletingLogId : 'Hapus Hasil Pengujian Evaluasi' }}
                    </flux:heading>
                    <flux:subheading>
                        Tindakan ini menghapus data secara permanen dari database dan storage privat. Disarankan unduh CSV backup terlebih dahulu.
                    </flux:subheading>
                </div>

                @if ($deleteScope === 'single' && $deletingLog)
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50 p-3 text-xs dark:border-zinc-700 dark:bg-zinc-800/60">
                        <div class="flex flex-wrap items-center justify-between gap-2">
                            <span class="font-semibold text-zinc-900 dark:text-zinc-100">
                                #{{ $deletingLog->id }} &bull; {{ $deletingLog->user?->name ?? 'User #'.$deletingLog->user_id }}
                            </span>
                            <div class="flex items-center gap-1.5">
                                @if ($deletingLog->is_evaluation_probe)
                                    <flux:badge size="sm" variant="pill" color="purple">PROBE</flux:badge>
                                @endif
                                <flux:badge size="sm" variant="pill">{{ $deletingLog->decision }}</flux:badge>
                            </div>
                        </div>
                        <div class="mt-1 font-mono text-zinc-600 dark:text-zinc-400">
                            {{ $deletingLog->date?->toDateString() ?? '-' }}
                            @if ($deletingLog->test_label)
                                &bull; label: {{ $deletingLog->test_label }}
                            @endif
                            @if ($deletingLog->reason_code)
                                &bull; {{ $deletingLog->reason_code }}
                            @endif
                        </div>
                    </div>
                @else
                    <div class="space-y-2">
                        <div class="text-xs font-medium text-zinc-700 dark:text-zinc-300">Pilih Cakupan Penghapusan</div>
                        <flux:select wire:model.live="deleteScope">
                            <option value="probe_only">Hanya Probe Uji (sesuai filter aktif, paling aman)</option>
                            <option value="filtered_all">Semua Log Terfilter + Absensi Resmi Terkait</option>
                        </flux:select>
                    </div>

                    <div class="rounded-lg border border-zinc-200 bg-zinc-50 px-3 py-2 text-xs text-zinc-600 dark:border-zinc-700 dark:bg-zinc-800/60 dark:text-zinc-300">
                        <span class="font-medium text-zinc-800 dark:text-zinc-100">Filter aktif:</span>
                        @if ($hasActiveFilters)
                            <span class="font-mono">
                                {{ collect([
                                    $dateFrom !== '' ? 'dari='.$dateFrom : null,
                                    $dateTo !== '' ? 'sampai='.$dateTo : null,
                                    $userId !== '' ? 'user_id='.$userId : null,
                                    $decisionFilter !== '' ? 'decision='.$decisionFilter : null,
                                    $testLabelFilter !== '' ? 'test_label='.$testLabelFilter : null,
                                    $modeFilter !== '' ? 'sumber='.$modeFilter : null,
                                ])->filter()->implode(', ') }}
                            </span>
                        @else
                            <span class="font-semibold text-amber-700 dark:text-amber-400">Tidak ada filter (semua data dalam cakupan)</span>
                        @endif
                    </div>

                    @if ($deleteScope === 'filtered_all' && ! $hasActiveFilters)
                        <flux:callout
                            variant="danger"
                            icon="exclamation-triangle"
                            heading="Tanpa filter, seluruh log evaluasi dan absensi terkait di database akan dihapus permanen."
                        />
                    @endif
                @endif

                @if ($deletePreview)
                    <div class="grid grid-cols-2 gap-2 rounded-lg border border-zinc-200 p-3 text-xs dark:border-zinc-700">
                        <div class="flex items-center justify-between gap-2">
                            <span class="text-zinc-500 dark:text-zinc-400">Log evaluasi</span>
                            <span class="font-mono font-semibold tabular-nums text-zinc-900 dark:text-white">{{ $deletePreview['log_count'] }}</span>
                        </div>
                        <div class="flex items-center justify-between gap-2">
                            <span class="text-zinc-500 dark:text-zinc-400">Absensi terkait</span>
                            <span class="font-mono font-semibold tabular-nums text-zinc-900 dark:text-white">{{ $deletePreview['attendance_event_count'] }}</span>
                        </div>
                        <div class="flex items-center justify-between gap-2">
                            <span class="text-zinc-500 dark:text-zinc-400">Folder debug crops</span>
                            <span class="font-mono font-semibold tabular-nums text-zinc-900 dark:text-white">{{ $deletePreview['debug_dir_count'] }}</span>
                        </div>
                        <div class="flex items-center justify-between gap-2">
                            <span class="text-zinc-500 dark:text-zinc-400">Foto absensi</span>
                            <span class="font-mono font-semibold tabular-nums text-zinc-900 dark:text-white">{{ $deletePreview['photo_count'] }}</span>
                        </div>
                    </div>
                @endif

                <p class="text-xs text-zinc-500 dark:text-zinc-400">
                    Data <span class="font-mono">users</span>, <span class="font-mono">face_templates</span>, <span class="font-mono">face_template_samples</span>, folder <span class="font-mono">enrollments/</span>, <span class="font-mono">attendance_settings</span>, dan <span class="font-mono">holidays</span> <strong>tidak akan dihapus</strong>.
                </p>

                <flux:input
                    label="Alasan Penghapusan (Opsional)"
                    name="deleteReason"
                    wire:model="deleteReason"
                    placeholder="Contoh: Bersihkan data uji coba awal sebelum sampel Bab 4"
                />

                <flux:input
                    label="Ketik HAPUS untuk konfirmasi"
                    name="deleteConfirmText"
                    wire:model="deleteConfirmText"
                    placeholder="HAPUS"
                    autocomplete="off"
                />

                <div class="flex justify-end gap-2 border-t border-zinc-100 pt-4 dark:border-zinc-800">
                    <flux:modal.close>
                        <flux:button type="button" variant="ghost">Batal</flux:button>
                    </flux:modal.close>
                    <flux:button
                        type="submit"
                        variant="danger"
                        icon="trash"
                        wire:loading.attr="disabled"
                        :disabled="! $deletePreview || $deletePreview['log_count'] === 0"
                    >
                        <span wire:loading.remove wire:target="deleteEvaluationData">Hapus Permanen</span>
                        <span wire:loading wire:target="deleteEvaluationData">Menghapus...</span>
                    </flux:button>
                </div>
            </form>
        </flux:modal>
    @endif

    <livewire:components.face-evidence-modal />
</div>
