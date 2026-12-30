<div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <flux:heading size="xl">Antrean Review SOFT_REJECT &amp; Override Admin</flux:heading>
            <flux:subheading>Meninjau kasus borderline / age-gap. Setiap persetujuan override wajib disertai alasan untuk audit log.</flux:subheading>
        </div>

        <div class="flex flex-wrap items-center gap-2 text-xs">
            <span class="rounded-lg border border-zinc-200 bg-white px-3 py-1.5 text-zinc-600 shadow-xs dark:border-zinc-800 dark:bg-zinc-900 dark:text-zinc-400">
                Batas Soft Reject: <span class="font-mono font-semibold text-amber-700 dark:text-amber-400">{{ number_format((float) $setting->threshold_soft_reject, 2) }}</span>
                &ndash;
                <span class="font-mono font-semibold text-emerald-700 dark:text-emerald-400">{{ number_format((float) $setting->threshold_accept, 2) }}</span>
            </span>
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
                <div class="w-full sm:w-52">
                    <flux:select wire:model.live="requestFilter">
                        <option value="">Semua Antrean</option>
                        <option value="requested">Hanya yang Diajukan User</option>
                    </flux:select>
                </div>
            </div>

            @if ($search !== '' || $requestFilter !== '')
                <flux:button size="sm" variant="ghost" icon="x-mark" wire:click="resetFilters">
                    Reset Filter
                </flux:button>
            @endif
        </div>

        <div class="overflow-x-auto">
            <table class="min-w-full divide-y divide-zinc-200 text-sm dark:divide-zinc-800">
                <thead class="bg-zinc-50 text-left text-xs font-semibold uppercase tracking-wider text-zinc-500 dark:bg-zinc-950/60 dark:text-zinc-400">
                    <tr>
                        <th class="px-5 py-3">Waktu Capture</th>
                        <th class="px-5 py-3">Karyawan</th>
                        <th class="px-5 py-3">Tipe</th>
                        <th class="px-5 py-3">Skor Biometrik</th>
                        <th class="px-5 py-3">Pengajuan User</th>
                        <th class="px-5 py-3">Bukti</th>
                        <th class="px-5 py-3 text-right">Aksi Admin</th>
                    </tr>
                </thead>
                <tbody
                    class="divide-y divide-zinc-100 bg-white transition-opacity dark:divide-zinc-800 dark:bg-zinc-900"
                    wire:loading.class="opacity-50 pointer-events-none"
                    wire:target="search,requestFilter,resetFilters,previousPage,nextPage,gotoPage,setPage,perPage"
                >
                    @forelse ($events as $event)
                        <tr wire:key="soft-reject-{{ $event->id }}" class="transition hover:bg-zinc-50/80 dark:hover:bg-zinc-800/50">
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <div class="font-medium tabular-nums text-zinc-900 dark:text-zinc-100">{{ $event->captured_at->format('d M Y') }}</div>
                                <div class="font-mono text-xs tabular-nums text-zinc-500 dark:text-zinc-400">{{ $event->captured_at->format('H:i:s') }}</div>
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="flex items-center gap-2.5">
                                    <flux:avatar name="{{ $event->user?->name ?? 'User' }}" color="auto" size="xs" />
                                    <div>
                                        <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $event->user?->name ?? '-' }}</div>
                                        <div class="font-mono text-xs text-zinc-500 dark:text-zinc-400">{{ $event->user?->employee_number ?? '-' }}</div>
                                    </div>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $event->type->value === 'check_in' ? 'blue' : 'zinc' }}">
                                    {{ $event->type->value }}
                                </flux:badge>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 font-mono text-xs tabular-nums">
                                <div class="flex items-center gap-2">
                                    <span class="text-zinc-500 dark:text-zinc-400">cos:</span>
                                    <span class="font-semibold text-amber-700 dark:text-amber-400">{{ number_format((float) $event->cosine_similarity, 4) }}</span>
                                </div>
                                <div class="flex items-center gap-2">
                                    <span class="text-zinc-500 dark:text-zinc-400">fas:</span>
                                    <span class="font-semibold {{ (float) $event->fas_score >= (float) $setting->threshold_fas ? 'text-emerald-700 dark:text-emerald-400' : 'text-red-700 dark:text-red-400' }}">
                                        {{ number_format((float) $event->fas_score, 4) }}
                                    </span>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                @if ($event->review_requested_at)
                                    <flux:badge size="sm" variant="pill" color="amber">Diminta</flux:badge>
                                    <div class="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">{{ $event->review_requested_at->diffForHumans() }}</div>
                                @else
                                    <span class="text-xs text-zinc-400 dark:text-zinc-500">Belum diminta</span>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:button size="xs" icon="eye" wire:click="$dispatch('open-attendance-evidence', { eventId: {{ $event->id }} })">
                                    Lihat Bukti
                                </flux:button>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 text-right">
                                <div class="inline-flex items-center gap-1.5">
                                    <flux:button size="xs" variant="primary" icon="check" wire:click="openOverride({{ $event->id }})">
                                        Override
                                    </flux:button>
                                    <flux:button
                                        size="xs"
                                        icon="arrow-path"
                                        wire:click="suggestReEnroll({{ $event->id }})"
                                        wire:confirm="Tandai {{ $event->user?->name }} wajib melakukan RE_ENROLL pada aplikasi Mobile?"
                                    >
                                        Sarankan Re-Enroll
                                    </flux:button>
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="7" class="px-5 py-12 text-center">
                                <div class="mx-auto max-w-sm space-y-2">
                                    <p class="text-sm font-medium text-zinc-700 dark:text-zinc-200">Tidak ada antrean SOFT_REJECT saat ini</p>
                                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Semua percobaan absensi berada di rentang keputusan otomatis atau sudah ditinjau.</p>
                                    @if ($search !== '' || $requestFilter !== '')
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
            :paginator="$events"
            :per-page-options="$this->perPageOptions()"
            item-label="antrean"
        />
    </div>

    <flux:modal wire:model="showOverrideModal" class="w-full max-w-2xl">
        @if ($selectedEvent)
            <form wire:submit="approveOverride" class="space-y-5">
                <div>
                    <flux:heading size="lg">Review &amp; Override Event #{{ $selectedEvent->id }}</flux:heading>
                    <flux:subheading>
                        Verifikasi visual bukti foto sebelum menyetujui absensi sebagai <span class="font-mono font-semibold text-zinc-900 dark:text-zinc-100">OVERRIDE_APPROVED</span>.
                    </flux:subheading>
                </div>

                <div class="grid grid-cols-1 gap-4 rounded-xl border border-zinc-200 bg-zinc-50 p-4 dark:border-zinc-800 dark:bg-zinc-950/60 sm:grid-cols-12">
                    <div class="flex items-center justify-center overflow-hidden rounded-lg border border-zinc-200 bg-zinc-950 dark:border-zinc-800 sm:col-span-5">
                        @if ($selectedEvent->photo_path)
                            <img
                                src="{{ route('admin.media.attendance', $selectedEvent) }}"
                                alt="Bukti Foto Absensi"
                                class="max-h-48 w-auto object-contain"
                            />
                        @else
                            <span class="p-6 text-xs text-zinc-400">Foto bukti tidak tersedia</span>
                        @endif
                    </div>

                    <div class="space-y-2.5 text-sm sm:col-span-7">
                        <div>
                            <div class="font-semibold text-zinc-900 dark:text-zinc-100">{{ $selectedEvent->user?->name ?? '-' }}</div>
                            <div class="text-xs text-zinc-500 dark:text-zinc-400">
                                {{ $selectedEvent->type->value }} &bull; {{ $selectedEvent->captured_at->format('d M Y H:i:s') }}
                            </div>
                        </div>

                        <div class="grid grid-cols-3 gap-2 text-xs">
                            <div class="rounded-lg border border-zinc-200 bg-white p-2 dark:border-zinc-800 dark:bg-zinc-900">
                                <div class="text-zinc-500 dark:text-zinc-400">Cosine</div>
                                <div class="mt-0.5 font-mono font-semibold text-amber-700 dark:text-amber-400">{{ number_format((float) $selectedEvent->cosine_similarity, 4) }}</div>
                            </div>
                            <div class="rounded-lg border border-zinc-200 bg-white p-2 dark:border-zinc-800 dark:bg-zinc-900">
                                <div class="text-zinc-500 dark:text-zinc-400">FAS</div>
                                <div class="mt-0.5 font-mono font-semibold text-zinc-900 dark:text-zinc-100">{{ number_format((float) $selectedEvent->fas_score, 4) }}</div>
                            </div>
                            <div class="rounded-lg border border-zinc-200 bg-white p-2 dark:border-zinc-800 dark:bg-zinc-900">
                                <div class="text-zinc-500 dark:text-zinc-400">Det Score</div>
                                <div class="mt-0.5 font-mono font-semibold text-zinc-900 dark:text-zinc-100">{{ number_format((float) $selectedEvent->det_score, 4) }}</div>
                            </div>
                        </div>

                        <flux:button
                            type="button"
                            size="xs"
                            variant="ghost"
                            icon="eye"
                            wire:click="$dispatch('open-attendance-evidence', { eventId: {{ $selectedEvent->id }} })"
                        >
                            Buka Inspeksi BBox &amp; Landmarks
                        </flux:button>
                    </div>
                </div>

                <flux:textarea
                    label="Alasan Override (Wajib)"
                    description="Minimal 5 karakter. Alasan akan dicatat ke tabel audit_logs."
                    name="overrideReason"
                    wire:model="overrideReason"
                    rows="3"
                    placeholder="Contoh: Wajah terverifikasi secara visual oleh Admin, kondisi pencahayaan latar redup."
                    required
                />

                <div class="flex justify-end gap-2 border-t border-zinc-100 pt-4 dark:border-zinc-800">
                    <flux:button type="button" variant="ghost" wire:click="closeOverride">Batal</flux:button>
                    <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                        <span wire:loading.remove wire:target="approveOverride">Setujui Override</span>
                        <span wire:loading wire:target="approveOverride">Menyimpan...</span>
                    </flux:button>
                </div>
            </form>
        @endif
    </flux:modal>

    <livewire:components.face-evidence-modal />
</div>
