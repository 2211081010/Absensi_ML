<?php

namespace App\Livewire\Admin;

use App\Enums\FaceStatus;
use App\Livewire\Concerns\WithTablePagination;
use App\Models\User;
use Illuminate\Validation\Rule;
use Livewire\Attributes\Layout;
use Livewire\Component;

#[Layout('layouts.app')]
class Users extends Component
{
    use WithTablePagination;

    public string $search = '';

    public string $roleFilter = '';

    public string $faceStatusFilter = '';

    public bool $showForm = false;

    public ?int $editingId = null;

    public bool $showDeleteModal = false;

    public ?int $deletingId = null;

    public string $deletingName = '';

    public string $employee_number = '';

    public string $name = '';

    public string $email = '';

    public string $role = 'employee';

    public string $password = '';

    public function updatingSearch(): void
    {
        $this->resetPage();
    }

    public function updatingRoleFilter(): void
    {
        $this->resetPage();
    }

    public function updatingFaceStatusFilter(): void
    {
        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $this->reset(['search', 'roleFilter', 'faceStatusFilter']);
        $this->resetPage();
    }

    public function openCreate(): void
    {
        $this->resetForm();
        $this->showForm = true;
    }

    public function openEdit(int $userId): void
    {
        $user = User::query()->findOrFail($userId);
        $this->resetValidation();
        $this->editingId = $user->id;
        $this->employee_number = (string) ($user->employee_number ?? '');
        $this->name = $user->name;
        $this->email = $user->email;
        $this->role = (string) ($user->getRoleNames()->first() ?? 'employee');
        $this->password = '';
        $this->showForm = true;
    }

    public function save(): void
    {
        $validated = $this->validate([
            'employee_number' => [
                'nullable',
                'string',
                'max:50',
                Rule::unique('users', 'employee_number')->ignore($this->editingId),
            ],
            'name' => ['required', 'string', 'max:255'],
            'email' => [
                'required',
                'email',
                'max:255',
                Rule::unique('users', 'email')->ignore($this->editingId),
            ],
            'role' => ['required', 'in:admin,employee'],
            'password' => [$this->editingId ? 'nullable' : 'required', 'string', 'min:6'],
        ]);

        if ($this->editingId) {
            $user = User::query()->findOrFail($this->editingId);
            $user->fill([
                'employee_number' => $validated['employee_number'] ?: null,
                'name' => $validated['name'],
                'email' => $validated['email'],
            ]);
            if (! empty($validated['password'])) {
                $user->password = $validated['password'];
            }
            $user->save();
            $user->syncRoles([$validated['role']]);
            session()->flash('status', 'Data karyawan berhasil diperbarui.');
        } else {
            $user = User::query()->create([
                'employee_number' => $validated['employee_number'] ?: null,
                'name' => $validated['name'],
                'email' => $validated['email'],
                'password' => $validated['password'],
                'face_status' => FaceStatus::UNREGISTERED,
            ]);
            $user->syncRoles([$validated['role']]);
            session()->flash('status', 'Akun baru berhasil dibuat.');
        }

        $this->resetForm();
    }

    public function confirmDelete(int $userId): void
    {
        $user = User::query()->findOrFail($userId);

        if ($user->id === auth()->id()) {
            session()->flash('error', 'Tidak dapat menghapus akun yang sedang login.');

            return;
        }

        $this->deletingId = $user->id;
        $this->deletingName = $user->name;
        $this->showDeleteModal = true;
    }

    public function deleteConfirmed(): void
    {
        if (! $this->deletingId) {
            return;
        }

        $this->deleteUser($this->deletingId);
        $this->reset(['showDeleteModal', 'deletingId', 'deletingName']);
    }

    public function deleteUser(int $userId): void
    {
        if ($userId === auth()->id()) {
            session()->flash('error', 'Tidak dapat menghapus akun yang sedang login.');

            return;
        }

        User::query()->findOrFail($userId)->delete();
        session()->flash('status', 'Akun berhasil dihapus.');
    }

    private function resetForm(): void
    {
        $this->reset(['showForm', 'editingId', 'employee_number', 'name', 'email', 'password']);
        $this->role = 'employee';
        $this->resetValidation();
    }

    public function render()
    {
        $users = $this->paginateQuery(
            User::query()
                ->with('roles')
                ->when($this->search !== '', function ($query): void {
                    $term = '%'.mb_strtolower(trim($this->search)).'%';
                    $query->where(function ($sub) use ($term): void {
                        $sub->whereRaw('LOWER(name) LIKE ?', [$term])
                            ->orWhereRaw('LOWER(email) LIKE ?', [$term])
                            ->orWhereRaw("LOWER(COALESCE(employee_number, '')) LIKE ?", [$term]);
                    });
                })
                ->when($this->roleFilter !== '', function ($query): void {
                    $query->role($this->roleFilter);
                })
                ->when($this->faceStatusFilter !== '', function ($query): void {
                    $query->where('face_status', $this->faceStatusFilter);
                })
                ->orderByDesc('id')
        );

        $stats = [
            'total' => User::query()->count(),
            'approved' => User::query()->where('face_status', FaceStatus::APPROVED->value)->count(),
            'pending' => User::query()->whereIn('face_status', [FaceStatus::UNREGISTERED->value, FaceStatus::REENROLL_REQUIRED->value])->count(),
            'disabled' => User::query()->where('face_status', FaceStatus::DISABLED->value)->count(),
        ];

        return view('livewire.admin.users', [
            'users' => $users,
            'stats' => $stats,
        ]);
    }
}
