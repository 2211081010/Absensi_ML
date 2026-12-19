<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('face_template_samples', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('template_id')->constrained('face_templates')->cascadeOnDelete();
            $table->string('sample_photo_path');
            $table->decimal('det_score', 6, 4);
            $table->decimal('fas_score', 6, 4);
            $table->json('bbox_json');
            $table->json('landmarks_json');
            $table->timestamp('created_at')->useCurrent();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('face_template_samples');
    }
};
