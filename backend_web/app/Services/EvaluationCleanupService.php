<?php

namespace App\Services;

use App\Enums\AuditAction;
use App\Models\AttendanceEvent;
use App\Models\EvaluationLog;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;

class EvaluationCleanupService
{
    public const SCOPE_PROBE_ONLY = 'probe_only';

    public const SCOPE_FILTERED_ALL = 'filtered_all';

    public const SCOPE_SINGLE = 'single';

    public function __construct(
        private readonly EvaluationCsvExporter $exporter,
        private readonly AuditLogger $auditLogger,
    ) {}

    /**
     * Menghitung dampak penghapusan sebelum Admin menekan konfirmasi.
     *
     * @return array{
     *   log_count: int,
     *   attendance_event_count: int,
     *   debug_dir_count: int,
     *   photo_count: int
     * }
     */
    public function preview(
        string $scope,
        ?string $from = null,
        ?string $to = null,
        ?int $userId = null,
        ?string $decision = null,
        ?string $testLabel = null,
        ?string $mode = null,
        ?int $singleLogId = null,
    ): array {
        $logs = $this->resolveTargetLogs($scope, $from, $to, $userId, $decision, $testLabel, $mode, $singleLogId);

        if ($logs->isEmpty()) {
            return [
                'log_count' => 0,
                'attendance_event_count' => 0,
                'debug_dir_count' => 0,
                'photo_count' => 0,
            ];
        }

        $logIds = $logs->pluck('id')->map(fn ($id) => (int) $id)->all();
        $deletableEventIds = $scope === self::SCOPE_PROBE_ONLY
            ? []
            : $this->resolveDeletableEventIds($logs, $logIds);

        $eventPhotoPaths = $deletableEventIds === []
            ? []
            : $this->fetchAttendancePhotoPaths($deletableEventIds);

        $candidatePhotos = $this->normalizeUniquePaths(
            array_merge(
                $logs->pluck('photo_path')->all(),
                $eventPhotoPaths,
            ),
            'attendances/',
        );

        $candidateDebugDirs = $this->normalizeUniquePaths(
            $logs->pluck('debug_crops_dir')->all(),
            'evaluation_debug/',
        );

        $orphanedPhotos = $this->filterUnreferencedPhotoPaths($candidatePhotos, $logIds, $deletableEventIds);
        $orphanedDebugDirs = $this->filterUnreferencedDebugDirs($candidateDebugDirs, $logIds);

        return [
            'log_count' => count($logIds),
            'attendance_event_count' => count($deletableEventIds),
            'debug_dir_count' => count($orphanedDebugDirs),
            'photo_count' => count($orphanedPhotos),
        ];
    }

