<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('evaluation_logs', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('attendance_event_id')->nullable()->constrained('attendance_events')->nullOnDelete();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('template_id')->nullable()->constrained('face_templates')->nullOnDelete();
            $table->string('model_version', 64)->default('buffalo_l');
            $table->string('fas_model_version', 64)->default('minifasnet_v2_onnx');
            $table->string('request_id', 128)->unique();
            $table->string('nonce', 128);
            $table->string('device_id', 128)->nullable();
            $table->date('date')->index();
            $table->string('type', 20);
            $table->timestamp('captured_at');
            $table->boolean('is_evaluation_probe')->default(false)->index();
            $table->boolean('active_liveness_passed')->default(true);
            $table->unsignedSmallInteger('http_status')->default(200);
            $table->decimal('cosine_similarity', 6, 4)->nullable();
            $table->decimal('fas_score', 6, 4)->nullable();
            $table->decimal('det_score', 6, 4)->nullable();
            $table->string('decision', 32)->index();
            $table->string('reason_code', 64)->nullable()->index();
            $table->boolean('is_outlier_suspect')->default(false);
            $table->boolean('suggest_re_enrollment')->default(false);
            $table->string('test_label', 64)->nullable()->index();
            $table->string('photo_path')->nullable();
            $table->string('debug_crops_dir')->nullable();
            $table->json('timing_ms_json')->nullable();
            $table->timestamps();
        });

        if (Schema::hasTable('attendance_events')) {
            DB::table('attendance_events')
                ->orderBy('id')
                ->chunk(250, function ($events): void {
                    $rows = [];
                    foreach ($events as $ev) {
                        $rows[] = [
                            'attendance_event_id' => $ev->id,
                            'user_id' => $ev->user_id,
                            'template_id' => $ev->template_id,
                            'model_version' => $ev->model_version ?? 'buffalo_l',
                            'fas_model_version' => $ev->fas_model_version ?? 'minifasnet_v2_onnx',
                            'request_id' => $ev->request_id,
                            'nonce' => $ev->nonce,
                            'device_id' => $ev->device_id,
                            'date' => $ev->date,
                            'type' => $ev->type,
                            'captured_at' => $ev->captured_at,
                            'is_evaluation_probe' => false,
                            'active_liveness_passed' => true,
                            'http_status' => 200,
                            'cosine_similarity' => $ev->cosine_similarity,
                            'fas_score' => $ev->fas_score,
                            'det_score' => $ev->det_score,
                            'decision' => $ev->decision,
                            'reason_code' => $ev->reason_code,
                            'is_outlier_suspect' => (bool) $ev->is_outlier_suspect,
                            'suggest_re_enrollment' => (bool) $ev->suggest_re_enrollment,
                            'test_label' => $ev->test_label,
                            'photo_path' => $ev->photo_path,
                            'debug_crops_dir' => null,
                            'timing_ms_json' => $ev->timing_ms_json,
                            'created_at' => $ev->created_at ?? now(),
                            'updated_at' => $ev->updated_at ?? now(),
                        ];
                    }

                    if ($rows !== []) {
                        DB::table('evaluation_logs')->insertOrIgnore($rows);
                    }
                });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('evaluation_logs');
    }
};
