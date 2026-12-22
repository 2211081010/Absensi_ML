<?php

namespace App\Http\Controllers\Api;

use App\Enums\AuditAction;
use App\Enums\EnrollMode;
use App\Enums\FaceStatus;
use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\FaceEnrollRequest;
use App\Models\AttendanceSetting;
use App\Models\FaceTemplate;
use App\Models\FaceTemplateSample;
use App\Services\AiServiceClient;
use App\Services\AuditLogger;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;

class FaceEnrollController extends Controller
{
    public function __construct(
        private readonly AiServiceClient $aiService,
        private readonly AuditLogger $auditLogger,
    ) {}

    public function store(FaceEnrollRequest $request): JsonResponse
    {
        $user = $request->user();
        $requestId = (string) $request->header('X-Request-Id');
        $deviceId = $request->header('X-Device-Id');
        $mode = EnrollMode::from((string) $request->validated('mode'));

        if (! $request->boolean('liveness_verified')) {
            throw new ApiException(
                errorCode: 'LIVENESS_FAILED',
                statusCode: 422,
                message: 'Active liveness on-device belum terverifikasi.',
                requestId: $requestId,
            );
        }

        if ($mode === EnrollMode::INITIAL && $user->face_status === FaceStatus::APPROVED && $user->active_template_id !== null) {
            throw new ApiException(
                errorCode: 'ALREADY_ENROLLED',
                statusCode: 409,
                message: 'Wajah sudah terdaftar aktif. Gunakan mode RE_ENROLL untuk pembaruan mandiri.',
                requestId: $requestId,
            );
        }

        if ($mode === EnrollMode::RE_ENROLL) {
            $password = (string) $request->validated('password', '');
            if (! Hash::check($password, $user->password)) {
                throw new ApiException(
                    errorCode: 'INVALID_PASSWORD',
                    statusCode: 422,
                    message: 'Password konfirmasi tidak sesuai.',
                    requestId: $requestId,
                );
            }
        }

        $setting = AttendanceSetting::current();
        $photos = $request->file('photos', []);
        $frames = [];

        foreach ($photos as $index => $photo) {
            $frames[] = [
                'frame_id' => 'frame_'.($index + 1),
                'image_base64' => base64_encode((string) file_get_contents($photo->getRealPath())),
            ];
        }

        $aiResult = $this->aiService->enroll([
            'request_id' => $requestId,
            'user_id' => $user->id,
            'mode' => $mode->value,
            'frames' => $frames,
            'policy' => [
                'threshold_fas' => (float) $setting->threshold_fas,
                'min_det_score' => (float) $setting->min_det_score,
            ],
            'return_debug_crops' => false,
        ]);

        $oldTemplateId = $user->active_template_id;
        $mediaDisk = (string) config('filesystems.private_media_disk', 'local');
        $storedPaths = [];

        foreach ($photos as $index => $photo) {
            $storedPaths[$index] = $photo->store("enrollments/{$user->id}/{$requestId}", $mediaDisk);
        }

        try {
            $template = DB::transaction(function () use (
                $user,
                $mode,
                $aiResult,
                $storedPaths,
                $oldTemplateId,
                $requestId,
                $deviceId,
            ): FaceTemplate {
                FaceTemplate::query()
                    ->where('user_id', $user->id)
                    ->where('is_active', true)
                    ->update(['is_active' => false]);

                $template = FaceTemplate::query()->create([
                    'user_id' => $user->id,
                    'model_version' => (string) ($aiResult['model_info']['version'] ?? config('services.ai_service.model_version')),
                    'embedding_dim' => (int) ($aiResult['model_info']['embedding_dim'] ?? 512),
                    'centroid_vector' => (string) $aiResult['centroid']['float32_base64'],
                    'l2_normalized' => true,
                    'enroll_mode' => $mode,
                    'enroll_count' => (int) ($aiResult['centroid']['count'] ?? count($storedPaths)),
                    'is_active' => true,
                ]);

                $summaries = $aiResult['per_frame_summary'] ?? [];
                foreach ($storedPaths as $index => $path) {
                    $summary = $summaries[$index] ?? [];
                    FaceTemplateSample::query()->create([
                        'template_id' => $template->id,
                        'sample_photo_path' => $path,
                        'det_score' => (float) ($summary['det_score'] ?? 0.0),
                        'fas_score' => (float) ($summary['fas_score'] ?? 0.0),
                        'bbox_json' => $summary['geometry']['bbox'] ?? [],
                        'landmarks_json' => $summary['geometry']['landmarks'] ?? [],
                        'created_at' => now(),
                    ]);
                }

                $user->forceFill([
                    'face_status' => FaceStatus::APPROVED,
                    'active_template_id' => $template->id,
                ])->save();

                $this->auditLogger->log(
                    action: $mode === EnrollMode::RE_ENROLL ? AuditAction::RE_ENROLL : AuditAction::INITIAL_ENROLL,
                    actor: $user,
                    targetUser: $user,
                    requestId: $requestId,
                    deviceId: $deviceId,
                    oldValue: $oldTemplateId ? ['active_template_id' => $oldTemplateId] : null,
                    newValue: [
                        'active_template_id' => $template->id,
                        'model_version' => $template->model_version,
                        'enroll_count' => $template->enroll_count,
                    ],
                );

                return $template;
            });
        } catch (\Throwable $e) {
            foreach ($storedPaths as $path) {
                Storage::disk($mediaDisk)->delete($path);
            }
            throw $e;
        }

        return response()->json([
            'template_id' => $template->id,
            'face_status' => FaceStatus::APPROVED->value,
            'model_version' => $template->model_version,
            'enroll_mode' => $mode->value,
            'enroll_count' => $template->enroll_count,
            'request_id' => $requestId,
        ], 201);
    }
}