    /**
     * Menghapus log evaluasi (dan opsional AttendanceEvent terkait), membersihkan file privat
     * yang tidak lagi direferensikan baris lain, meng-invalidate cache badge, dan mencatat audit log.
     *
     * @return array{
     *   deleted_logs: int,
     *   deleted_events: int,
     *   deleted_debug_dirs: int,
     *   deleted_photos: int,
     *   storage_failures: int
     * }
     */
    public function delete(
        User $actor,
        string $scope,
        ?string $from = null,
        ?string $to = null,
        ?int $userId = null,
        ?string $decision = null,
        ?string $testLabel = null,
        ?string $mode = null,
        ?int $singleLogId = null,
        ?string $reason = null,
    ): array {
        $result = DB::transaction(function () use (
            $scope,
            $from,
            $to,
            $userId,
            $decision,
            $testLabel,
            $mode,
            $singleLogId,
        ): array {
            $logs = $this->resolveTargetLogs($scope, $from, $to, $userId, $decision, $testLabel, $mode, $singleLogId);

            if ($logs->isEmpty()) {
                return [
                    'deleted_logs' => 0,
                    'deleted_events' => 0,
                    'debug_dirs_to_delete' => [],
                    'photos_to_delete' => [],
                ];
            }

            $logIds = $logs->pluck('id')->map(fn ($id) => (int) $id)->all();
            $deletableEventIds = $scope === self::SCOPE_PROBE_ONLY
                ? []
                : $this->resolveDeletableEventIds($logs, $logIds);

            $eventPhotoPaths = $deletableEventIds === []
                ? []
                : $this->fetchAttendancePhotoPaths($deletableEventIds);

            $candidatePhotos = $this->normalizeUniquePaths(
                array_merge(
                    $logs->pluck('photo_path')->all(),
                    $eventPhotoPaths,
                ),
                'attendances/',
            );

            $candidateDebugDirs = $this->normalizeUniquePaths(
                $logs->pluck('debug_crops_dir')->all(),
                'evaluation_debug/',
            );

            $deletedLogs = 0;
            foreach (array_chunk($logIds, 500) as $chunk) {
                $deletedLogs += EvaluationLog::query()->whereIn('id', $chunk)->delete();
            }

            $deletedEvents = 0;
            if ($deletableEventIds !== []) {
                foreach (array_chunk($deletableEventIds, 500) as $chunk) {
                    $deletedEvents += AttendanceEvent::query()->whereIn('id', $chunk)->delete();
                }
            }

            $photosToDelete = $this->filterUnreferencedPhotoPaths($candidatePhotos, [], []);
            $debugDirsToDelete = $this->filterUnreferencedDebugDirs($candidateDebugDirs, []);

            return [
                'deleted_logs' => $deletedLogs,
                'deleted_events' => $deletedEvents,
                'debug_dirs_to_delete' => $debugDirsToDelete,
                'photos_to_delete' => $photosToDelete,
            ];
        });

        if ($result['deleted_logs'] === 0 && $result['deleted_events'] === 0) {
            return [
                'deleted_logs' => 0,
                'deleted_events' => 0,
                'deleted_debug_dirs' => 0,
                'deleted_photos' => 0,
                'storage_failures' => 0,
            ];
        }

        if ($result['deleted_events'] > 0) {
            AttendanceReportService::forgetPendingSoftRejectCount();
        }

        $mediaDisk = (string) config('filesystems.private_media_disk', 'local');
        $deletedDebugDirs = 0;
        $deletedPhotos = 0;
        $storageFailures = 0;

        foreach ($result['debug_dirs_to_delete'] as $dir) {
            try {
                if (Storage::disk($mediaDisk)->deleteDirectory($dir)) {
                    $deletedDebugDirs++;
                }
            } catch (\Throwable $e) {
                $storageFailures++;
                Log::warning('Gagal menghapus direktori debug evaluasi.', [
                    'disk' => $mediaDisk,
                    'dir' => $dir,
                    'error' => $e->getMessage(),
                ]);
            }
        }

        foreach ($result['photos_to_delete'] as $path) {
            try {
                if (Storage::disk($mediaDisk)->delete($path)) {
                    $deletedPhotos++;
                }
            } catch (\Throwable $e) {
                $storageFailures++;
                Log::warning('Gagal menghapus foto absensi uji.', [
                    'disk' => $mediaDisk,
                    'path' => $path,
                    'error' => $e->getMessage(),
                ]);
            }
        }

        $this->auditLogger->log(
            action: AuditAction::EVALUATION_DATA_DELETED,
            actor: $actor,
            newValue: [
                'scope' => $scope,
                'single_log_id' => $singleLogId,
                'filters' => array_filter([
                    'from' => $from,
                    'to' => $to,
                    'user_id' => $userId,
                    'decision' => $decision,
                    'test_label' => $testLabel,
                    'mode' => $mode,
                ], fn ($v) => $v !== null && $v !== ''),
                'deleted_evaluation_logs' => $result['deleted_logs'],
                'deleted_attendance_events' => $result['deleted_events'],
                'deleted_debug_dirs' => $deletedDebugDirs,
                'deleted_photos' => $deletedPhotos,
                'storage_failures' => $storageFailures,
            ],
            reason: $reason !== null && trim($reason) !== '' ? trim($reason) : null,
        );

        return [
            'deleted_logs' => $result['deleted_logs'],
            'deleted_events' => $result['deleted_events'],
            'deleted_debug_dirs' => $deletedDebugDirs,
            'deleted_photos' => $deletedPhotos,
            'storage_failures' => $storageFailures,
        ];
    }

    /**
     * @return Collection<int, EvaluationLog>
     */
    private function resolveTargetLogs(
        string $scope,
        ?string $from,
        ?string $to,
        ?int $userId,
        ?string $decision,
        ?string $testLabel,
        ?string $mode,
        ?int $singleLogId,
    ): Collection {
        if ($scope === self::SCOPE_SINGLE) {
            if ($singleLogId === null) {
                return collect();
            }

            return EvaluationLog::query()
                ->whereKey($singleLogId)
                ->get(['id', 'attendance_event_id', 'photo_path', 'debug_crops_dir']);
        }

        $query = $this->exporter->filteredQuery($from, $to, $userId, $decision, $testLabel, $mode)
            ->without('user');

        if ($scope === self::SCOPE_PROBE_ONLY) {
            $query->where('is_evaluation_probe', true);
        }

        return $query->get(['id', 'attendance_event_id', 'photo_path', 'debug_crops_dir']);
    }

