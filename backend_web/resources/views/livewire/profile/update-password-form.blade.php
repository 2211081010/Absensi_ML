<?php

use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\Rules\Password;
use Illuminate\Validation\ValidationException;
use Livewire\Volt\Component;

new class extends Component
{
    public string $current_password = '';
    public string $password = '';
    public string $password_confirmation = '';

    /**
     * Update the password for the currently authenticated user.
     */
    public function updatePassword(): void
    {
        try {
            $validated = $this->validate([
                'current_password' => ['required', 'string', 'current_password'],
                'password' => ['required', 'string', Password::defaults(), 'confirmed'],
            ]);
        } catch (ValidationException $e) {
            $this->reset('current_password', 'password', 'password_confirmation');

            throw $e;
        }

        Auth::user()->update([
            'password' => Hash::make($validated['password']),
        ]);

        $this->reset('current_password', 'password', 'password_confirmation');

        $this->dispatch('password-updated');
    }
}; ?>

<section class="space-y-5">
    <div>
        <flux:heading size="lg">Perbarui Kata Sandi</flux:heading>
        <flux:subheading>Pastikan akun menggunakan kata sandi yang panjang dan aman.</flux:subheading>
    </div>

    <form wire:submit="updatePassword" class="space-y-4">
        <flux:input
            wire:model="current_password"
            name="current_password"
            label="Kata Sandi Saat Ini"
            type="password"
            viewable
            autocomplete="current-password"
        />

        <flux:input
            wire:model="password"
            name="password"
            label="Kata Sandi Baru"
            type="password"
            viewable
            autocomplete="new-password"
        />

        <flux:input
            wire:model="password_confirmation"
            name="password_confirmation"
            label="Konfirmasi Kata Sandi Baru"
            type="password"
            viewable
            autocomplete="new-password"
        />

        <div class="flex items-center gap-3 pt-1">
            <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                Simpan Kata Sandi
            </flux:button>

            <x-action-message class="text-xs font-medium text-emerald-600" on="password-updated">
                Kata sandi diperbarui.
            </x-action-message>
        </div>
    </form>
</section>
