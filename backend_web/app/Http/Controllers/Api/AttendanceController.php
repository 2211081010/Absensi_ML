<?php

namespace App\Http\Controllers\Api;

use App\Enums\AttendanceType;
use App\Enums\FaceStatus;
use App\Enums\VerificationDecision;
use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\AttendanceSubmitRequest;
use App\Http\Requests\Api\RequestReviewRequest;
use App\Http\Resources\Api\AttendanceEventResource;
use App\Models\AttendanceEvent;
use App\Models\AttendanceSetting;
use App\Models\EvaluationLog;
use App\Services\AiServiceClient;
use App\Services\AttendancePolicy;
use App\Services\AttendanceReportService;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;

class AttendanceController extends Controller
{
    private const LOGGABLE_AI_422_CODES = [
        'SPOOF_DETECTED',
        'LOW_FACE_QUALITY',
        'NO_FACE_DETECTED',
        'MULTIPLE_FACES',
        'EMBEDDING_NORM_INVALID',
        'LIVENESS_FAILED',
    ];

    public function __construct(
        private readonly AttendancePolicy $policy,
        private readonly AiServiceClient $aiService,
    ) {}

    public function submit(AttendanceSubmitRequest $request): JsonResponse
    {
        $user = $request->user();
        $requestId = (string) $request->header('X-Request-Id');
        $deviceId = $request->header('X-Device-Id');
        $type = AttendanceType::from((string) $request->validated('type'));
        $evaluationOnly = $request->boolean('evaluation_only');
        $livenessVerified = $request->boolean('liveness_verified');
        $nonce = (string) $request->validated('nonce');
        $testLabel = $request->validated('test_label');

        if ($evaluationOnly && ! config('services.evaluation.enabled')) {
            throw new ApiException(
                errorCode: 'FORBIDDEN',
                statusCode: 403,
                message: 'Mode probe evaluasi sedang dinonaktifkan di server.',
                requestId: $requestId,
            );
        }

        $capturedAt = CarbonImmutable::parse((string) $request->validated('captured_at'))
            ->setTimezone(config('app.timezone'));
        $dateStr = $capturedAt->toDateString();

        if (! $livenessVerified && ! $evaluationOnly) {
            $this->recordEvaluationLog([
                'user_id' => $user->id,
                'template_id' => $user->active_template_id,
                'model_version' => (string) config('services.ai_service.model_version', 'buffalo_l'),
                'fas_model_version' => 'minifasnet_v2_onnx',
                'request_id' => $requestId,
                'nonce' => $nonce,
                'device_id' => $deviceId,
                'date' => $dateStr,
                'type' => $type->value,
                'captured_at' => $capturedAt,
                'is_evaluation_probe' => false,
                'active_liveness_passed' => false,
                'http_status' => 422,
                'decision' => 'HARD_REJECT',
                'reason_code' => 'LIVENESS_FAILED',
                'test_label' => $testLabel,
            ]);

            throw new ApiException(
                errorCode: 'LIVENESS_FAILED',
                statusCode: 422,
                message: 'Active liveness on-device belum terverifikasi.',
                requestId: $requestId,
            );
        }

        if ($evaluationOnly) {
            if ($user->face_status !== FaceStatus::APPROVED) {
                throw new ApiException(
                    errorCode: 'FACE_NOT_APPROVED',
                    statusCode: 403,
                    message: 'Status wajah belum aktif untuk pengujian verifikasi.',
                    details: ['face_status' => $user->face_status?->value],
                    requestId: $requestId,
                );
            }
            $setting = AttendanceSetting::current();
        } else {
            $setting = $this->policy->assertCanSubmit($user, $type, $capturedAt);
        }

        $template = $user->activeTemplate;

        if ($template === null) {
            throw new ApiException(
                errorCode: 'FACE_NOT_APPROVED',
                statusCode: 403,
                message: 'Template wajah aktif tidak ditemukan.',
                requestId: $requestId,
            );
        }

        $photo = $request->file('photo');

        if (! $livenessVerified && $evaluationOnly && $photo === null) {
            $this->recordEvaluationLog([
                'user_id' => $user->id,
                'template_id' => $template->id,
                'model_version' => $template->model_version,
                'fas_model_version' => 'minifasnet_v2_onnx',
                'request_id' => $requestId,
                'nonce' => $nonce,
                'device_id' => $deviceId,
                'date' => $dateStr,
                'type' => $type->value,
                'captured_at' => $capturedAt,
                'is_evaluation_probe' => true,
                'active_liveness_passed' => false,
                'http_status' => 422,
                'decision' => 'HARD_REJECT',
                'reason_code' => 'LIVENESS_FAILED',
                'test_label' => $testLabel,
            ]);

            throw new ApiException(
                errorCode: 'LIVENESS_FAILED',
                statusCode: 422,
                message: 'Active liveness gagal pada sesi uji evaluasi.',
                requestId: $requestId,
            );
        }

        if ($photo === null) {
            throw new ApiException(
                errorCode: 'VALIDATION_ERROR',
                statusCode: 422,
                message: 'Foto wajah wajib dikirim.',
                requestId: $requestId,
            );
        }

        $saveDebugCrops = (bool) config('services.evaluation.save_debug_crops', false);
        $photoBase64 = base64_encode((string) file_get_contents($photo->getRealPath()));

        try {
            $aiResult = $this->aiService->verify([
                'request_id' => $requestId,
                'user_id' => $user->id,
                'liveness' => [
                    'active_verified' => $livenessVerified,
                    'nonce' => $nonce,
                ],
                'probe' => [
                    'image_base64' => $photoBase64,
                    'captured_at' => $capturedAt->toIso8601String(),
                ],
                'reference_template' => [
                    'template_id' => $template->id,
                    'model_version' => $template->model_version,
                    'centroid_base64' => $template->centroid_vector,
                    'norm' => 1.0,
                ],
                'policy' => [
                    'threshold_accept' => (float) $setting->threshold_accept,
                    'threshold_soft_reject' => (float) $setting->threshold_soft_reject,
                    'threshold_fas' => (float) $setting->threshold_fas,
                    'min_det_score' => (float) $setting->min_det_score,
                ],
                'return_debug_crops' => $saveDebugCrops,
            ]);
        } catch (ApiException $e) {
            if ($e->statusCode === 422 && in_array($e->errorCode, self::LOGGABLE_AI_422_CODES, true)) {
                $details = $e->details;
                $log = $this->recordEvaluationLog([
                    'user_id' => $user->id,
                    'template_id' => $template->id,
                    'model_version' => (string) ($details['model_version'] ?? $template->model_version),
                    'fas_model_version' => (string) ($details['fas_model_version'] ?? 'minifasnet_v2_onnx'),
                    'request_id' => $requestId,
                    'nonce' => $nonce,
                    'device_id' => $deviceId,
                    'date' => $dateStr,
                    'type' => $type->value,
                    'captured_at' => $capturedAt,
                    'is_evaluation_probe' => $evaluationOnly,
                    'active_liveness_passed' => $livenessVerified,
                    'http_status' => 422,
                    'cosine_similarity' => is_numeric($details['cosine_similarity'] ?? null) ? (float) $details['cosine_similarity'] : null,
                    'fas_score' => is_numeric($details['fas_score'] ?? null) ? (float) $details['fas_score'] : null,
                    'det_score' => is_numeric($details['det_score'] ?? null) ? (float) $details['det_score'] : null,
                    'decision' => 'HARD_REJECT',
                    'reason_code' => $e->errorCode,
                    'test_label' => $testLabel,
                    'timing_ms_json' => is_array($details['timing_ms'] ?? null) ? $details['timing_ms'] : null,
                ]);

                if ($log !== null && $saveDebugCrops) {
                    $this->persistDebugCrops($log, $photo, is_array($details['debug_crops'] ?? null) ? $details['debug_crops'] : null);
                }
            }

            throw $e;
        }

        $decision = VerificationDecision::from((string) $aiResult['decision']);
        $modelVersion = (string) ($aiResult['model_info']['version'] ?? $template->model_version);
        $fasModelVersion = (string) ($aiResult['fas_info']['version'] ?? 'minifasnet_v2_onnx');
        $cosine = $aiResult['scores']['cosine_similarity'] ?? null;
        $fasScore = $aiResult['scores']['fas_score'] ?? null;
        $detScore = $aiResult['scores']['det_score'] ?? null;
        $reasonCode = $aiResult['flags']['reason_code'] ?? null;
        $isOutlier = (bool) ($aiResult['flags']['is_outlier_suspect'] ?? false);
        $suggestReEnroll = (bool) ($aiResult['flags']['suggest_re_enrollment'] ?? false);
        $timingMs = is_array($aiResult['timing_ms'] ?? null) ? $aiResult['timing_ms'] : null;

        if ($evaluationOnly) {
            $log = $this->recordEvaluationLog([
                'attendance_event_id' => null,
                'user_id' => $user->id,
                'template_id' => $template->id,
                'model_version' => $modelVersion,
                'fas_model_version' => $fasModelVersion,
                'request_id' => $requestId,
                'nonce' => $nonce,
                'device_id' => $deviceId,
                'date' => $dateStr,
                'type' => $type->value,
                'captured_at' => $capturedAt,
                'is_evaluation_probe' => true,
                'active_liveness_passed' => $livenessVerified,
                'http_status' => 200,
                'cosine_similarity' => $cosine,
                'fas_score' => $fasScore,
                'det_score' => $detScore,
                'decision' => $decision->value,
                'reason_code' => $reasonCode,
                'is_outlier_suspect' => $isOutlier,
                'suggest_re_enrollment' => $suggestReEnroll,
                'test_label' => $testLabel,
                'timing_ms_json' => $timingMs,
            ]);

            if ($log !== null && $saveDebugCrops) {
                $this->persistDebugCrops($log, $photo, is_array($aiResult['debug_crops'] ?? null) ? $aiResult['debug_crops'] : null);
            }

            return response()->json([
                'event_id' => 0,
                'evaluation_log_id' => $log?->id,
                'is_evaluation_probe' => true,
                'type' => $type->value,
                'date' => $dateStr,
                'captured_at' => $capturedAt->toIso8601String(),
                'decision' => $decision->value,
                'attendance_status' => null,
                'cosine_similarity' => $cosine !== null ? (float) $cosine : null,
                'fas_score' => $fasScore !== null ? (float) $fasScore : null,
                'det_score' => $detScore !== null ? (float) $detScore : null,
                'flags' => [
                    'is_outlier_suspect' => $isOutlier,
                    'suggest_re_enrollment' => $suggestReEnroll,
                    'reason_code' => $reasonCode,
                ],
                'model_version' => $modelVersion,
                'fas_model_version' => $fasModelVersion,
                'request_id' => $requestId,
                'review_requested_at' => null,
                'override_reason' => null,
            ]);
        }

        $attendanceStatus = $decision === VerificationDecision::ACCEPT
            ? $this->policy->resolveAttendanceStatus($type, $capturedAt, $setting)
            : null;

        $mediaDisk = (string) config('filesystems.private_media_disk', 'local');
        $photoPath = $photo->store("attendances/{$user->id}/{$dateStr}", $mediaDisk);

        $attributes = [
            'template_id' => $template->id,
            'model_version' => $modelVersion,
            'fas_model_version' => $fasModelVersion,
            'request_id' => $requestId,
            'nonce' => $nonce,
            'device_id' => $deviceId,
            'captured_at' => $capturedAt,
            'cosine_similarity' => $cosine,
            'fas_score' => $fasScore,
            'det_score' => $detScore,
            'decision' => $decision,
            'reason_code' => $reasonCode,
            'attendance_status' => $attendanceStatus,
            'is_outlier_suspect' => $isOutlier,
            'suggest_re_enrollment' => $suggestReEnroll,
            'photo_path' => $photoPath,
            'bbox_json' => $aiResult['geometry']['bbox'] ?? null,
            'landmarks_json' => $aiResult['geometry']['landmarks'] ?? null,
            'timing_ms_json' => $timingMs,
            'test_label' => $testLabel,
        ];

        $oldPhotoPath = null;

        try {
            $event = AttendanceEvent::query()
                ->where('user_id', $user->id)
                ->whereDate('date', $dateStr)
                ->where('type', $type->value)
                ->first();

            $oldPhotoPath = $event?->photo_path;

            if ($event !== null) {
                $event->update($attributes);
            } else {
                $event = AttendanceEvent::query()->create(array_merge([
                    'user_id' => $user->id,
                    'date' => $dateStr,
                    'type' => $type->value,
                ], $attributes));
            }

            AttendanceReportService::forgetPendingSoftRejectCount();
        } catch (\Throwable $e) {
            Storage::disk($mediaDisk)->delete($photoPath);
            throw $e;
        }

        if ($oldPhotoPath && $oldPhotoPath !== $photoPath) {
            Storage::disk($mediaDisk)->delete($oldPhotoPath);
            EvaluationLog::query()
                ->where('photo_path', $oldPhotoPath)
                ->update(['photo_path' => null]);
        }

        $log = $this->recordEvaluationLog([
            'attendance_event_id' => $event->id,
            'user_id' => $user->id,
            'template_id' => $template->id,
            'model_version' => $modelVersion,
            'fas_model_version' => $fasModelVersion,
            'request_id' => $requestId,
            'nonce' => $nonce,
            'device_id' => $deviceId,
            'date' => $dateStr,
            'type' => $type->value,
            'captured_at' => $capturedAt,
            'is_evaluation_probe' => false,
            'active_liveness_passed' => true,
            'http_status' => 200,
            'cosine_similarity' => $cosine,
            'fas_score' => $fasScore,
            'det_score' => $detScore,
            'decision' => $decision->value,
            'reason_code' => $reasonCode,
            'is_outlier_suspect' => $isOutlier,
            'suggest_re_enrollment' => $suggestReEnroll,
            'test_label' => $testLabel,
            'photo_path' => $photoPath,
            'timing_ms_json' => $timingMs,
        ]);

        if ($log !== null && $saveDebugCrops) {
            $this->persistDebugCrops($log, $photo, is_array($aiResult['debug_crops'] ?? null) ? $aiResult['debug_crops'] : null);
        }

        return response()->json((new AttendanceEventResource($event))->resolve());
    }

