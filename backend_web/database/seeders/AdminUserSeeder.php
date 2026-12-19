<?php

namespace Database\Seeders;

use App\Enums\FaceStatus;
use App\Models\User;
use Illuminate\Database\Seeder;

class AdminUserSeeder extends Seeder
{
    public function run(): void
    {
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

        $supervisor = User::firstOrCreate(
            ['email' => 'supervisor@absensi.local'],
            [
                'employee_number' => 'SPV-001',
                'name' => 'Supervisor HR',
                'password' => 'password',
                'face_status' => FaceStatus::UNREGISTERED,
            ],
        );
        $supervisor->syncRoles(['supervisor']);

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