    /**
     * Hanya menghapus AttendanceEvent yang tidak lagi dirujuk oleh EvaluationLog tersisa
     * (menjaga event resmi apabila yang dihapus hanya satu baris retry lama).
     *
     * @param  Collection<int, EvaluationLog>  $targetLogs
     * @param  list<int>  $targetLogIds
     * @return list<int>
     */
    private function resolveDeletableEventIds(Collection $targetLogs, array $targetLogIds): array
    {
        $candidateEventIds = $targetLogs
            ->pluck('attendance_event_id')
            ->filter(fn ($id) => $id !== null)
            ->map(fn ($id) => (int) $id)
            ->unique()
            ->values()
            ->all();

        if ($candidateEventIds === []) {
            return [];
        }

        $stillReferencedEventIds = [];
        foreach (array_chunk($candidateEventIds, 500) as $chunk) {
            $query = EvaluationLog::query()
                ->whereIn('attendance_event_id', $chunk);

            $this->excludeLogIds($query, $targetLogIds);

            $stillReferencedEventIds = array_merge(
                $stillReferencedEventIds,
                $query->distinct()->pluck('attendance_event_id')->map(fn ($id) => (int) $id)->all(),
            );
        }

        $stillReferencedMap = array_flip($stillReferencedEventIds);

        return array_values(array_filter(
            $candidateEventIds,
            fn (int $id) => ! isset($stillReferencedMap[$id]),
        ));
    }

    /**
     * @param  list<int>  $eventIds
     * @return list<string|null>
     */
    private function fetchAttendancePhotoPaths(array $eventIds): array
    {
        $paths = [];
        foreach (array_chunk($eventIds, 500) as $chunk) {
            $paths = array_merge(
                $paths,
                AttendanceEvent::query()
                    ->whereIn('id', $chunk)
                    ->whereNotNull('photo_path')
                    ->pluck('photo_path')
                    ->all(),
            );
        }

        return $paths;
    }

    /**
     * @param  array<int, mixed>  $paths
     * @return list<string>
     */
    private function normalizeUniquePaths(array $paths, string $allowedPrefix): array
    {
        $normalized = [];
        foreach ($paths as $raw) {
            if (! is_string($raw)) {
                continue;
            }
            $clean = trim(str_replace('\\', '/', $raw));
            $clean = ltrim($clean, '/');
            if ($clean === '' || str_contains($clean, '..') || ! str_starts_with($clean, $allowedPrefix)) {
                continue;
            }
            $normalized[$clean] = true;
        }

        return array_keys($normalized);
    }

    /**
     * @param  list<string>  $paths
     * @param  list<int>  $excludedLogIds
     * @param  list<int>  $excludedEventIds
     * @return list<string>
     */
    private function filterUnreferencedPhotoPaths(array $paths, array $excludedLogIds, array $excludedEventIds): array
    {
        if ($paths === []) {
            return [];
        }

        $referenced = [];
        foreach (array_chunk($paths, 250) as $chunk) {
            $evalQuery = EvaluationLog::query()->whereIn('photo_path', $chunk);
            $this->excludeLogIds($evalQuery, $excludedLogIds);
            $referenced = array_merge($referenced, $evalQuery->distinct()->pluck('photo_path')->all());

            $eventQuery = AttendanceEvent::query()->whereIn('photo_path', $chunk);
            $this->excludeEventIds($eventQuery, $excludedEventIds);
            $referenced = array_merge($referenced, $eventQuery->distinct()->pluck('photo_path')->all());
        }

        $referencedMap = array_flip($referenced);

        return array_values(array_filter(
            $paths,
            fn (string $path) => ! isset($referencedMap[$path]),
        ));
    }

    /**
     * @param  list<string>  $dirs
     * @param  list<int>  $excludedLogIds
     * @return list<string>
     */
    private function filterUnreferencedDebugDirs(array $dirs, array $excludedLogIds): array
    {
        if ($dirs === []) {
            return [];
        }

        $referenced = [];
        foreach (array_chunk($dirs, 250) as $chunk) {
            $query = EvaluationLog::query()->whereIn('debug_crops_dir', $chunk);
            $this->excludeLogIds($query, $excludedLogIds);
            $referenced = array_merge($referenced, $query->distinct()->pluck('debug_crops_dir')->all());
        }

        $referencedMap = array_flip($referenced);

        return array_values(array_filter(
            $dirs,
            fn (string $dir) => ! isset($referencedMap[$dir]),
        ));
    }

    /**
     * @param  Builder<EvaluationLog>  $query
     * @param  list<int>  $logIds
     */
    private function excludeLogIds(Builder $query, array $logIds): void
    {
        foreach (array_chunk($logIds, 500) as $chunk) {
            $query->whereNotIn('id', $chunk);
        }
    }

    /**
     * @param  Builder<AttendanceEvent>  $query
     * @param  list<int>  $eventIds
     */
    private function excludeEventIds(Builder $query, array $eventIds): void
    {
        foreach (array_chunk($eventIds, 500) as $chunk) {
            $query->whereNotIn('id', $chunk);
        }
    }
}
