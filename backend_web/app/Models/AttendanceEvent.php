<?php

namespace App\Models;

use App\Enums\AttendanceStatus;
use App\Enums\AttendanceType;
use App\Enums\VerificationDecision;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AttendanceEvent extends Model
{
    protected $fillable = [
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
        'cosine_similarity',
        'fas_score',
        'det_score',
        'decision',
        'reason_code',
        'attendance_status',
        'is_outlier_suspect',
        'suggest_re_enrollment',
        'photo_path',
        'bbox_json',
        'landmarks_json',
        'timing_ms_json',
        'test_label',
        'review_requested_at',
        'override_by',
        'override_reason',
        'override_at',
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
            'cosine_similarity' => 'float',
            'fas_score' => 'float',
            'det_score' => 'float',
            'decision' => VerificationDecision::class,
            'attendance_status' => AttendanceStatus::class,
            'is_outlier_suspect' => 'boolean',
            'suggest_re_enrollment' => 'boolean',
            'bbox_json' => 'array',
            'landmarks_json' => 'array',
            'timing_ms_json' => 'array',
            'review_requested_at' => 'datetime',
            'override_at' => 'datetime',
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

    public function overrider(): BelongsTo
    {
        return $this->belongsTo(User::class, 'override_by');
    }
}
