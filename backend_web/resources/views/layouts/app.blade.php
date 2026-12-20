<!DOCTYPE html>
<html lang="{{ str_replace('_', '-', app()->getLocale()) }}">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="csrf-token" content="{{ csrf_token() }}">

        <title>{{ $title ?? config('app.name', 'Absensi Wajah CNN') }}</title>

        <!-- Fonts -->
        <link rel="preconnect" href="https://fonts.bunny.net">
        <link href="https://fonts.bunny.net/css?family=inter:400,500,600,700&display=swap" rel="stylesheet" />

        <!-- Scripts & Styles -->
        @vite(['resources/css/app.css', 'resources/js/app.js'])
        @fluxAppearance
    </head>
    <body class="min-h-screen bg-zinc-50 font-sans antialiased text-zinc-900 selection:bg-zinc-900 selection:text-white dark:bg-zinc-950 dark:text-zinc-100 dark:selection:bg-white dark:selection:text-zinc-900">
        @php
            $navUser = auth()->user();
            $navIsAdmin = $navUser?->hasRole('admin') ?? false;
            $navRoleLabel = ucfirst((string) ($navUser?->getRoleNames()->first() ?? 'user'));
            $pendingReviewCount = $navIsAdmin
                ? \App\Models\AttendanceEvent::query()
                    ->where('decision', \App\Enums\VerificationDecision::SOFT_REJECT->value)
                    ->count()
                : 0;
        @endphp

        <flux:sidebar sticky collapsible="mobile" class="border-e border-zinc-200 bg-zinc-50 dark:border-zinc-800 dark:bg-zinc-900">
            <flux:sidebar.header>
                <flux:sidebar.brand
                    href="{{ route('dashboard') }}"
                    name="Absensi CNN"
                    wire:navigate
                >
                    <x-slot name="logo">
                        <div class="flex size-8 items-center justify-center rounded-lg bg-zinc-900 text-white shadow-xs dark:bg-white dark:text-zinc-900">
                            <flux:icon name="face-smile" class="size-5" />
                        </div>
                    </x-slot>
                </flux:sidebar.brand>

                <flux:sidebar.collapse class="lg:hidden" />
            </flux:sidebar.header>

            <flux:sidebar.nav>
                <flux:sidebar.group heading="Utama" class="grid">
                    <flux:sidebar.item icon="home" :href="route('dashboard')" :current="request()->routeIs('dashboard')" wire:navigate>
                        Dashboard
                    </flux:sidebar.item>
                </flux:sidebar.group>

                @if ($navIsAdmin)
                    <flux:sidebar.group heading="Manajemen" class="grid">
                        <flux:sidebar.item icon="users" :href="route('admin.users')" :current="request()->routeIs('admin.users')" wire:navigate>
                            Karyawan &amp; Akun
                        </flux:sidebar.item>
                        <flux:sidebar.item icon="cog-6-tooth" :href="route('admin.settings')" :current="request()->routeIs('admin.settings')" wire:navigate>
                            Jadwal &amp; Threshold
                        </flux:sidebar.item>
                        <flux:sidebar.item icon="calendar-days" :href="route('admin.holidays')" :current="request()->routeIs('admin.holidays')" wire:navigate>
                            Hari Libur
                        </flux:sidebar.item>
                    </flux:sidebar.group>
                @endif

                @if ($navIsAdmin)
                    <flux:sidebar.group heading="Biometrik &amp; Audit" class="grid">
                        <flux:sidebar.item icon="identification" :href="route('admin.face-audit')" :current="request()->routeIs('admin.face-audit')" wire:navigate>
                            Audit Wajah
                        </flux:sidebar.item>
                        <flux:sidebar.item
                            icon="shield-exclamation"
                            :href="route('admin.soft-reject-queue')"
                            :current="request()->routeIs('admin.soft-reject-queue')"
                            :badge="$pendingReviewCount > 0 ? $pendingReviewCount : null"
                            badge-color="amber"
                            wire:navigate
                        >
                            Review Queue
                        </flux:sidebar.item>
                    </flux:sidebar.group>

                    <flux:sidebar.group heading="Laporan &amp; Evaluasi" class="grid">
                        <flux:sidebar.item icon="chart-bar" :href="route('admin.reports')" :current="request()->routeIs('admin.reports')" wire:navigate>
                            Laporan Kehadiran
                        </flux:sidebar.item>
                        <flux:sidebar.item icon="arrow-down-tray" :href="route('admin.evaluation-export')" :current="request()->routeIs('admin.evaluation-export')" wire:navigate>
                            Ekspor Evaluasi CSV
                        </flux:sidebar.item>
                    </flux:sidebar.group>
                @endif
            </flux:sidebar.nav>

            <flux:sidebar.spacer />

            <livewire:layout.navigation />
        </flux:sidebar>

        <flux:header class="border-b border-zinc-200 bg-white dark:border-zinc-800 dark:bg-zinc-900 lg:hidden">
            <flux:sidebar.toggle class="lg:hidden" icon="bars-2" inset="left" />

            <div class="flex items-center gap-2">
                <div class="flex size-7 items-center justify-center rounded-md bg-zinc-900 text-white dark:bg-white dark:text-zinc-900">
                    <flux:icon name="face-smile" class="size-4" />
                </div>
                <span class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Absensi CNN</span>
            </div>

            <flux:spacer />

            <flux:dropdown position="top" align="end">
                <flux:profile name="{{ $navUser?->name ?? 'User' }}" avatar:color="auto" />
                <flux:menu class="w-56">
                    <div class="px-2.5 py-1.5 text-xs text-zinc-500 dark:text-zinc-400">
                        <div class="truncate font-medium text-zinc-900 dark:text-zinc-100">{{ $navUser?->email }}</div>
                        <div class="capitalize">{{ $navRoleLabel }}</div>
                    </div>
                    <flux:menu.separator />
                    <flux:menu.item icon="user" :href="route('profile')" wire:navigate>Profil Akun</flux:menu.item>
                    <flux:menu.separator />
                    <form method="POST" action="{{ route('logout') }}" class="w-full">
                        @csrf
                        <flux:menu.item as="button" type="submit" icon="arrow-right-start-on-rectangle" variant="danger" class="w-full">
                            Keluar
                        </flux:menu.item>
                    </form>
                </flux:menu>
            </flux:dropdown>
        </flux:header>

        <flux:main class="flex flex-col">
            <div class="mx-auto w-full max-w-7xl flex-1 space-y-6">
                @if (isset($header))
                    <div class="border-b border-zinc-200/80 pb-4 dark:border-zinc-800">
                        {{ $header }}
                    </div>
                @endif

                {{ $slot }}
            </div>

            <footer class="mx-auto mt-10 w-full max-w-7xl border-t border-zinc-200/80 pt-4 text-xs text-zinc-500 dark:border-zinc-800 dark:text-zinc-400">
                <div class="flex flex-wrap items-center justify-between gap-2">
                    <span>Portal Absensi Pengenalan Wajah &bull; CNN (SCRFD + ArcFace) &amp; Hybrid Liveness</span>
                    <span class="font-mono text-zinc-400 dark:text-zinc-500">Single-Tenant &bull; API v1</span>
                </div>
            </footer>
        </flux:main>

        @fluxScripts
    </body>
</html>
