<div class="space-y-6">
    <div class="flex flex-wrap items-start justify-between gap-4">
        <div class="space-y-1">
            <flux:heading size="xl">Manajemen Karyawan &amp; Akun</flux:heading>
            <flux:subheading>Pembuatan akun dilakukan eksklusif oleh Admin. Registrasi publik dinonaktifkan.</flux:subheading>
        </div>
        <flux:button variant="primary" icon="plus" wire:click="openCreate">Tambah Akun</flux:button>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif
    @if (session('error'))
        <flux:callout variant="danger" icon="exclamation-triangle" heading="{{ session('error') }}" />
    @endif

    <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Total Akun</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-zinc-900 dark:text-white">{{ $stats['total'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Wajah Aktif (Approved)</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-emerald-700 dark:text-emerald-400">{{ $stats['approved'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Belum / Re-Enroll</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-amber-700 dark:text-amber-400">{{ $stats['pending'] }}</div>
        </div>
        <div class="rounded-xl border border-zinc-200 bg-white px-4 py-3.5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
            <div class="text-xs font-medium text-zinc-500 dark:text-zinc-400">Dinonaktifkan</div>
            <div class="mt-1 text-xl font-bold tabular-nums text-red-700 dark:text-red-400">{{ $stats['disabled'] }}</div>
        </div>
    </div>

    <div data-table-card class="scroll-mt-4 rounded-xl border border-zinc-200 bg-white shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
        <div class="flex flex-wrap items-center justify-between gap-3 border-b border-zinc-100 p-4 dark:border-zinc-800">
            <div class="flex flex-wrap items-center gap-3">
                <div class="w-full sm:w-72">
                    <flux:input
                        icon="magnifying-glass"
                        placeholder="Cari nama, email, atau NIK..."
                        wire:model.live.debounce.300ms="search"
                        clearable
                    />
                </div>
                <div class="w-full sm:w-40">
                    <flux:select wire:model.live="roleFilter">
                        <option value="">Semua Role</option>
                        <option value="admin">Admin</option>
                        <option value="employee">Employee</option>
                    </flux:select>
                </div>
                <div class="w-full sm:w-48">
                    <flux:select wire:model.live="faceStatusFilter">
                        <option value="">Semua Status Wajah</option>
                        <option value="approved">Approved</option>
                        <option value="unregistered">Unregistered</option>
                        <option value="reenroll_required">Re-Enroll Required</option>
                        <option value="disabled">Disabled</option>
                    </flux:select>
                </div>
            </div>

            @if ($search !== '' || $roleFilter !== '' || $faceStatusFilter !== '')
                <flux:button size="sm" variant="ghost" icon="x-mark" wire:click="resetFilters">
                    Reset Filter
                </flux:button>
            @endif
        </div>

        <div class="overflow-x-auto">
            <table class="min-w-full divide-y divide-zinc-200 text-sm dark:divide-zinc-800">
                <thead class="bg-zinc-50 text-left text-xs font-semibold uppercase tracking-wider text-zinc-500 dark:bg-zinc-950/60 dark:text-zinc-400">
                    <tr>
                        <th class="px-5 py-3">NIK</th>
                        <th class="px-5 py-3">Pengguna</th>
                        <th class="px-5 py-3">Role</th>
                        <th class="px-5 py-3">Status Wajah</th>
                        <th class="px-5 py-3 text-right">Aksi</th>
                    </tr>
                </thead>
                <tbody
                    class="divide-y divide-zinc-100 bg-white transition-opacity dark:divide-zinc-800 dark:bg-zinc-900"
                    wire:loading.class="opacity-50 pointer-events-none"
                    wire:target="search,roleFilter,faceStatusFilter,resetFilters,previousPage,nextPage,gotoPage,setPage,perPage"
                >
                    @forelse ($users as $user)
                        @php
                            $roleName = $user->getRoleNames()->first() ?? 'employee';
                            $roleColor = $roleName === 'admin' ? 'blue' : 'zinc';
                            $faceValue = $user->face_status?->value ?? 'unregistered';
                            $faceColor = match ($faceValue) {
                                'approved' => 'green',
                                'reenroll_required' => 'amber',
                                'disabled' => 'red',
                                default => 'zinc',
                            };
                            $faceLabel = match ($faceValue) {
                                'approved' => 'Approved',
                                'reenroll_required' => 'Perlu Re-Enroll',
                                'disabled' => 'Disabled',
                                'unregistered' => 'Belum Terdaftar',
                                default => $faceValue,
                            };
                        @endphp
                        <tr wire:key="user-row-{{ $user->id }}" class="transition hover:bg-zinc-50/80 dark:hover:bg-zinc-800/50">
                            <td class="whitespace-nowrap px-5 py-3.5 font-mono text-xs text-zinc-600 dark:text-zinc-400">
                                {{ $user->employee_number ?? '-' }}
                            </td>
                            <td class="px-5 py-3.5">
                                <div class="flex items-center gap-3">
                                    <flux:avatar name="{{ $user->name }}" color="auto" size="sm" />
                                    <div class="min-w-0">
                                        <div class="truncate font-medium text-zinc-900 dark:text-zinc-100">
                                            {{ $user->name }}
                                            @if ($user->id === auth()->id())
                                                <span class="ml-1 text-xs font-normal text-zinc-400 dark:text-zinc-500">(Anda)</span>
                                            @endif
                                        </div>
                                        <div class="truncate text-xs text-zinc-500 dark:text-zinc-400">{{ $user->email }}</div>
                                    </div>
                                </div>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $roleColor }}">
                                    {{ ucfirst($roleName) }}
                                </flux:badge>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5">
                                <flux:badge size="sm" variant="pill" color="{{ $faceColor }}">
                                    {{ $faceLabel }}
                                </flux:badge>
                            </td>
                            <td class="whitespace-nowrap px-5 py-3.5 text-right">
                                <div class="inline-flex items-center gap-1.5">
                                    <flux:button size="xs" icon="pencil-square" wire:click="openEdit({{ $user->id }})">
                                        Edit
                                    </flux:button>
                                    @if ($user->id !== auth()->id())
                                        <flux:button size="xs" variant="danger" icon="trash" wire:click="confirmDelete({{ $user->id }})">
                                            Hapus
                                        </flux:button>
                                    @endif
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="5" class="px-5 py-12 text-center">
                                <div class="mx-auto max-w-sm space-y-2">
                                    <p class="text-sm font-medium text-zinc-700 dark:text-zinc-200">Tidak ada data karyawan yang sesuai</p>
                                    <p class="text-xs text-zinc-500 dark:text-zinc-400">Coba ubah kata kunci pencarian atau reset filter untuk melihat semua akun.</p>
                                    @if ($search !== '' || $roleFilter !== '' || $faceStatusFilter !== '')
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
            :paginator="$users"
            :per-page-options="$this->perPageOptions()"
            item-label="karyawan"
        />
    </div>

    <flux:modal wire:model="showForm" class="w-full max-w-xl">
        <form wire:submit="save" class="space-y-5">
            <div>
                <flux:heading size="lg">{{ $editingId ? 'Edit Akun Pengguna' : 'Buat Akun Baru' }}</flux:heading>
                <flux:subheading>
                    {{ $editingId ? 'Perbarui profil, peran akses, atau atur ulang kata sandi akun.' : 'Akun baru akan memulai dengan status wajah Belum Terdaftar.' }}
                </flux:subheading>
            </div>

            <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <flux:input
                    label="NIK / Employee Number"
                    name="employee_number"
                    wire:model="employee_number"
                    placeholder="EMP-002"
                />

                <flux:select label="Role Akses" name="role" wire:model="role">
                    <option value="employee">Employee (Mobile)</option>
                    <option value="admin">Admin (All Access)</option>
                </flux:select>

                <div class="sm:col-span-2">
                    <flux:input
                        label="Nama Lengkap"
                        name="name"
                        wire:model="name"
                        placeholder="Nama lengkap karyawan"
                        required
                    />
                </div>

                <div class="sm:col-span-2">
                    <flux:input
                        label="Alamat Email"
                        name="email"
                        type="email"
                        wire:model="email"
                        placeholder="nama@perusahaan.com"
                        required
                    />
                </div>

                <div class="sm:col-span-2">
                    <flux:input
                        label="{{ $editingId ? 'Kata Sandi Baru (Opsional)' : 'Kata Sandi' }}"
                        name="password"
                        type="password"
                        wire:model="password"
                        placeholder="{{ $editingId ? 'Kosongkan jika tidak ingin mengubah' : 'Minimal 6 karakter' }}"
                        viewable
                    />
                </div>
            </div>

            <div class="flex justify-end gap-2 border-t border-zinc-100 pt-4 dark:border-zinc-800">
                <flux:modal.close>
                    <flux:button type="button" variant="ghost">Batal</flux:button>
                </flux:modal.close>
                <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                    <span wire:loading.remove wire:target="save">Simpan Akun</span>
                    <span wire:loading wire:target="save">Menyimpan...</span>
                </flux:button>
            </div>
        </form>
    </flux:modal>

    <flux:modal wire:model="showDeleteModal" class="w-full max-w-md">
        <div class="space-y-4">
            <div>
                <flux:heading size="lg">Hapus Akun Pengguna</flux:heading>
                <flux:subheading>
                    Anda yakin ingin menghapus akun <span class="font-semibold text-zinc-900 dark:text-zinc-100">{{ $deletingName }}</span>? Tindakan ini akan menghapus akses login pengguna tersebut.
                </flux:subheading>
            </div>

            <div class="flex justify-end gap-2 pt-2">
                <flux:modal.close>
                    <flux:button variant="ghost">Batal</flux:button>
                </flux:modal.close>
                <flux:button variant="danger" wire:click="deleteConfirmed" wire:loading.attr="disabled">
                    Ya, Hapus Akun
                </flux:button>
            </div>
        </div>
    </flux:modal>
</div>
