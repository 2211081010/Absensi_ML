<?php

namespace App\Http\Controllers\Api;

use App\Enums\AttendanceType;
use App\Enums\VerificationDecision;
use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\AttendanceSubmitRequest;
use App\Http\Requests\Api\RequestReviewRequest;
use App\Http\Resources\Api\AttendanceEventResource;
use App\Models\AttendanceEvent;
use App\Services\AiServiceClient;
use App\Services\AttendancePolicy;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;

class AttendanceController extends Controller
{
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

        if (! $request->boolean('liveness_verified')) {
            throw new ApiException(
                errorCode: 'LIVENESS_FAILED',
                statusCode: 422,
                message: 'Active liveness on-device belum terverifikasi.',
                requestId: $requestId,
            );
        }

        $capturedAt = CarbonImmutable::parse((string) $request->validated('captured_at'))
            ->setTimezone(config('app.timezone'));

        $setting = $this->policy->assertCanSubmit($user, $type, $capturedAt);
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
        $photoBase64 = base64_encode((string) file_get_contents($photo->getRealPath()));

        $aiResult = $this->aiService->verify([
            'request_id' => $requestId,
            'user_id' => $user->id,
            'liveness' => [
                'active_verified' => true,
                'nonce' => (string) $request->validated('nonce'),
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
            'return_debug_crops' => false,
        ]);

        $decision = VerificationDecision::from((string) $aiResult['decision']);
        $attendanceStatus = $decision === VerificationDecision::ACCEPT
            ? $this->policy->resolveAttendanceStatus($type, $capturedAt, $setting)
            : null;

        $dateStr = $capturedAt->toDateString();
        $photoPath = $photo->store("attendances/{$user->id}/{$dateStr}", 'local');

        $attributes = [
            'template_id' => $template->id,
            'model_version' => (string) ($aiResult['model_info']['version'] ?? $template->model_version),
            'fas_model_version' => (string) ($aiResult['fas_info']['version'] ?? 'minifasnet_v2_onnx'),
            'request_id' => $requestId,
            'nonce' => (string) $request->validated('nonce'),
            'device_id' => $deviceId,
            'captured_at' => $capturedAt,
            'cosine_similarity' => $aiResult['scores']['cosine_similarity'] ?? null,
            'fas_score' => $aiResult['scores']['fas_score'] ?? null,
            'det_score' => $aiResult['scores']['det_score'] ?? null,
            'decision' => $decision,
            'reason_code' => $aiResult['flags']['reason_code'] ?? null,
            'attendance_status' => $attendanceStatus,
            'is_outlier_suspect' => (bool) ($aiResult['flags']['is_outlier_suspect'] ?? false),
            'suggest_re_enrollment' => (bool) ($aiResult['flags']['suggest_re_enrollment'] ?? false),
            'photo_path' => $photoPath,
            'bbox_json' => $aiResult['geometry']['bbox'] ?? null,
            'landmarks_json' => $aiResult['geometry']['landmarks'] ?? null,
            'timing_ms_json' => $aiResult['timing_ms'] ?? null,
            'test_label' => $request->validated('test_label'),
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
        } catch (\Throwable $e) {
            Storage::disk('local')->delete($photoPath);
            throw $e;
        }

        if ($oldPhotoPath && $oldPhotoPath !== $photoPath) {
            Storage::disk('local')->delete($oldPhotoPath);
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

        $events = $query->limit(60)->get();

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
                message: 'Anda tidak memiliki akses ke event absensi ini.',
            );
        }

        if ($attendanceEvent->decision !== VerificationDecision::SOFT_REJECT) {
            throw new ApiException(
                errorCode: 'VALIDATION_ERROR',
                statusCode: 422,
                message: 'Hanya hasil SOFT_REJECT yang dapat diajukan untuk review Admin.',
            );
        }

        $attendanceEvent->forceFill([
            'review_requested_at' => now(),
            'override_reason' => $request->validated('note') ?? $attendanceEvent->override_reason,
        ])->save();

        return response()->json([
            'event_id' => $attendanceEvent->id,
            'review_requested_at' => $attendanceEvent->review_requested_at?->toIso8601String(),
            'message' => 'Pengajuan review Admin berhasil dicatat.',
        ]);
    }
}
