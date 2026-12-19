<?php

namespace App\Exceptions;

use Exception;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ApiException extends Exception
{
    /**
     * @param  array<string, mixed>  $details
     */
    public function __construct(
        public readonly string $errorCode,
        public readonly int $statusCode,
        string $message,
        public readonly array $details = [],
        public readonly ?string $requestId = null,
    ) {
        parent::__construct($message);
    }

    public function toJsonResponse(Request $request): JsonResponse
    {
        return response()->json([
            'error_code' => $this->errorCode,
            'message' => $this->getMessage(),
            'request_id' => $this->requestId ?? $request->header('X-Request-Id'),
            'details' => (object) $this->details,
        ], $this->statusCode);
    }
}
