<?php

namespace App\Services;

use App\Enums\AuditAction;
use App\Models\AuditLog;
use App\Models\User;

class AuditLogger
{
    /**
     * @param  array<string, mixed>|null  $oldValue
     * @param  array<string, mixed>|null  $newValue
     */
    public function log(
        AuditAction $action,
        ?User $actor = null,
        ?User $targetUser = null,
        ?string $requestId = null,
        ?string $deviceId = null,
        ?array $oldValue = null,
        ?array $newValue = null,
        ?string $reason = null,
    ): AuditLog {
        return AuditLog::query()->create([
            'actor_id' => $actor?->id,
            'target_user_id' => $targetUser?->id,
            'action' => $action,
            'request_id' => $requestId,
            'device_id' => $deviceId,
            'old_value_json' => $oldValue,
            'new_value_json' => $newValue,
            'reason' => $reason,
            'created_at' => now(),
        ]);
    }
}