    public function history(Request $request): JsonResponse
    {
        $query = AttendanceEvent::query()
            ->where('user_id', $request->user()->id)
            ->orderByDesc('date')
            ->orderByDesc('captured_at');

        if ($request->filled('from')) {
            $query->whereDate('date', '>=', (string) $request->query('from'));
        }

        if ($request->filled('to')) {
            $query->whereDate('date', '<=', (string) $request->query('to'));
        }

        $events = $query->limit(90)->get();

        return response()->json([
            'data' => AttendanceEventResource::collection($events)->resolve(),
        ]);
    }

    public function requestReview(RequestReviewRequest $request, AttendanceEvent $attendanceEvent): JsonResponse
    {
        if ($attendanceEvent->user_id !== $request->user()->id) {
            throw new ApiException(
                errorCode: 'FORBIDDEN',
                statusCode: 403,
                message: 'Anda tidak berhak mengajukan review untuk event ini.',
            );
        }

        if ($attendanceEvent->decision !== VerificationDecision::SOFT_REJECT) {
            throw new ApiException(
                errorCode: 'VALIDATION_ERROR',
                statusCode: 422,
                message: 'Hanya event berstatus SOFT_REJECT yang dapat diajukan review.',
            );
        }

        $attendanceEvent->forceFill([
            'review_requested_at' => now(),
            'override_reason' => $request->validated('note') ?? $attendanceEvent->override_reason,
        ])->save();

        AttendanceReportService::forgetPendingSoftRejectCount();

        return response()->json([
            'event_id' => $attendanceEvent->id,
            'review_requested_at' => $attendanceEvent->review_requested_at?->toIso8601String(),
            'message' => 'Pengajuan review Admin berhasil dicatat.',
        ]);
    }

