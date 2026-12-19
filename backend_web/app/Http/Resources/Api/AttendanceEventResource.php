<?php

namespace App\Http\Resources\Api;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class AttendanceEventResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'event_id' => $this->id,
            'type' => $this->type?->value ?? $this->type,
            'date' => $this->date?->toDateString(),
            'captured_at' => $this->captured_at?->toIso8601String(),
            'decision' => $this->decision?->value ?? $this->decision,
            'attendance_status' => $this->attendance_status?->value ?? $this->attendance_status,
            'cosine_similarity' => $this->cosine_similarity,
            'fas_score' => $this->fas_score,
            'det_score' => $this->det_score,
            'flags' => [
                'is_outlier_suspect' => (bool) $this->is_outlier_suspect,
                'suggest_re_enrollment' => (bool) $this->suggest_re_enrollment,
                'reason_code' => $this->reason_code,
            ],
            'model_version' => $this->model_version,
            'fas_model_version' => $this->fas_model_version,
            'request_id' => $this->request_id,
            'review_requested_at' => $this->review_requested_at?->toIso8601String(),
            'override_reason' => $this->override_reason,
        ];
    }
}
