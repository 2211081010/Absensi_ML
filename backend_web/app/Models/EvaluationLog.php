<?php

namespace App\Models;

use App\Enums\AttendanceType;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class EvaluationLog extends Model
{
    protected $fillable = [
        'attendance_event_id',
        'user_id',
        'template_id',
        'model_version',
        'fas_model_version',
        'request_id',
        'nonce',
        'device_id',
        'date',
        'type',
        'captured_at',
        'is_evaluation_probe',
        'active_liveness_passed',
        'http_status',
        'cosine_similarity',
        'fas_score',
        'det_score',
        'decision',
        'reason_code',
        'is_outlier_suspect',
        'suggest_re_enrollment',
        'test_label',
        'photo_path',
        'debug_crops_dir',
        'timing_ms_json',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'date' => 'date',
            'type' => AttendanceType::class,
            'captured_at' => 'datetime',
            'is_evaluation_probe' => 'boolean',
            'active_liveness_passed' => 'boolean',
            'http_status' => 'integer',
            'cosine_similarity' => 'float',
            'fas_score' => 'float',
            'det_score' => 'float',
            'is_outlier_suspect' => 'boolean',
            'suggest_re_enrollment' => 'boolean',
            'timing_ms_json' => 'array',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function template(): BelongsTo
    {
        return $this->belongsTo(FaceTemplate::class, 'template_id');
    }

    public function attendanceEvent(): BelongsTo
    {
        return $this->belongsTo(AttendanceEvent::class, 'attendance_event_id');
    }
}
