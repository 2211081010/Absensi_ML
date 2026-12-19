<?php

use App\Models\User;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Session;
use Illuminate\Validation\Rule;
use Livewire\Volt\Component;

new class extends Component
{
    public string $name = '';
    public string $email = '';

    /**
     * Mount the component.
     */
    public function mount(): void
    {
        $this->name = Auth::user()->name;
        $this->email = Auth::user()->email;
    }

    /**
     * Update the profile information for the currently authenticated user.
     */
    public function updateProfileInformation(): void
    {
        $user = Auth::user();

        $validated = $this->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'string', 'lowercase', 'email', 'max:255', Rule::unique(User::class)->ignore($user->id)],
        ]);

        $user->fill($validated);

        if ($user->isDirty('email')) {
            $user->email_verified_at = null;
        }

        $user->save();

        $this->dispatch('profile-updated', name: $user->name);
    }

    /**
     * Send an email verification notification to the current user.
     */
    public function sendVerification(): void
    {
        $user = Auth::user();

        if ($user->hasVerifiedEmail()) {
            $this->redirectIntended(default: route('dashboard', absolute: false));

            return;
        }

        $user->sendEmailVerificationNotification();

        Session::flash('status', 'verification-link-sent');
    }
}; ?>

<section class="space-y-5">
    <div>
        <flux:heading size="lg">Informasi Profil</flux:heading>
        <flux:subheading>Perbarui nama tampilan dan alamat email akun Anda.</flux:subheading>
    </div>

    <form wire:submit="updateProfileInformation" class="space-y-4">
        <flux:input
            wire:model="name"
            name="name"
            label="Nama Lengkap"
            type="text"
            required
            autofocus
            autocomplete="name"
        />

        <flux:input
            wire:model="email"
            name="email"
            label="Alamat Email"
            type="email"
            required
            autocomplete="username"
        />

        @if (auth()->user() instanceof \Illuminate\Contracts\Auth\MustVerifyEmail && ! auth()->user()->hasVerifiedEmail())
            <div class="rounded-lg border border-amber-200 bg-amber-50 p-3 text-xs text-amber-800 space-y-2">
                <p>Alamat email Anda belum terverifikasi.</p>
                <flux:button size="xs" variant="ghost" wire:click.prevent="sendVerification">
                    Kirim ulang email verifikasi
                </flux:button>

                @if (session('status') === 'verification-link-sent')
                    <p class="font-medium text-emerald-700">
                        Tautan verifikasi baru telah dikirim ke email Anda.
                    </p>
                @endif
            </div>
        @endif

        <div class="flex items-center gap-3 pt-1">
            <flux:button type="submit" variant="primary" wire:loading.attr="disabled">
                Simpan Profil
            </flux:button>

            <x-action-message class="text-xs font-medium text-emerald-600" on="profile-updated">
                Tersimpan.
            </x-action-message>
        </div>
    </form>
</section>
