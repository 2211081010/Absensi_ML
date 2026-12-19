<?php

use Illuminate\Auth\Events\PasswordReset;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Password;
use Illuminate\Support\Facades\Session;
use Illuminate\Support\Str;
use Illuminate\Validation\Rules;
use Livewire\Attributes\Layout;
use Livewire\Attributes\Locked;
use Livewire\Volt\Component;

new #[Layout('layouts.guest')] class extends Component
{
    #[Locked]
    public string $token = '';
    public string $email = '';
    public string $password = '';
    public string $password_confirmation = '';

    /**
     * Mount the component.
     */
    public function mount(string $token): void
    {
        $this->token = $token;

        $this->email = request()->string('email');
    }

    /**
     * Reset the password for the given user.
     */
    public function resetPassword(): void
    {
        $this->validate([
            'token' => ['required'],
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'string', 'confirmed', Rules\Password::defaults()],
        ]);

        $status = Password::reset(
            $this->only('email', 'password', 'password_confirmation', 'token'),
            function ($user) {
                $user->forceFill([
                    'password' => Hash::make($this->password),
                    'remember_token' => Str::random(60),
                ])->save();

                event(new PasswordReset($user));
            }
        );

        if ($status != Password::PASSWORD_RESET) {
            $this->addError('email', __($status));

            return;
        }

        Session::flash('status', __($status));

        $this->redirectRoute('login', navigate: true);
    }
}; ?>

<div class="space-y-6">
    <div class="space-y-1">
        <flux:heading size="lg">Buat Kata Sandi Baru</flux:heading>
        <flux:subheading>Masukkan email dan kata sandi baru untuk akun Anda.</flux:subheading>
    </div>

    <form wire:submit="resetPassword" class="space-y-4">
        <flux:input
            wire:model="email"
            name="email"
            label="Email"
            type="email"
            required
            autofocus
            autocomplete="username"
        />

        <flux:input
            wire:model="password"
            name="password"
            label="Kata Sandi Baru"
            type="password"
            viewable
            required
            autocomplete="new-password"
        />

        <flux:input
            wire:model="password_confirmation"
            name="password_confirmation"
            label="Konfirmasi Kata Sandi"
            type="password"
            viewable
            required
            autocomplete="new-password"
        />

        <div class="flex justify-end pt-1">
            <flux:button type="submit" variant="primary" class="w-full" wire:loading.attr="disabled">
                Simpan Kata Sandi
            </flux:button>
        </div>
    </form>
</div>
