<?php

use App\Livewire\Actions\Logout;
use Illuminate\Support\Facades\Auth;
use Livewire\Volt\Component;

new class extends Component
{
    public string $password = '';

    /**
     * Delete the currently authenticated user.
     */
    public function deleteUser(Logout $logout): void
    {
        $this->validate([
            'password' => ['required', 'string', 'current_password'],
        ]);

        tap(Auth::user(), $logout(...))->delete();

        $this->redirect('/', navigate: true);
    }
}; ?>

<section class="space-y-4">
    <div>
        <flux:heading size="lg">Hapus Akun</flux:heading>
        <flux:subheading>
            Setelah akun dihapus, seluruh data terkait akun ini akan dihapus secara permanen. Pastikan Anda memahami konsekuensi tindakan ini sebelum melanjutkan.
        </flux:subheading>
    </div>

    <flux:modal.trigger name="confirm-user-deletion">
        <flux:button variant="danger">Hapus Akun</flux:button>
    </flux:modal.trigger>

    <flux:modal name="confirm-user-deletion" class="max-w-md">
        <form wire:submit="deleteUser" class="space-y-5">
            <div>
                <flux:heading size="lg">Konfirmasi Penghapusan Akun</flux:heading>
                <flux:subheading>
                    Masukkan kata sandi Anda untuk mengonfirmasi penghapusan akun secara permanen.
                </flux:subheading>
            </div>

            <flux:input
                wire:model="password"
                name="password"
                label="Kata Sandi"
                type="password"
                placeholder="Masukkan kata sandi Anda"
                viewable
            />

            <div class="flex justify-end gap-2">
                <flux:modal.close>
                    <flux:button variant="ghost">Batal</flux:button>
                </flux:modal.close>
                <flux:button type="submit" variant="danger" wire:loading.attr="disabled">
                    Hapus Permanen
                </flux:button>
            </div>
        </form>
    </flux:modal>
</section>
