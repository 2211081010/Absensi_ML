<?php

namespace App\Livewire\Admin;

use App\Livewire\Concerns\WithTablePagination;
use App\Models\EvaluationLog;
use App\Models\User;
use App\Services\EvaluationCleanupService;
use App\Services\EvaluationCsvExporter;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Auth;
use Illuminate\Validation\Rule;
use Livewire\Attributes\Layout;
use Livewire\Component;
use Symfony\Component\HttpFoundation\StreamedResponse;

#[Layout('layouts.app')]
class EvaluationExport extends Component
{
    use WithTablePagination;

    protected function defaultPerPage(): int
    {
        return 25;
    }

    public string $dateFrom = '';

    public string $dateTo = '';

    public string $userId = '';

    public string $decisionFilter = '';

    public string $testLabelFilter = '';

    public string $modeFilter = '';

    public bool $showDeleteModal = false;

    public string $deleteScope = EvaluationCleanupService::SCOPE_PROBE_ONLY;

    public ?int $deletingLogId = null;

    public string $deleteConfirmText = '';

    public string $deleteReason = '';

    public function updatingDateFrom(): void
    {
        $this->resetPage();
    }

    public function updatingDateTo(): void
    {
        $this->resetPage();
    }

    public function updatingUserId(): void
    {
        $this->resetPage();
    }

    public function updatingDecisionFilter(): void
    {
        $this->resetPage();
    }

    public function updatingTestLabelFilter(): void
    {
        $this->resetPage();
    }

    public function updatingModeFilter(): void
    {
        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $this->reset(['dateFrom', 'dateTo', 'userId', 'decisionFilter', 'testLabelFilter', 'modeFilter']);
        $this->resetPage();
    }

    public function openBatchDeleteModal(string $scope = EvaluationCleanupService::SCOPE_PROBE_ONLY): void
    {
        $this->ensureCleanupAllowed();

        $allowedScope = in_array($scope, [
            EvaluationCleanupService::SCOPE_PROBE_ONLY,
            EvaluationCleanupService::SCOPE_FILTERED_ALL,
        ], true) ? $scope : EvaluationCleanupService::SCOPE_PROBE_ONLY;

        $this->resetValidation();
        $this->deleteScope = $allowedScope;
        $this->deletingLogId = null;
        $this->deleteConfirmText = '';
        $this->deleteReason = '';
        $this->showDeleteModal = true;
    }

    public function openSingleDeleteModal(int $logId): void
    {
        $this->ensureCleanupAllowed();

        EvaluationLog::query()->findOrFail($logId);

        $this->resetValidation();
        $this->deleteScope = EvaluationCleanupService::SCOPE_SINGLE;
        $this->deletingLogId = $logId;
        $this->deleteConfirmText = '';
        $this->deleteReason = '';
        $this->showDeleteModal = true;
    }

    public function updatedDeleteScope(): void
    {
        $this->deleteConfirmText = '';
        $this->resetValidation('deleteConfirmText');
    }

    public function deleteEvaluationData(EvaluationCleanupService $cleanup): void
    {
        $this->ensureCleanupAllowed();

        $this->validate([
            'deleteScope' => ['required', Rule::in([
                EvaluationCleanupService::SCOPE_PROBE_ONLY,
                EvaluationCleanupService::SCOPE_FILTERED_ALL,
                EvaluationCleanupService::SCOPE_SINGLE,
            ])],
            'deleteConfirmText' => ['required', 'string', function (string $attribute, mixed $value, \Closure $fail): void {
                if (trim((string) $value) !== 'HAPUS') {
                    $fail('Ketik HAPUS (huruf besar) untuk mengonfirmasi penghapusan.');
                }
            }],
            'deleteReason' => ['nullable', 'string', 'max:255'],
        ]);

        if ($this->deleteScope === EvaluationCleanupService::SCOPE_SINGLE && $this->deletingLogId === null) {
            $this->addError('deleteScope', 'Log evaluasi target tidak ditemukan.');

            return;
        }

        $actor = Auth::user();
        abort_unless($actor instanceof User, 403);

        $uid = $this->userId !== '' ? (int) $this->userId : null;

        $result = $cleanup->delete(
            actor: $actor,
            scope: $this->deleteScope,
            from: $this->dateFrom ?: null,
            to: $this->dateTo ?: null,
            userId: $uid,
            decision: $this->decisionFilter ?: null,
            testLabel: $this->testLabelFilter ?: null,
            mode: $this->modeFilter ?: null,
            singleLogId: $this->deleteScope === EvaluationCleanupService::SCOPE_SINGLE ? $this->deletingLogId : null,
            reason: $this->deleteReason ?: null,
        );

        $wasSingle = $this->deleteScope === EvaluationCleanupService::SCOPE_SINGLE;
        $this->showDeleteModal = false;
        $this->deletingLogId = null;
        $this->deleteConfirmText = '';
        $this->deleteReason = '';
        $this->resetValidation();

        if (! $wasSingle) {
            $this->resetPage();
        }

        if ($result['deleted_logs'] === 0 && $result['deleted_events'] === 0) {
            session()->flash('status', 'Tidak ada data evaluasi yang cocok untuk dihapus.');

            return;
        }

        $message = sprintf(
            'Berhasil menghapus %d log evaluasi, %d absensi terkait, %d folder debug, dan %d foto absensi.',
            $result['deleted_logs'],
            $result['deleted_events'],
            $result['deleted_debug_dirs'],
            $result['deleted_photos'],
        );

        session()->flash('status', $message);

        if ($result['storage_failures'] > 0) {
            session()->flash(
                'warning',
                sprintf(
                    '%d item file/folder di storage privat gagal dihapus otomatis. Periksa log server atau bersihkan manual di bucket Supabase.',
                    $result['storage_failures'],
                ),
            );
        }
    }

