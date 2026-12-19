<?php

namespace App\Models;

use App\Enums\EnrollMode;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class FaceTemplate extends Model
{
    protected $fillable = [
        'user_id',
        'model_version',
        'embedding_dim',
        'centroid_vector',
        'l2_normalized',
        'enroll_mode',
        'enroll_count',
        'is_active',
        'rollback_from_template_id',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'embedding_dim' => 'integer',
            'l2_normalized' => 'boolean',
            'enroll_mode' => EnrollMode::class,
            'enroll_count' => 'integer',
            'is_active' => 'boolean',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function samples(): HasMany
    {
        return $this->hasMany(FaceTemplateSample::class, 'template_id');
    }

    public function rollbackSource(): BelongsTo
    {
        return $this->belongsTo(self::class, 'rollback_from_template_id');
    }
}
