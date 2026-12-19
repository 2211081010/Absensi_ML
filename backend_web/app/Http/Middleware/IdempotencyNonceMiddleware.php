<?php

namespace App\Http\Middleware;

use App\Exceptions\ApiException;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Symfony\Component\HttpFoundation\Response;

class IdempotencyNonceMiddleware
{
    public function handle(Request $request, Closure $next): Response
    {
        $requestId = trim((string) $request->header('X-Request-Id', ''));
        if ($requestId === '') {
            throw new ApiException(
                errorCode: 'VALIDATION_ERROR',
                statusCode: 422,
                message: 'Header X-Request-Id wajib disertakan.',
            );
        }

        $userId = (string) ($request->user()?->id ?? 'guest');
        $idempotencyKey = "idempotency:{$userId}:{$requestId}";

        $cached = Cache::get($idempotencyKey);
        if (is_array($cached) && isset($cached['status'], $cached['body'])) {
            return response()->json($cached['body'], (int) $cached['status']);
        }

        $nonce = trim((string) $request->input('nonce', ''));
        if ($nonce === '') {
            throw new ApiException(
                errorCode: 'NONCE_REPLAY_OR_EXPIRED',
                statusCode: 409,
                message: 'Nonce sesi tidak ditemukan.',
                requestId: $requestId,
            );
        }

        $nonceKey = "challenge_nonce:{$userId}:{$nonce}";
        // Atomik: tarik & hapus nonce agar hanya bisa dipakai 1 kali.
        $challengeData = Cache::pull($nonceKey);
        if ($challengeData === null) {
            throw new ApiException(
                errorCode: 'NONCE_REPLAY_OR_EXPIRED',
                statusCode: 409,
                message: 'Nonce sudah digunakan atau telah kedaluwarsa.',
                requestId: $requestId,
            );
        }

        /** @var Response $response */
        $response = $next($request);

        if ($response->getStatusCode() >= 200 && $response->getStatusCode() < 300) {
            $decoded = json_decode((string) $response->getContent(), true);
            if (is_array($decoded)) {
                Cache::put($idempotencyKey, [
                    'status' => $response->getStatusCode(),
                    'body' => $decoded,
                ], now()->addHours(24));
            }
        }

        return $response;
    }
}
