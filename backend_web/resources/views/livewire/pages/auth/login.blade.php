<?php

use App\Livewire\Forms\LoginForm;
use Illuminate\Support\Facades\Session;
use Livewire\Attributes\Layout;
use Livewire\Volt\Component;

new #[Layout('layouts.guest')] class extends Component
{
    public LoginForm $form;

    /**
     * Handle an incoming authentication request.
     */
    public function login(): void
    {
        $this->validate();

        $this->form->authenticate();

        Session::regenerate();

        $this->redirectIntended(default: route('dashboard', absolute: false), navigate: true);
    }
}; ?>

<div class="space-y-6">
    <div class="space-y-1">
        <flux:heading size="lg">Masuk ke Portal</flux:heading>
        <flux:subheading>Gunakan email dan kata sandi akun Admin atau Supervisor Anda.</flux:subheading>
    </div>

    @if (session('status'))
        <flux:callout variant="success" icon="check-circle" heading="{{ session('status') }}" />
    @endif

    <form wire:submit="login" class="space-y-4">
        <flux:input
            wire:model="form.email"
            name="form.email"
            label="Email"
            type="email"
            placeholder="admin@absensi.local"
            required
            autofocus
            autocomplete="username"
        />

        <flux:input
            wire:model="form.password"
            name="form.password"
            label="Kata Sandi"
            type="password"
            placeholder="Masukkan kata sandi"
            viewable
            required
            autocomplete="current-password"
        />

        <div class="flex items-center justify-between pt-1">
            <flux:checkbox wire:model="form.remember" label="Ingat saya" />

            @if (Route::has('password.request'))
                <flux:link :href="route('password.request')" wire:navigate class="text-xs">
                    Lupa kata sandi?
                </flux:link>
            @endif
        </div>

        <flux:button type="submit" variant="primary" class="w-full" wire:loading.attr="disabled">
            <span wire:loading.remove wire:target="login">Masuk</span>
            <span wire:loading wire:target="login">Memverifikasi...</span>
        </flux:button>
    </form>
</div>
