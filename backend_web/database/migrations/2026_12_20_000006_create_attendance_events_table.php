<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('attendance_events', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('template_id')->nullable()->constrained('face_templates')->nullOnDelete();
            $table->string('model_version', 64);
            $table->string('fas_model_version', 64);
            $table->string('request_id', 128)->unique();
            $table->string('nonce', 128);
            $table->string('device_id', 128)->nullable();
            $table->date('date');
            $table->string('type', 20);
            $table->timestamp('captured_at');
            $table->decimal('cosine_similarity', 6, 4)->nullable();
            $table->decimal('fas_score', 6, 4)->nullable();
            $table->decimal('det_score', 6, 4)->nullable();
            $table->string('decision', 32)->index();
            $table->string('reason_code', 64)->nullable();
            $table->string('attendance_status', 32)->nullable();
            $table->boolean('is_outlier_suspect')->default(false);
            $table->boolean('suggest_re_enrollment')->default(false);
            $table->string('photo_path')->nullable();
            $table->json('bbox_json')->nullable();
            $table->json('landmarks_json')->nullable();
            $table->json('timing_ms_json')->nullable();
            $table->string('test_label', 64)->nullable()->index();
            $table->timestamp('review_requested_at')->nullable();
            $table->foreignId('override_by')->nullable()->constrained('users')->nullOnDelete();
            $table->text('override_reason')->nullable();
            $table->timestamp('override_at')->nullable();
            $table->timestamps();

            $table->unique(['user_id', 'date', 'type']);
            $table->index(['date', 'type']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('attendance_events');
    }
};
