<?php

namespace Tests\Feature;

use App\Models\User;
use Database\Seeders\AdminUserSeeder;
use Database\Seeders\RoleSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Livewire\Volt\Volt;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class RolePolicyTest extends TestCase
{
    use RefreshDatabase;

    public function test_role_and_admin_seeders_only_maintain_admin_and_employee(): void
    {
        Role::create(['name' => 'supervisor', 'guard_name' => 'web']);
        User::factory()->create(['email' => 'supervisor@absensi.local']);

        $this->seed(RoleSeeder::class);
        $this->seed(AdminUserSeeder::class);

        $this->assertDatabaseHas('roles', ['name' => 'admin']);
        $this->assertDatabaseHas('roles', ['name' => 'employee']);
        $this->assertDatabaseMissing('roles', ['name' => 'supervisor']);
        $this->assertDatabaseMissing('users', ['email' => 'supervisor@absensi.local']);
    }

    public function test_employee_cannot_login_on_web_portal(): void
    {
        $this->seed(RoleSeeder::class);

        $employee = User::factory()->create();
        $employee->assignRole('employee');

        $component = Volt::test('pages.auth.login')
            ->set('form.email', $employee->email)
            ->set('form.password', 'password')
            ->call('login');

        $component
            ->assertHasErrors('form.email')
            ->assertNoRedirect();

        $this->assertGuest();
    }

    public function test_employee_cannot_access_admin_routes_while_admin_can(): void
    {
        $this->seed(RoleSeeder::class);

        $employee = User::factory()->create();
        $employee->assignRole('employee');

        $this->actingAs($employee)->get('/admin/users')->assertForbidden();
        $this->actingAs($employee)->get('/admin/soft-reject-queue')->assertForbidden();

        $admin = User::factory()->create();
        $admin->assignRole('admin');

        $this->actingAs($admin)->get('/admin/users')->assertOk();
        $this->actingAs($admin)->get('/admin/settings')->assertOk();
        $this->actingAs($admin)->get('/admin/holidays')->assertOk();
        $this->actingAs($admin)->get('/admin/face-audit')->assertOk();
        $this->actingAs($admin)->get('/admin/soft-reject-queue')->assertOk();
    }
}
