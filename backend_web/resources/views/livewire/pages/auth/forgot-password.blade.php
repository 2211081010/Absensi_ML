<?php

use Illuminate\Support\Facades\Password;
use Livewire\Attributes\Layout;
use Livewire\Volt\Component;

new #[Layout('layouts.guest')] class extends Component
{
    public string $email = '';

    /**
     * Send a password reset link to the provided email address.
     */
    public function sendPasswordResetLink(): void
    {
        $this->validate([
            'email' => ['required', 'string', 'email'],
        ]);

        $status = Password::sendResetLink(
            $this->only('email')
        );

        if ($status != Password::RESET_LINK_SENT) {
            $this->addError('email', __($status));

            return;
        }

        $this->reset('email');

        session()->flash('status', __($status));
    }
}; ?>

<div class="space-y-6">
    <div class="space-y-1">
        <flux:heading size="lg">Reset Kata Sandi</flux:heading>
        <flux:subheading>Masukkan email akun Anda untuk menerima tautan reset kata sandi.</flux:subheading>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif

    <form wire:submit="sendPasswordResetLink" class="space-y-4">
        <flux:input
            wire:model="email"
            name="email"
            label="Email"
            type="email"
            placeholder="nama@domain.com"
            required
            autofocus
        />

        <div class="flex items-center justify-between gap-3 pt-1">
            <flux:link :href="route('login')" wire:navigate class="text-xs">
                Kembali ke login
            </flux:link>

            <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                Kirim Tautan Reset
            </flux:button>
        </div>
    </form>
</div>
