<?php

namespace App\Livewire\Admin;

use App\Models\EvaluationLog;
use App\Models\User;
use App\Services\EvaluationCsvExporter;
use Carbon\CarbonImmutable;
use Livewire\Attributes\Layout;
use Livewire\Component;
use Livewire\WithPagination;
use Symfony\Component\HttpFoundation\StreamedResponse;

#[Layout('layouts.app')]
class EvaluationExport extends Component
{
    use WithPagination;

    public string $dateFrom = '';

    public string $dateTo = '';

    public string $userId = '';

    public string $decisionFilter = '';

    public string $testLabelFilter = '';

    public string $modeFilter = '';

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

    public function render(EvaluationCsvExporter $exporter)
    {
        $uid = $this->userId !== '' ? (int) $this->userId : null;

        $summary = $exporter->summarize(
            from: $this->dateFrom ?: null,
            to: $this->dateTo ?: null,
            userId: $uid,
            decision: $this->decisionFilter ?: null,
            testLabel: $this->testLabelFilter ?: null,
            mode: $this->modeFilter ?: null,
        );

        $events = $exporter->filteredQuery(
            from: $this->dateFrom ?: null,
            to: $this->dateTo ?: null,
            userId: $uid,
            decision: $this->decisionFilter ?: null,
            testLabel: $this->testLabelFilter ?: null,
            mode: $this->modeFilter ?: null,
        )
            ->reorder('id', 'desc')
            ->paginate(15);

        $testLabels = EvaluationLog::query()
            ->whereNotNull('test_label')
            ->where('test_label', '!=', '')
            ->distinct()
            ->orderBy('test_label')
            ->pluck('test_label');

        $users = User::query()
            ->orderBy('name')
            ->get(['id', 'name', 'employee_number']);

        return view('livewire.admin.evaluation-export', [
            'summary' => $summary,
            'events' => $events,
            'testLabels' => $testLabels,
            'users' => $users,
        ]);
    }
}
