<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\Cache;

class AttendanceSetting extends Model
{
    public const CURRENT_CACHE_KEY = 'attendance_setting:current';

    protected $fillable = [
        'work_start_time',
        'work_end_time',
        'check_in_open_time',
        'check_out_close_time',
        'late_tolerance_minutes',
        'early_leave_tolerance_minutes',
        'work_days',
        'threshold_accept',
        'threshold_soft_reject',
        'threshold_fas',
        'min_det_score',
    ];

    protected static function booted(): void
    {
        static::saved(static function (): void {
            Cache::forget(self::CURRENT_CACHE_KEY);
        });

        static::deleted(static function (): void {
            Cache::forget(self::CURRENT_CACHE_KEY);
        });
    }

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'work_days' => 'array',
            'late_tolerance_minutes' => 'integer',
            'early_leave_tolerance_minutes' => 'integer',
            'threshold_accept' => 'float',
            'threshold_soft_reject' => 'float',
            'threshold_fas' => 'float',
            'min_det_score' => 'float',
        ];
    }

    /**
     * Mengambil baris konfigurasi tunggal sistem (single-tenant) dengan cache otomatis.
     */
    public static function current(): self
    {
        return Cache::remember(self::CURRENT_CACHE_KEY, 300, static function (): self {
            return static::query()->firstOrCreate([], [
                'work_start_time' => '08:00:00',
                'work_end_time' => '17:00:00',
                'check_in_open_time' => '06:00:00',
                'check_out_close_time' => '21:00:00',
                'late_tolerance_minutes' => 10,
                'early_leave_tolerance_minutes' => 10,
                'work_days' => [1, 2, 3, 4, 5],
                'threshold_accept' => 0.5000,
                'threshold_soft_reject' => 0.3000,
                'threshold_fas' => 0.5000,
                'min_det_score' => 0.6500,
            ]);
        });
    }
}
