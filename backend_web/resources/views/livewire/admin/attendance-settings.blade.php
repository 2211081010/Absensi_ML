<div
    class="space-y-6"
    x-data="{
        startTime: @entangle('work_start_time'),
        endTime: @entangle('work_end_time'),
        lateTol: @entangle('late_tolerance_minutes'),
        earlyTol: @entangle('early_leave_tolerance_minutes'),
        tAccept: @entangle('threshold_accept'),
        tSoft: @entangle('threshold_soft_reject'),
        addMinutes(hhmm, delta) {
            if (!hhmm || !hhmm.includes(':')) return '--:--';
            const [h, m] = hhmm.split(':').map(Number);
            let total = (h * 60 + m + Number(delta || 0) + 1440) % 1440;
            const nh = String(Math.floor(total / 60)).padStart(2, '0');
            const nm = String(total % 60).padStart(2, '0');
            return `${nh}:${nm}`;
        },
        pct(val) {
            const num = Math.max(0, Math.min(1, Number(val || 0)));
            return (num * 100).toFixed(1) + '%';
        },
        softWidth() {
            const s = Math.max(0, Math.min(1, Number(this.tSoft || 0)));
            const a = Math.max(s, Math.min(1, Number(this.tAccept || 0)));
            return ((a - s) * 100).toFixed(1) + '%';
        },
        acceptWidth() {
            const a = Math.max(0, Math.min(1, Number(this.tAccept || 0)));
            return ((1 - a) * 100).toFixed(1) + '%';
        }
    }"
