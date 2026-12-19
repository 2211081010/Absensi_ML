<?php

use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function (): void {
    Route::get('/ping', function (): JsonResponse {
        return response()->json([
            'status' => 'ok',
            'service' => 'absensi-backend',
        ]);
    });
});
