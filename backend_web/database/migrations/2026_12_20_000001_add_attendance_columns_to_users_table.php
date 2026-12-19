<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table): void {
            $table->string('employee_number', 50)->nullable()->unique()->after('id');
            $table->string('face_status', 32)->default('unregistered')->index()->after('password');
            $table->unsignedBigInteger('active_template_id')->nullable()->after('face_status');
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table): void {
            $table->dropColumn(['employee_number', 'face_status', 'active_template_id']);
        });
    }
};
