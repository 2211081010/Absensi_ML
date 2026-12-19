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
        <div class="flex min-h-screen flex-col items-center justify-center px-4 py-10 sm:px-6">
            <div class="w-full max-w-md space-y-6">
                <div class="flex flex-col items-center text-center">
                    <a href="/" wire:navigate class="group flex items-center gap-3">
                        <div class="flex size-11 items-center justify-center rounded-xl bg-zinc-900 text-white shadow-xs transition group-hover:bg-zinc-800 dark:bg-white dark:text-zinc-900 dark:group-hover:bg-zinc-200">
                            <flux:icon name="face-smile" class="size-6" />
                        </div>
                        <div class="text-left">
                            <div class="text-base font-semibold tracking-tight text-zinc-900 dark:text-zinc-100">Absensi CNN</div>
                            <div class="text-xs text-zinc-500 dark:text-zinc-400">Portal Admin &amp; Supervisor</div>
                        </div>
                    </a>
                </div>

                <div class="rounded-2xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900 sm:p-8">
                    {{ $slot }}
                </div>

                <p class="text-center text-xs text-zinc-500 dark:text-zinc-400">
                    Akun dikelola eksklusif oleh Admin. Hubungi administrator jika belum memiliki akses.
                </p>
            </div>
        </div>

        @fluxScripts
    </body>
</html>
