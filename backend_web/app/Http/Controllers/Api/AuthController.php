<?php

namespace App\Http\Controllers\Api;

use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\LoginRequest;
use App\Http\Resources\Api\UserStatusResource;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;

class AuthController extends Controller
{
    public function login(LoginRequest $request): JsonResponse
    {
        $login = trim((string) $request->validated('login'));
        $password = (string) $request->validated('password');
        $deviceId = $request->validated('device_id') ?? $request->header('X-Device-Id');

        $user = User::query()
            ->where('email', $login)
            ->orWhere('employee_number', $login)
            ->first();

        if ($user === null || ! Hash::check($password, $user->password)) {
            throw new ApiException(
                errorCode: 'UNAUTHENTICATED',
                statusCode: 401,
                message: 'Email/NIK atau password tidak valid.',
            );
        }

        $tokenName = $deviceId ? "mobile:{$deviceId}" : 'mobile-app';
        $token = $user->createToken($tokenName)->plainTextToken;

        return response()->json([
            'token' => $token,
            'token_type' => 'Bearer',
            'user' => new UserStatusResource($user),
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()?->currentAccessToken()?->delete();

        return response()->json([
            'message' => 'Logout berhasil.',
        ]);
    }
}
