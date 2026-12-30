<div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <flux:heading size="xl">Hari Libur Nasional &amp; Custom</flux:heading>
            <flux:subheading>Pada tanggal libur aktif, fitur absensi di aplikasi Mobile otomatis dinonaktifkan.</flux:subheading>
        </div>

        <flux:button variant="primary" icon="plus" wire:click="openCreate">Tambah Hari Libur</flux:button>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif

    <div data-table-card class="scroll-mt-4 rounded-xl border border-zinc-200 bg-white shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
        <div class="flex flex-wrap items-center justify-between gap-3 border-b border-zinc-100 p-4 dark:border-zinc-800">
            <div class="flex flex-wrap items-center gap-3">
                <div class="w-full sm:w-64">
                    <flux:input
                        icon="magnifying-glass"
                        placeholder="Cari nama hari libur..."
                        wire:model.live.debounce.300ms="search"
                        clearable
                    />
                </div>
                <div class="w-full sm:w-40">
                    <flux:select wire:model.live="typeFilter">
                        <option value="">Semua Jenis</option>
                        <option value="national">Nasional</option>
                        <option value="custom">Custom</option>
                    </flux:select>
                </div>
                <div class="w-full sm:w-36">
                    <flux:select wire:model.live="yearFilter">
                        <option value="">Semua Tahun</option>
                        @foreach ($availableYears as $yr)
                            <option value="{{ $yr }}">{{ $yr }}</option>
                        @endforeach
                    </flux:select>
                </div>
            </div>

            @if ($search !== '' || $typeFilter !== '' || $yearFilter !== '')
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
                        <th class="px-5 py-3">Nama Libur</th>
                        <th class="px-5 py-3">Jenis</th>
                        <th class="px-5 py-3">Status</th>
                        <th class="px-5 py-3 text-right">Aksi</th>
                    </tr>
                </thead>
                <tbody
                    class="divide-y divide-zinc-100 bg-white transition-opacity dark:divide-zinc-800 dark:bg-zinc-900"
                    wire:loading.class="opacity-50 pointer-events-none"
                    wire:target="search,typeFilter,yearFilter,resetFilters,previousPage,nextPage,gotoPage,setPage,perPage"
                >
                    @forelse ($holidays as $holiday)
                        @php
                            $isUpcoming = $holiday->date->isToday() || $holiday->date->isFuture();
                        @endphp
                        <tr wire:key="holiday-row-{{ $holiday->id }}" class="transition hover:bg-zinc-50/80 dark:hover:bg-zinc-800/50">
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <div class="font-medium text-zinc-900 dark:text-zinc-100">
                                    {{ $holiday->date->locale('id')->translatedFormat('l, d M Y') }}
                                </div>
                                <div class="font-mono text-xs tabular-nums text-zinc-500 dark:text-zinc-400">
                                    {{ $holiday->date->toDateString() }}
                                    @if ($holiday->date->isToday())
                                        <span class="ml-1 font-sans font-semibold text-amber-700 dark:text-amber-400">&bull; Hari Ini</span>
                                    @elseif ($isUpcoming)
                                        <span class="ml-1 font-sans text-emerald-700 dark:text-emerald-400">&bull; Mendatang</span>
                                    @endif
                                </div>
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="font-medium text-zinc-900 dark:text-zinc-100">{{ $holiday->name }}</div>
                                @if ($holiday->creator)
                                    <div class="text-xs text-zinc-500 dark:text-zinc-400">Oleh {{ $holiday->creator->name }}</div>
                                @endif
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $holiday->type->value === 'national' ? 'blue' : 'zinc' }}">
                                    {{ $holiday->type->value === 'national' ? 'Nasional' : 'Custom' }}
                                </flux:badge>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $holiday->is_active ? 'green' : 'zinc' }}">
                                    {{ $holiday->is_active ? 'Aktif' : 'Nonaktif' }}
                                </flux:badge>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 text-right">
                                <div class="inline-flex items-center gap-1.5">
                                    <flux:button size="xs" wire:click="toggleActive({{ $holiday->id }})">
                                        {{ $holiday->is_active ? 'Nonaktifkan' : 'Aktifkan' }}
                                    </flux:button>
                                    <flux:button size="xs" icon="pencil-square" wire:click="openEdit({{ $holiday->id }})">
                                        Edit
                                    </flux:button>
                                    <flux:button size="xs" variant="danger" icon="trash" wire:click="confirmDelete({{ $holiday->id }})">
                                        Hapus
                                    </flux:button>
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="5" class="px-5 py-12 text-center">
                                <div class="mx-auto max-w-sm space-y-2">
                                    <p class="text-sm font-medium text-zinc-700 dark:text-zinc-200">Belum ada hari libur terdaftar</p>
                                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Tambahkan hari libur nasional atau custom agar sistem menonaktifkan absensi otomatis pada tanggal tersebut.</p>
                                    @if ($search !== '' || $typeFilter !== '' || $yearFilter !== '')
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
            :paginator="$holidays"
            :per-page-options="$this->perPageOptions()"
            item-label="hari libur"
        />
    </div>

    <flux:modal wire:model="showForm" class="w-full max-w-lg">
        <form wire:submit="save" class="space-y-5">
            <div>
                <flux:heading size="lg">{{ $editingId ? 'Edit Hari Libur' : 'Tambah Hari Libur' }}</flux:heading>
                <flux:subheading>Tentukan tanggal, keterangan, dan jenis hari libur.</flux:subheading>
            </div>

            <div class="space-y-4">
                <flux:input label="Tanggal" name="date" type="date" wire:model="date" required />
                <flux:input label="Keterangan" name="name" wire:model="name" placeholder="Contoh: Hari Raya Idul Fitri / Cuti Bersama" required />
                <flux:select label="Jenis Libur" name="type" wire:model="type">
                    <option value="national">Nasional</option>
                    <option value="custom">Custom</option>
                </flux:select>
            </div>

            <div class="flex justify-end gap-2 border-t border-zinc-100 pt-4 dark:border-zinc-800">
                <flux:modal.close>
                    <flux:button type="button" variant="ghost">Batal</flux:button>
                </flux:modal.close>
                <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                    <span wire:loading.remove wire:target="save">Simpan</span>
                    <span wire:loading wire:target="save">Menyimpan...</span>
                </flux:button>
            </div>
        </form>
    </flux:modal>

    <flux:modal wire:model="showDeleteModal" class="w-full max-w-md">
        <div class="space-y-4">
            <div>
                <flux:heading size="lg">Hapus Hari Libur</flux:heading>
                <flux:subheading>
                    Anda yakin ingin menghapus <span class="font-semibold text-zinc-900 dark:text-zinc-100">{{ $deletingName }}</span>?
                </flux:subheading>
            </div>
            <div class="flex justify-end gap-2 pt-2">
                <flux:modal.close>
                    <flux:button variant="ghost">Batal</flux:button>
                </flux:modal.close>
                <flux:button variant="danger" wire:click="deleteConfirmed" wire:loading.attr="disabled">
                    Ya, Hapus
                </flux:button>
            </div>
        </div>
    </flux:modal>
</div>
