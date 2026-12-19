<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\ChallengeRequest;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Str;

class ChallengeController extends Controller
{
    public function issue(ChallengeRequest $request): JsonResponse
    {
        $user = $request->user();
        $purpose = (string) $request->validated('purpose');
        $nonce = (string) Str::uuid();
        $expiresAt = now()->addSeconds(120);

        $headPose = random_int(0, 1) === 0 ? 'TURN_LEFT' : 'TURN_RIGHT';
        $challenges = [$headPose, 'BLINK'];

        Cache::put("challenge_nonce:{$user->id}:{$nonce}", [
            'purpose' => $purpose,
            'challenges' => $challenges,
            'issued_at' => now()->toIso8601String(),
        ], $expiresAt);

        return response()->json([
            'nonce' => $nonce,
            'purpose' => $purpose,
            'expires_at' => $expiresAt->toIso8601String(),
            'challenges' => $challenges,
        ]);
    }
}
