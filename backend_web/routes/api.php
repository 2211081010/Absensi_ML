<?php

use App\Http\Controllers\Api\AttendanceController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\ChallengeController;
use App\Http\Controllers\Api\FaceEnrollController;
use App\Http\Controllers\Api\StatusController;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function (): void {
    Route::get('/ping', function (): JsonResponse {
        return response()->json([
            'status' => 'ok',
            'service' => 'absensi-backend',
        ]);
    });

    Route::post('/auth/login', [AuthController::class, 'login']);

    Route::middleware('auth:sanctum')->group(function (): void {
        Route::post('/auth/logout', [AuthController::class, 'logout']);
        Route::get('/me/status', [StatusController::class, 'meStatus']);
        Route::post('/session/challenge', [ChallengeController::class, 'issue']);

        Route::middleware('idempotency.nonce')->group(function (): void {
            Route::post('/face/enroll', [FaceEnrollController::class, 'store']);
            Route::post('/attendance/submit', [AttendanceController::class, 'submit']);
        });

        Route::get('/attendance/history', [AttendanceController::class, 'history']);
        Route::post('/attendance/{attendanceEvent}/request-review', [AttendanceController::class, 'requestReview']);
    });
});
