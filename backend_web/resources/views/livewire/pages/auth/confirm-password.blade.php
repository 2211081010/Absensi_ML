<?php

use Illuminate\Support\Facades\Auth;
use Illuminate\Validation\ValidationException;
use Livewire\Attributes\Layout;
use Livewire\Volt\Component;

new #[Layout('layouts.guest')] class extends Component
{
    public string $password = '';

    /**
     * Confirm the current user's password.
     */
    public function confirmPassword(): void
    {
        $this->validate([
            'password' => ['required', 'string'],
        ]);

        if (! Auth::guard('web')->validate([
            'email' => Auth::user()->email,
            'password' => $this->password,
        ])) {
            throw ValidationException::withMessages([
                'password' => __('auth.password'),
            ]);
        }

        session(['auth.password_confirmed_at' => time()]);

        $this->redirectIntended(default: route('dashboard', absolute: false), navigate: true);
    }
}; ?>

<div class="space-y-6">
    <div class="space-y-1">
        <flux:heading size="lg">Konfirmasi Kata Sandi</flux:heading>
        <flux:subheading>Ini adalah area aman aplikasi. Masukkan kata sandi Anda untuk melanjutkan.</flux:subheading>
    </div>

    <form wire:submit="confirmPassword" class="space-y-4">
        <flux:input
            wire:model="password"
            name="password"
            label="Kata Sandi"
            type="password"
            viewable
            required
            autocomplete="current-password"
        />

        <div class="flex justify-end pt-1">
            <flux:button type="submit" variant="primary" class="w-full" wire:loading.attr="disabled">
                Konfirmasi
            </flux:button>
        </div>
    </form>
</div>
