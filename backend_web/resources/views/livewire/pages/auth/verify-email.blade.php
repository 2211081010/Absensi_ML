<?php

use App\Livewire\Actions\Logout;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Session;
use Livewire\Attributes\Layout;
use Livewire\Volt\Component;

new #[Layout('layouts.guest')] class extends Component
{
    /**
     * Send an email verification notification to the user.
     */
    public function sendVerification(): void
    {
        if (Auth::user()->hasVerifiedEmail()) {
            $this->redirectIntended(default: route('dashboard', absolute: false), navigate: true);

            return;
        }

        Auth::user()->sendEmailVerificationNotification();

        Session::flash('status', 'verification-link-sent');
    }

    /**
     * Log the current user out of the application.
     */
    public function logout(Logout $logout): void
    {
        $logout();

        $this->redirect('/', navigate: true);
    }
}; ?>

<div class="space-y-6">
    <div class="space-y-1">
        <flux:heading size="lg">Verifikasi Email</flux:heading>
        <flux:subheading>
            Silakan verifikasi alamat email Anda melalui tautan yang telah dikirim. Jika belum menerima email, kirim ulang tautan verifikasi di bawah ini.
        </flux:subheading>
    </div>

    @if (session('status') == 'verification-link-sent')
        <flux:callout
            variant="success"
            icon="check-circle"
            heading="Tautan verifikasi baru telah dikirim ke alamat email Anda."
        />
    @endif

    <div class="flex flex-wrap items-center justify-between gap-3 pt-1">
        <flux:button wire:click="sendVerification" variant="primary" wire:loading.attr="disabled">
            Kirim Ulang Email Verifikasi
        </flux:button>

        <flux:button wire:click="logout" variant="ghost">
            Keluar
        </flux:button>
    </div>
</div>
