<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('attendance_settings', function (Blueprint $table): void {
            $table->id();
            $table->time('work_start_time')->default('08:00:00');
            $table->time('work_end_time')->default('17:00:00');
            $table->time('check_in_open_time')->default('06:00:00');
            $table->time('check_out_close_time')->default('21:00:00');
            $table->unsignedSmallInteger('late_tolerance_minutes')->default(10);
            $table->unsignedSmallInteger('early_leave_tolerance_minutes')->default(10);
            $table->json('work_days');
            $table->decimal('threshold_accept', 5, 4)->default(0.5000);
            $table->decimal('threshold_soft_reject', 5, 4)->default(0.3000);
            $table->decimal('threshold_fas', 5, 4)->default(0.5000);
            $table->decimal('min_det_score', 5, 4)->default(0.6500);
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('attendance_settings');
    }
};
