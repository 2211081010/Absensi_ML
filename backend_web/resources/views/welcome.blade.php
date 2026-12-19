<!DOCTYPE html>
<html lang="{{ str_replace('_', '-', app()->getLocale()) }}">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="csrf-token" content="{{ csrf_token() }}">

        <title>{{ config('app.name', 'Absensi Wajah CNN') }}</title>

        <!-- Fonts -->
        <link rel="preconnect" href="https://fonts.bunny.net">
        <link href="https://fonts.bunny.net/css?family=inter:400,500,600,700&display=swap" rel="stylesheet" />

        <!-- Styles & Scripts -->
        @vite(['resources/css/app.css', 'resources/js/app.js'])
        @fluxAppearance
    </head>
    <body class="min-h-screen bg-zinc-50 font-sans antialiased text-zinc-900 selection:bg-zinc-900 selection:text-white dark:bg-zinc-950 dark:text-zinc-100 dark:selection:bg-white dark:selection:text-zinc-900">
        <div class="flex min-h-screen flex-col">
            <header class="border-b border-zinc-200/80 bg-white/90 backdrop-blur-sm dark:border-zinc-800 dark:bg-zinc-900/90">
                <div class="mx-auto flex max-w-6xl items-center justify-between px-4 py-3.5 sm:px-6">
                    <a href="/" class="flex items-center gap-2.5" wire:navigate>
                        <div class="flex size-9 items-center justify-center rounded-lg bg-zinc-900 text-white shadow-xs dark:bg-white dark:text-zinc-900">
                            <flux:icon name="face-smile" class="size-5" />
                        </div>
                        <div>
                            <div class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Absensi CNN</div>
                            <div class="text-xs text-zinc-500 dark:text-zinc-400">Portal Admin &amp; Supervisor</div>
                        </div>
                    </a>

                    <div class="flex items-center gap-2">
                        @auth
                            <flux:button variant="primary" size="sm" :href="route('dashboard')" wire:navigate icon:trailing="arrow-right">
                                Buka Dashboard
                            </flux:button>
                        @else
                            <flux:button variant="primary" size="sm" :href="route('login')" wire:navigate icon:trailing="arrow-right">
                                Masuk Portal
                            </flux:button>
                        @endauth
                    </div>
                </div>
            </header>

            <main class="flex flex-1 items-center">
                <div class="mx-auto w-full max-w-6xl px-4 py-12 sm:px-6 lg:py-16">
                    <div class="grid items-center gap-10 lg:grid-cols-12">
                        <div class="space-y-6 lg:col-span-7">
                            <div class="inline-flex items-center gap-2 rounded-full border border-zinc-200 bg-white px-3 py-1 text-xs font-medium text-zinc-700 shadow-xs dark:border-zinc-800 dark:bg-zinc-900 dark:text-zinc-300">
                                <span class="size-2 rounded-full bg-emerald-500"></span>
                                Sistem Absensi Pengenalan Wajah &bull; Single-Tenant
                            </div>

                            <h1 class="text-3xl font-bold tracking-tight text-zinc-900 dark:text-white sm:text-4xl lg:text-5xl">
                                Portal Manajemen Absensi Biometrik Berbasis CNN
                            </h1>

                            <p class="max-w-2xl text-base leading-relaxed text-zinc-600 dark:text-zinc-400">
                                Kelola akun karyawan, jadwal kerja, hari libur, ambang batas verifikasi ArcFace &amp; MiniFASNet, serta audit bukti wajah dan antrean review <span class="font-mono text-xs font-semibold text-zinc-800 dark:text-zinc-200">SOFT_REJECT</span> secara terpusat.
                            </p>

                            <div class="flex flex-wrap items-center gap-3 pt-1">
                                @auth
                                    <flux:button variant="primary" :href="route('dashboard')" wire:navigate icon:trailing="arrow-right">
                                        Masuk ke Dashboard
                                    </flux:button>
                                @else
                                    <flux:button variant="primary" :href="route('login')" wire:navigate icon="lock-closed">
                                        Masuk dengan Akun Admin / Supervisor
                                    </flux:button>
                                @endauth
                            </div>

                            <p class="text-xs text-zinc-500 dark:text-zinc-400">
                                Pendaftaran akun publik dinonaktifkan. Pembuatan akun karyawan dan supervisor dilakukan eksklusif oleh Admin.
                            </p>
                        </div>

                        <div class="lg:col-span-5">
                            <div class="space-y-5 rounded-2xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                                <div class="flex items-center justify-between border-b border-zinc-100 pb-4 dark:border-zinc-800">
                                    <div>
                                        <h2 class="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Arsitektur Verifikasi</h2>
                                        <p class="text-xs text-zinc-500 dark:text-zinc-400">Pipeline Hybrid Liveness &amp; CNN Pretrained</p>
                                    </div>
                                    <flux:badge size="sm" variant="pill" color="zinc">API v1</flux:badge>
                                </div>

                                <div class="space-y-3.5 text-sm">
                                    <div class="flex items-start gap-3 rounded-xl border border-zinc-100 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-950/60">
                                        <div class="mt-0.5 flex size-8 shrink-0 items-center justify-center rounded-lg border border-zinc-200 bg-white text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200">
                                            <flux:icon name="shield-check" class="size-4" />
                                        </div>
                                        <div>
                                            <div class="font-medium text-zinc-900 dark:text-zinc-100">Deteksi &amp; Alignment SCRFD</div>
                                            <div class="text-xs text-zinc-500 dark:text-zinc-400">Validasi 1 wajah dengan landmark 5-titik dan skor deteksi terukur.</div>
                                        </div>
                                    </div>

                                    <div class="flex items-start gap-3 rounded-xl border border-zinc-100 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-950/60">
                                        <div class="mt-0.5 flex size-8 shrink-0 items-center justify-center rounded-lg border border-zinc-200 bg-white text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200">
                                            <flux:icon name="identification" class="size-4" />
                                        </div>
                                        <div>
                                            <div class="font-medium text-zinc-900 dark:text-zinc-100">Embedding ArcFace ResNet-50</div>
                                            <div class="text-xs text-zinc-500 dark:text-zinc-400">Representasi 512-D L2-normalized dengan cosine similarity.</div>
                                        </div>
                                    </div>

                                    <div class="flex items-start gap-3 rounded-xl border border-zinc-100 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-950/60">
                                        <div class="mt-0.5 flex size-8 shrink-0 items-center justify-center rounded-lg border border-zinc-200 bg-white text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200">
                                            <flux:icon name="eye" class="size-4" />
                                        </div>
                                        <div>
                                            <div class="font-medium text-zinc-900 dark:text-zinc-100">Hybrid Anti-Spoofing</div>
                                            <div class="text-xs text-zinc-500 dark:text-zinc-400">Active liveness MediaPipe di Mobile + Passive MiniFASNet ONNX di server.</div>
                                        </div>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>
                </div>
            </main>

            <footer class="border-t border-zinc-200/80 bg-white py-4 dark:border-zinc-800 dark:bg-zinc-900">
                <div class="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2 px-4 text-xs text-zinc-500 dark:text-zinc-400 sm:px-6">
                    <span>&copy; {{ date('Y') }} Sistem Absensi Pengenalan Wajah</span>
                    <span>Gateway Laravel &bull; Flux + Livewire</span>
                </div>
            </footer>
        </div>

        @fluxScripts
    </body>
</html>