>
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <flux:heading size="xl">Pengaturan Jam Kerja &amp; Threshold Biometrik</flux:heading>
            <flux:subheading>Mengatur jadwal harian, hari kerja, toleransi keterlambatan/pulang cepat, serta batas skor CNN.</flux:subheading>
        </div>

        <flux:button type="button" variant="ghost" icon="arrow-path" wire:click="resetToDefaults">
            Muat Default Policy
        </flux:button>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif
    @if (session('info'))
        <flux:callout variant="warning" icon="information-circle" heading="{{ session('info') }}" />
    @endif

    <form wire:submit="save" class="space-y-6">
        <div class="space-y-5 rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="flex flex-wrap items-start justify-between gap-4">
                <div>
                    <flux:heading size="lg">Jam Kerja &amp; Toleransi</flux:heading>
                    <flux:subheading>Toleransi default 10 menit untuk keterlambatan masuk dan pulang cepat.</flux:subheading>
                </div>

                <div class="flex flex-wrap gap-2 text-xs">
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50 px-3 py-1.5 dark:border-zinc-700 dark:bg-zinc-800">
                        <span class="text-zinc-500 dark:text-zinc-400">Batas Tepat Waktu:</span>
                        <span class="ml-1 font-mono font-semibold text-zinc-900 dark:text-white" x-text="addMinutes(startTime, lateTol)"></span>
                    </div>
                    <div class="rounded-lg border border-zinc-200 bg-zinc-50 px-3 py-1.5 dark:border-zinc-700 dark:bg-zinc-800">
                        <span class="text-zinc-500 dark:text-zinc-400">Batas Pulang Normal:</span>
                        <span class="ml-1 font-mono font-semibold text-zinc-900 dark:text-white" x-text="addMinutes(endTime, -earlyTol)"></span>
                    </div>
                </div>
            </div>

            <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
                <flux:input
                    label="Jam Masuk Kerja"
                    description="Acuan awal status tepat waktu (on_time)"
                    name="work_start_time"
                    type="time"
                    wire:model="work_start_time"
                    required
                />
                <flux:input
                    label="Jam Pulang Kerja"
                    description="Acuan awal check-out normal"
                    name="work_end_time"
                    type="time"
                    wire:model="work_end_time"
                    required
                />
                <flux:input
                    label="Toleransi Terlambat (menit)"
                    description="Maksimal menit setelah jam masuk"
                    name="late_tolerance_minutes"
                    type="number"
                    wire:model="late_tolerance_minutes"
                    min="0"
                    max="180"
                    required
                />
                <flux:input
                    label="Buka Window Check-In"
                    description="Jam paling awal absen masuk dibuka"
                    name="check_in_open_time"
                    type="time"
                    wire:model="check_in_open_time"
                    required
                />
                <flux:input
                    label="Tutup Window Check-Out"
                    description="Jam paling akhir absen pulang diterima"
                    name="check_out_close_time"
                    type="time"
                    wire:model="check_out_close_time"
                    required
                />
                <flux:input
                    label="Toleransi Pulang Cepat (menit)"
                    description="Maksimal menit sebelum jam pulang"
                    name="early_leave_tolerance_minutes"
                    type="number"
                    wire:model="early_leave_tolerance_minutes"
                    min="0"
                    max="180"
                    required
                />
            </div>

            <flux:separator />

            <div class="space-y-2.5">
                <div>
                    <flux:heading size="sm">Hari Kerja Aktif</flux:heading>
                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Pada hari di luar pilihan ini, tombol absensi di Mobile otomatis dinonaktifkan (NON_WORKING_DAY).</p>
                </div>
                <div class="flex flex-wrap gap-2">
                    @foreach ([1 => 'Senin', 2 => 'Selasa', 3 => 'Rabu', 4 => 'Kamis', 5 => 'Jumat', 6 => 'Sabtu', 7 => 'Minggu'] as $iso => $label)
                        <label class="inline-flex cursor-pointer items-center gap-2 rounded-lg border border-zinc-200 bg-zinc-50 px-3.5 py-2 text-sm font-medium text-zinc-700 transition hover:bg-zinc-100 has-[:checked]:border-zinc-900 has-[:checked]:bg-zinc-900 has-[:checked]:text-white dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200 dark:hover:bg-zinc-700 dark:has-[:checked]:border-white dark:has-[:checked]:bg-white dark:has-[:checked]:text-zinc-900">
                            <input
                                type="checkbox"
                                value="{{ $iso }}"
                                wire:model="work_days"
                                class="rounded border-zinc-300 text-zinc-900 focus:ring-zinc-900 dark:border-zinc-600"
                            />
                            <span>{{ $label }}</span>
                        </label>
                    @endforeach
                </div>
                @error('work_days')
                    <p class="text-xs font-medium text-red-600 dark:text-red-400">{{ $message }}</p>
                @enderror
            </div>
        </div>

        <div class="space-y-5 rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div>
                <flux:heading size="lg">Threshold CNN &amp; Anti-Spoofing</flux:heading>
                <flux:subheading>Ambang batas keputusan ArcFace (cosine similarity), MiniFASNet (FAS), dan SCRFD.</flux:subheading>
            </div>

            <div class="space-y-2.5 rounded-xl border border-zinc-200 bg-zinc-50 p-4 dark:border-zinc-800 dark:bg-zinc-950/60">
                <div class="flex items-center justify-between text-xs font-medium text-zinc-700 dark:text-zinc-300">
                    <span>Simulasi Pita Keputusan Cosine Similarity (0.00 &ndash; 1.00)</span>
                    <span class="font-mono text-zinc-500 dark:text-zinc-400">Soft Reject &lt; Accept</span>
                </div>
                <div class="flex h-4 w-full overflow-hidden rounded-full bg-zinc-200 dark:bg-zinc-800">
                    <div class="bg-red-500 transition-all duration-200" x-bind:style="{ width: pct(tSoft) }" title="REJECT"></div>
                    <div class="bg-amber-400 transition-all duration-200" x-bind:style="{ width: softWidth() }" title="SOFT_REJECT"></div>
                    <div class="bg-emerald-500 transition-all duration-200" x-bind:style="{ width: acceptWidth() }" title="ACCEPT"></div>
                </div>
                <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-zinc-600 dark:text-zinc-400">
                    <span class="inline-flex items-center gap-1.5">
                        <span class="size-2.5 rounded-full bg-red-500"></span>
                        REJECT (&lt; <span class="font-mono font-semibold text-zinc-900 dark:text-zinc-100" x-text="Number(tSoft || 0).toFixed(2)"></span>)
                    </span>
                    <span class="inline-flex items-center gap-1.5">
                        <span class="size-2.5 rounded-full bg-amber-400"></span>
                        SOFT_REJECT (<span class="font-mono font-semibold text-zinc-900 dark:text-zinc-100" x-text="Number(tSoft || 0).toFixed(2)"></span> &ndash; <span class="font-mono font-semibold text-zinc-900 dark:text-zinc-100" x-text="Number(tAccept || 0).toFixed(2)"></span>)
                    </span>
                    <span class="inline-flex items-center gap-1.5">
                        <span class="size-2.5 rounded-full bg-emerald-500"></span>
                        ACCEPT (&ge; <span class="font-mono font-semibold text-zinc-900 dark:text-zinc-100" x-text="Number(tAccept || 0).toFixed(2)"></span>)
                    </span>
                </div>
            </div>

            <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
                <flux:input
                    label="Threshold Accept"
                    description="Default: 0.50 (ArcFace)"
                    name="threshold_accept"
                    type="number"
                    step="0.01"
                    min="0.10"
                    max="0.99"
                    wire:model="threshold_accept"
                    required
                />
                <flux:input
                    label="Threshold Soft Reject"
                    description="Default: 0.30 (harus &lt; Accept)"
                    name="threshold_soft_reject"
                    type="number"
                    step="0.01"
                    min="0.05"
                    max="0.95"
                    wire:model="threshold_soft_reject"
                    required
                />
                <flux:input
                    label="Threshold FAS (MiniFASNet)"
                    description="Default: 0.50 (anti-spoofing)"
                    name="threshold_fas"
                    type="number"
                    step="0.01"
                    min="0.10"
                    max="0.99"
                    wire:model="threshold_fas"
                    required
                />
                <flux:input
                    label="Min Det Score (SCRFD)"
                    description="Default: 0.65 (kualitas deteksi)"
                    name="min_det_score"
                    type="number"
                    step="0.01"
                    min="0.10"
                    max="0.99"
                    wire:model="min_det_score"
                    required
                />
            </div>

            <div class="flex flex-wrap items-center justify-between gap-3 border-t border-zinc-100 pt-4 dark:border-zinc-800">
                <div class="text-xs text-amber-700 dark:text-amber-400" wire:dirty>
                    Ada perubahan yang belum disimpan.
                </div>
                <div class="ms-auto">
                    <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                        <span wire:loading.remove wire:target="save">Simpan Pengaturan</span>
                        <span wire:loading wire:target="save">Menyimpan...</span>
                    </flux:button>
                </div>
            </div>
        </div>
    </form>
</div>