    /**
     * @param  array<string, mixed>  $attributes
     */
    private function recordEvaluationLog(array $attributes): ?EvaluationLog
    {
        $requestId = (string) ($attributes['request_id'] ?? '');
        if ($requestId === '') {
            return null;
        }

        return EvaluationLog::query()->firstOrCreate(
            ['request_id' => $requestId],
            $attributes,
        );
    }

    /**
     * Menyimpan tiga tahap citra visual Task 4.2: loose pre-crop, konteks FAS 2.7x, dan aligned 112x112.
     *
     * @param  array<string, mixed>|null  $debugCrops
     */
    private function persistDebugCrops(EvaluationLog $log, UploadedFile $photo, ?array $debugCrops): void
    {
        $mediaDisk = (string) config('filesystems.private_media_disk', 'local');
        $dir = "evaluation_debug/{$log->id}";
        Storage::disk($mediaDisk)->put(
            "{$dir}/1_loose_precrop.jpg",
            (string) file_get_contents($photo->getRealPath()),
        );

        if (is_array($debugCrops)) {
            $fasB64 = $debugCrops['fas_crop_base64'] ?? null;
            if (is_string($fasB64) && $fasB64 !== '') {
                $decodedFas = base64_decode($fasB64, true);
                if ($decodedFas !== false) {
                    Storage::disk($mediaDisk)->put("{$dir}/2_fas_context_crop.jpg", $decodedFas);
                }
            }

            $alignedB64 = $debugCrops['aligned_face_base64'] ?? null;
            if (is_string($alignedB64) && $alignedB64 !== '') {
                $decodedAligned = base64_decode($alignedB64, true);
                if ($decodedAligned !== false) {
                    Storage::disk($mediaDisk)->put("{$dir}/3_aligned_112x112.jpg", $decodedAligned);
                }
            }
        }

        $log->update(['debug_crops_dir' => $dir]);
    }
}
