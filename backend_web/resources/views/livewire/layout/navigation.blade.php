<?php

use App\Livewire\Actions\Logout;
use Livewire\Volt\Component;

new class extends Component
{
    public function logout(Logout $logout): void
    {
        $logout();

        $this->redirect('/', navigate: true);
    }
}; ?>

<div class="space-y-2">
    @php
        $user = auth()->user();
        $isAdmin = $user?->hasRole('admin') ?? false;
        $roleLabel = ucfirst((string) ($user?->getRoleNames()->first() ?? 'user'));
    @endphp

    <flux:dropdown position="top" align="start" class="w-full max-lg:hidden">
        <flux:sidebar.profile name="{{ $user?->name ?? 'User' }}" avatar:color="auto" />

        <flux:menu class="w-60">
            <div class="px-2.5 py-2 text-xs text-zinc-500 dark:text-zinc-400">
                <div class="truncate font-semibold text-zinc-900 dark:text-zinc-100">{{ $user?->name }}</div>
                <div class="truncate">{{ $user?->email }}</div>
                <div class="mt-1.5">
                    <flux:badge size="sm" variant="pill">{{ $roleLabel }}</flux:badge>
                </div>
            </div>
            <flux:menu.separator />
            <div class="px-2 py-1.5">
                <div class="mb-1 text-[11px] font-medium text-zinc-500 dark:text-zinc-400">Tampilan</div>
                <flux:radio.group x-data variant="segmented" size="sm" x-model="$flux.appearance">
                    <flux:radio value="light" icon="sun">Terang</flux:radio>
                    <flux:radio value="dark" icon="moon">Gelap</flux:radio>
                </flux:radio.group>
            </div>
            <flux:menu.separator />
            <flux:menu.item icon="user" :href="route('profile')" wire:navigate>
                Profil Akun
            </flux:menu.item>
            <flux:menu.separator />
            <flux:menu.item as="button" wire:click="logout" icon="arrow-right-start-on-rectangle" variant="danger" class="w-full">
                Keluar
            </flux:menu.item>
        </flux:menu>
    </flux:dropdown>
</div>
