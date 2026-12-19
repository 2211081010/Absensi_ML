<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class FaceTemplateSample extends Model
{
    public $timestamps = false;

    protected $fillable = [
        'template_id',
        'sample_photo_path',
        'det_score',
        'fas_score',
        'bbox_json',
        'landmarks_json',
        'created_at',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'det_score' => 'float',
            'fas_score' => 'float',
            'bbox_json' => 'array',
            'landmarks_json' => 'array',
            'created_at' => 'datetime',
        ];
    }

    public function template(): BelongsTo
    {
        return $this->belongsTo(FaceTemplate::class, 'template_id');
    }
}
