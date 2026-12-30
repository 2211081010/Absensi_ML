<div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <flux:heading size="xl">Audit Enrollment &amp; Rollback Template Wajah</flux:heading>
            <flux:subheading>Riwayat pendaftaran otomatis (INITIAL) dan pembaruan mandiri (RE_ENROLL) beserta sampel bukti.</flux:subheading>
        </div>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif

    <div data-table-card class="scroll-mt-4 rounded-xl border border-zinc-200 bg-white shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
        <div class="flex flex-wrap items-center justify-between gap-3 border-b border-zinc-100 p-4 dark:border-zinc-800">
            <div class="flex flex-wrap items-center gap-3">
                <div class="w-full sm:w-72">
                    <flux:input
                        icon="magnifying-glass"
                        placeholder="Cari nama atau NIK karyawan..."
                        wire:model.live.debounce.300ms="search"
                        clearable
                    />
                </div>
                <div class="w-full sm:w-44">
                    <flux:select wire:model.live="modeFilter">
                        <option value="">Semua Mode</option>
                        <option value="INITIAL">INITIAL</option>
                        <option value="RE_ENROLL">RE_ENROLL</option>
                    </flux:select>
                </div>
                <div class="w-full sm:w-44">
                    <flux:select wire:model.live="statusFilter">
                        <option value="">Semua Status</option>
                        <option value="active">Template Aktif</option>
                        <option value="archived">Arsip</option>
                    </flux:select>
                </div>
            </div>

            @if ($search !== '' || $modeFilter !== '' || $statusFilter !== '')
                <flux:button size="sm" variant="ghost" icon="x-mark" wire:click="resetFilters">
                    Reset Filter
                </flux:button>
            @endif
        </div>

        <div class="overflow-x-auto">
            <table class="min-w-full divide-y divide-zinc-200 text-sm dark:divide-zinc-800">
                <thead class="bg-zinc-50 text-left text-xs font-semibold uppercase tracking-wider text-zinc-500 dark:bg-zinc-950/60 dark:text-zinc-400">
                    <tr>
                        <th class="px-5 py-3">Template</th>
                        <th class="px-5 py-3">Karyawan</th>
                        <th class="px-5 py-3">Mode &amp; Model</th>
                        <th class="px-5 py-3">Status</th>
                        <th class="px-5 py-3">Sampel Bukti</th>
                        <th class="px-5 py-3 text-right">Aksi Admin</th>
                    </tr>
                </thead>
                <tbody
                    class="divide-y divide-zinc-100 bg-white transition-opacity dark:divide-zinc-800 dark:bg-zinc-900"
                    wire:loading.class="opacity-50 pointer-events-none"
                    wire:target="search,modeFilter,statusFilter,resetFilters,previousPage,nextPage,gotoPage,setPage,perPage"
                >
                    @forelse ($templates as $tpl)
                        @php
                            $faceValue = $tpl->user?->face_status?->value;
                            $faceColor = match ($faceValue) {
                                'approved' => 'green',
                                'reenroll_required' => 'amber',
                                'disabled' => 'red',
                                default => 'zinc',
                            };
                        @endphp
                        <tr wire:key="tpl-row-{{ $tpl->id }}" class="transition hover:bg-zinc-50/80 dark:hover:bg-zinc-800/50">
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <div class="font-mono text-xs font-semibold text-zinc-900 dark:text-zinc-100">#{{ $tpl->id }}</div>
                                <div class="text-xs tabular-nums text-zinc-500 dark:text-zinc-400">{{ $tpl->created_at?->format('d M Y H:i') ?? '-' }}</div>
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="flex items-center gap-2.5">
                                    <flux:avatar name="{{ $tpl->user?->name ?? 'User' }}" color="auto" size="xs" />
                                    <div>
                                        <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $tpl->user?->name ?? '-' }}</div>
                                        <div class="flex items-center gap-1.5 text-xs text-zinc-500 dark:text-zinc-400">
                                            <span class="font-mono">{{ $tpl->user?->employee_number ?? '-' }}</span>
                                            <span>&bull;</span>
                                            <flux:badge size="sm" variant="pill" color="{{ $faceColor }}">{{ $faceValue ?? '-' }}</flux:badge>
                                        </div>
                                    </div>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <div class="flex flex-col items-start gap-1">
                                    <flux:badge size="sm" variant="pill" color="{{ $tpl->enroll_mode->value === 'INITIAL' ? 'blue' : 'zinc' }}">
                                        {{ $tpl->enroll_mode->value }}
                                    </flux:badge>
                                    <span class="font-mono text-xs text-zinc-500 dark:text-zinc-400">{{ $tpl->model_version }}</span>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $tpl->is_active ? 'green' : 'zinc' }}">
                                    {{ $tpl->is_active ? 'Aktif' : 'Arsip' }}
                                </flux:badge>
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="flex flex-wrap gap-1.5">
                                    @forelse ($tpl->samples as $idx => $sample)
                                        <flux:button size="xs" icon="photo" wire:click="$dispatch('open-sample-evidence', { sampleId: {{ $sample->id }} })">
                                            Foto {{ $idx + 1 }}
                                        </flux:button>
                                    @empty
                                        <span class="text-xs text-zinc-400 dark:text-zinc-500">Tidak ada sampel</span>
                                    @endforelse
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 text-right">
                                <div class="inline-flex items-center gap-1.5">
                                    @if (!$tpl->is_active)
                                        <flux:button
                                            size="xs"
                                            variant="primary"
                                            icon="arrow-uturn-left"
                                            wire:click="rollbackTemplate({{ $tpl->id }})"
                                            wire:confirm="Aktifkan ulang template #{{ $tpl->id }} untuk {{ $tpl->user?->name }}?"
                                        >
                                            Rollback
                                        </flux:button>
                                    @endif

                                    @if ($tpl->user && $tpl->user->face_status?->value === 'approved')
                                        <flux:dropdown position="bottom" align="end">
                                            <flux:button size="xs" icon:trailing="chevron-down">Status Wajah</flux:button>
                                            <flux:menu>
                                                <flux:menu.item
                                                    icon="arrow-path"
                                                    wire:click="setFaceStatus({{ $tpl->user->id }}, 'reenroll_required')"
                                                    wire:confirm="Tandai {{ $tpl->user->name }} wajib melakukan RE_ENROLL?"
                                                >
                                                    Minta Re-Enroll
                                                </flux:menu.item>
                                                <flux:menu.separator />
                                                <flux:menu.item
                                                    icon="no-symbol"
                                                    variant="danger"
                                                    wire:click="setFaceStatus({{ $tpl->user->id }}, 'disabled')"
                                                    wire:confirm="Nonaktifkan verifikasi wajah {{ $tpl->user->name }}?"
                                                >
                                                    Nonaktifkan Wajah
                                                </flux:menu.item>
                                            </flux:menu>
                                        </flux:dropdown>
                                    @endif
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="6" class="px-5 py-12 text-center">
                                <div class="mx-auto max-w-sm space-y-2">
                                    <p class="text-sm font-medium text-zinc-700 dark:text-zinc-200">Belum ada data template wajah</p>
                                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Data akan muncul setelah karyawan melakukan enrollment wajah pertama melalui aplikasi Mobile.</p>
                                    @if ($search !== '' || $modeFilter !== '' || $statusFilter !== '')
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
            :paginator="$templates"
            :per-page-options="$this->perPageOptions()"
            item-label="template"
        />
    </div>

    <livewire:components.face-evidence-modal />
</div>
