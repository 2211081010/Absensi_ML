<?php

namespace App\Services;

use App\Exceptions\ApiException;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;

class AiServiceClient
{
    private function client(): PendingRequest
    {
        $baseUrl = (string) config('services.ai_service.url');
        $token = (string) config('services.ai_service.token');
        $timeout = max(1, (int) config('services.ai_service.timeout_seconds', 15));
        $connectTimeout = max(1, min($timeout, (int) config('services.ai_service.connect_timeout_seconds', 5)));

        return Http::baseUrl($baseUrl)
            ->withToken($token)
            ->acceptJson()
            ->connectTimeout($connectTimeout)
            ->timeout($timeout);
    }

    /**
     * @return array<string, mixed>
     */
    public function health(): array
    {
        return $this->send('get', '/health');
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    public function enroll(array $payload): array
    {
        return $this->send('post', '/internal/ai/enroll', $payload, $payload['request_id'] ?? null);
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    public function verify(array $payload): array
    {
        return $this->send('post', '/internal/ai/verify', $payload, $payload['request_id'] ?? null);
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    private function send(string $method, string $uri, array $payload = [], ?string $requestId = null): array
    {
        try {
            /** @var Response $response */
            $response = $method === 'get'
                ? $this->client()->get($uri)
                : $this->client()->post($uri, $payload);
        } catch (ConnectionException) {
            throw new ApiException(
                errorCode: 'SERVICE_TIMEOUT',
                statusCode: 504,
                message: 'AI Service tidak merespons atau melebihi batas waktu.',
                requestId: $requestId,
            );
        }

        if ($response->successful()) {
            return $response->json() ?? [];
        }

        $body = $response->json();
        if (is_array($body) && isset($body['error_code'])) {
            throw new ApiException(
                errorCode: (string) $body['error_code'],
                statusCode: $response->status(),
                message: (string) ($body['message'] ?? 'Permintaan ke AI Service ditolak.'),
                details: is_array($body['details'] ?? null) ? $body['details'] : [],
                requestId: $body['request_id'] ?? $requestId,
            );
        }

        throw new ApiException(
            errorCode: 'SERVICE_TIMEOUT',
            statusCode: 504,
            message: 'AI Service mengembalikan respons tidak terduga.',
            details: ['upstream_status' => $response->status()],
            requestId: $requestId,
        );
    }
}
