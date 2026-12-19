<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('face_templates', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->string('model_version', 64);
            $table->unsignedSmallInteger('embedding_dim')->default(512);
            $table->text('centroid_vector');
            $table->boolean('l2_normalized')->default(true);
            $table->string('enroll_mode', 20)->default('INITIAL');
            $table->unsignedSmallInteger('enroll_count')->default(3);
            $table->boolean('is_active')->default(true);
            $table->foreignId('rollback_from_template_id')->nullable()->constrained('face_templates')->nullOnDelete();
            $table->timestamps();

            $table->index(['user_id', 'is_active']);
        });

        Schema::table('users', function (Blueprint $table): void {
            $table->foreign('active_template_id')
                ->references('id')
                ->on('face_templates')
                ->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table): void {
            $table->dropForeign(['active_template_id']);
        });

        Schema::dropIfExists('face_templates');
    }
};
