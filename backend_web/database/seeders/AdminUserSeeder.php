<?php

namespace Database\Seeders;

use App\Enums\FaceStatus;
use App\Models\User;
use Illuminate\Database\Seeder;

class AdminUserSeeder extends Seeder
{
    public function run(): void
    {
        // Hapus akun demo legacy bila sempat dibuat pada seed sebelumnya.
        User::query()->where('email', 'supervisor@absensi.local')->delete();

        $admin = User::firstOrCreate(
            ['email' => 'admin@absensi.local'],
            [
                'employee_number' => 'ADM-001',
                'name' => 'Administrator',
                'password' => 'password',
                'face_status' => FaceStatus::UNREGISTERED,
            ],
        );
        $admin->syncRoles(['admin']);

        $employee = User::firstOrCreate(
            ['email' => 'karyawan@absensi.local'],
            [
                'employee_number' => 'EMP-001',
                'name' => 'Karyawan Demo',
                'password' => 'password',
                'face_status' => FaceStatus::UNREGISTERED,
            ],
        );
        $employee->syncRoles(['employee']);
    }
}
