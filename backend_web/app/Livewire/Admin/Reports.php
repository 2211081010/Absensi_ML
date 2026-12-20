<?php

namespace App\Livewire\Admin;

use App\Services\AttendanceReportService;
use Carbon\CarbonImmutable;
use Illuminate\Pagination\LengthAwarePaginator;
use Livewire\Attributes\Layout;
use Livewire\Component;
use Livewire\WithPagination;
use Symfony\Component\HttpFoundation\StreamedResponse;

#[Layout('layouts.app')]
class Reports extends Component
{
    use WithPagination;

    public string $dateFrom = '';

    public string $dateTo = '';

    public string $search = '';

    public string $statusFilter = '';

    public function mount(): void
    {
        $today = CarbonImmutable::now()->toDateString();
        $this->dateFrom = $today;
        $this->dateTo = $today;
    }

    public function updatingDateFrom(): void
    {
        $this->resetPage();
    }

    public function updatingDateTo(): void
    {
        $this->resetPage();
    }

    public function updatingSearch(): void
    {
        $this->resetPage();
    }

    public function updatingStatusFilter(): void
    {
        $this->resetPage();
    }

    public function setPreset(string $preset): void
    {
        $today = CarbonImmutable::now();
        if ($preset === 'today') {
            $this->dateFrom = $today->toDateString();
            $this->dateTo = $today->toDateString();
        } elseif ($preset === '7d') {
            $this->dateFrom = $today->subDays(6)->toDateString();
            $this->dateTo = $today->toDateString();
        } elseif ($preset === 'month') {
            $this->dateFrom = $today->startOfMonth()->toDateString();
            $this->dateTo = $today->toDateString();
        }

        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $today = CarbonImmutable::now()->toDateString();
        $this->dateFrom = $today;
        $this->dateTo = $today;
        $this->search = '';
        $this->statusFilter = '';
        $this->resetPage();
    }

    public function exportCsv(AttendanceReportService $reportService): StreamedResponse
    {
        [$from, $to] = $this->resolvedDateRange();
        $report = $reportService->buildDailyReport($from, $to, $this->search, $this->statusFilter);

        $filename = "rekap-kehadiran-{$from->format('Ymd')}-{$to->format('Ymd')}.csv";

        return response()->streamDownload(function () use ($reportService, $report): void {
            $handle = fopen('php://output', 'w');
            if ($handle !== false) {
                $reportService->writeDailyCsvToStream($handle, $report['rows']);
                fclose($handle);
            }
        }, $filename, [
            'Content-Type' => 'text/csv; charset=UTF-8',
        ]);
    }

    /**
     * @return array{0: CarbonImmutable, 1: CarbonImmutable, 2: bool}
     */
    private function resolvedDateRange(): array
    {
        $today = CarbonImmutable::now();
        $from = $this->dateFrom !== '' ? CarbonImmutable::parse($this->dateFrom)->startOfDay() : $today->startOfDay();
        $to = $this->dateTo !== '' ? CarbonImmutable::parse($this->dateTo)->startOfDay() : $from;

        if ($from->greaterThan($to)) {
            [$from, $to] = [$to, $from];
        }

        $clamped = false;
        if ($from->diffInDays($to) > 30) {
            $from = $to->subDays(30);
            $clamped = true;
        }

        return [$from, $to, $clamped];
    }

    public function render(AttendanceReportService $reportService)
    {
        [$from, $to, $rangeClamped] = $this->resolvedDateRange();
        $report = $reportService->buildDailyReport($from, $to, $this->search, $this->statusFilter);

        $perPage = 15;
        $page = $this->getPage();
        $allRows = $report['rows'];
        $paginatedRows = new LengthAwarePaginator(
            $allRows->forPage($page, $perPage)->values(),
            $allRows->count(),
            $perPage,
            $page,
            ['path' => request()->url(), 'query' => request()->query()],
        );

        return view('livewire.admin.reports', [
            'rows' => $paginatedRows,
            'summary' => $report['summary'],
            'rangeFrom' => $from->toDateString(),
            'rangeTo' => $to->toDateString(),
            'rangeClamped' => $rangeClamped,
        ]);
    }
}