    private function ensureCleanupAllowed(): void
    {
        $user = Auth::user();
        abort_unless($user instanceof User && $user->hasRole('admin'), 403);
        abort_unless((bool) config('services.evaluation.enabled'), 403, 'Fitur hapus data evaluasi hanya aktif saat EVALUATION_MODE_ENABLED=true.');
    }

    private function hasActiveFilters(): bool
    {
        return $this->dateFrom !== ''
            || $this->dateTo !== ''
            || $this->userId !== ''
            || $this->decisionFilter !== ''
            || $this->testLabelFilter !== ''
            || $this->modeFilter !== '';
    }

    public function downloadCsv(EvaluationCsvExporter $exporter): StreamedResponse
    {
        $uid = $this->userId !== '' ? (int) $this->userId : null;
        $timestamp = CarbonImmutable::now()->format('Ymd_His');
        $filename = "evaluation_metrics_{$timestamp}.csv";

        return response()->streamDownload(function () use ($exporter, $uid): void {
            $handle = fopen('php://output', 'w');
            if ($handle !== false) {
                $exporter->writeToStream(
                    stream: $handle,
                    from: $this->dateFrom ?: null,
                    to: $this->dateTo ?: null,
                    userId: $uid,
                    decision: $this->decisionFilter ?: null,
                    testLabel: $this->testLabelFilter ?: null,
                    mode: $this->modeFilter ?: null,
                );
                fclose($handle);
            }
        }, $filename, [
            'Content-Type' => 'text/csv; charset=UTF-8',
        ]);
    }

    public function render(EvaluationCsvExporter $exporter, EvaluationCleanupService $cleanup)
    {
        $uid = $this->userId !== '' ? (int) $this->userId : null;
        $evaluationModeEnabled = (bool) config('services.evaluation.enabled');

        $summary = $exporter->summarize(
            from: $this->dateFrom ?: null,
            to: $this->dateTo ?: null,
            userId: $uid,
            decision: $this->decisionFilter ?: null,
            testLabel: $this->testLabelFilter ?: null,
            mode: $this->modeFilter ?: null,
        );

        $events = $this->paginateQuery(
            $exporter->filteredQuery(
                from: $this->dateFrom ?: null,
                to: $this->dateTo ?: null,
                userId: $uid,
                decision: $this->decisionFilter ?: null,
                testLabel: $this->testLabelFilter ?: null,
                mode: $this->modeFilter ?: null,
            )->reorder('id', 'desc')
        );

        $testLabels = EvaluationLog::query()
            ->whereNotNull('test_label')
            ->where('test_label', '!=', '')
            ->distinct()
            ->orderBy('test_label')
            ->pluck('test_label');

        $users = User::query()
            ->orderBy('name')
            ->get(['id', 'name', 'employee_number']);

        $deletePreview = null;
        $deletingLog = null;

        if ($evaluationModeEnabled && $this->showDeleteModal) {
            $deletePreview = $cleanup->preview(
                scope: $this->deleteScope,
                from: $this->dateFrom ?: null,
                to: $this->dateTo ?: null,
                userId: $uid,
                decision: $this->decisionFilter ?: null,
                testLabel: $this->testLabelFilter ?: null,
                mode: $this->modeFilter ?: null,
                singleLogId: $this->deleteScope === EvaluationCleanupService::SCOPE_SINGLE ? $this->deletingLogId : null,
            );

            if ($this->deleteScope === EvaluationCleanupService::SCOPE_SINGLE && $this->deletingLogId !== null) {
                $deletingLog = EvaluationLog::query()->with('user')->find($this->deletingLogId);
            }
        }

        return view('livewire.admin.evaluation-export', [
            'summary' => $summary,
            'events' => $events,
            'testLabels' => $testLabels,
            'users' => $users,
            'evaluationModeEnabled' => $evaluationModeEnabled,
            'hasActiveFilters' => $this->hasActiveFilters(),
            'deletePreview' => $deletePreview,
            'deletingLog' => $deletingLog,
        ]);
    }
}
