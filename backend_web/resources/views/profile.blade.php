<x-app-layout>
    <div class="space-y-6">
        <div>
            <flux:heading size="xl">Profil &amp; Keamanan Akun</flux:heading>
            <flux:subheading>Kelola informasi profil, kata sandi, dan pengaturan akun Anda.</flux:subheading>
        </div>

        <div class="grid grid-cols-1 gap-6 lg:grid-cols-2">
            <div class="rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                <livewire:profile.update-profile-information-form />
            </div>

            <div class="rounded-xl border border-zinc-200 bg-white p-6 shadow-xs dark:border-zinc-800 dark:bg-zinc-900">
                <livewire:profile.update-password-form />
            </div>
        </div>

        <div class="rounded-xl border border-red-200 bg-white p-6 shadow-xs dark:border-red-900/60 dark:bg-zinc-900">
            <div class="max-w-2xl">
                <livewire:profile.delete-user-form />
            </div>
        </div>
    </div>
</x-app-layout>
