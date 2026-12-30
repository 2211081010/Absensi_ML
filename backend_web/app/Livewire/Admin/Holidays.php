<?php

namespace App\Livewire\Admin;

use App\Enums\HolidayType;
use App\Livewire\Concerns\WithTablePagination;
use App\Models\Holiday;
use Illuminate\Validation\Rule;
use Livewire\Attributes\Layout;
use Livewire\Component;

#[Layout('layouts.app')]
class Holidays extends Component
{
    use WithTablePagination;

    public string $search = '';

    public string $typeFilter = '';

    public string $yearFilter = '';

    public bool $showForm = false;

    public ?int $editingId = null;

    public bool $showDeleteModal = false;

    public ?int $deletingId = null;

    public string $deletingName = '';

    public string $date = '';

    public string $name = '';

    public string $type = 'national';

    public function updatingSearch(): void
    {
        $this->resetPage();
    }

    public function updatingTypeFilter(): void
    {
        $this->resetPage();
    }

    public function updatingYearFilter(): void
    {
        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $this->reset(['search', 'typeFilter', 'yearFilter']);
        $this->resetPage();
    }

    public function openCreate(): void
    {
        $this->resetForm();
        $this->showForm = true;
    }

    public function openEdit(int $holidayId): void
    {
        $holiday = Holiday::query()->findOrFail($holidayId);
        $this->resetValidation();
        $this->editingId = $holiday->id;
        $this->date = $holiday->date->toDateString();
        $this->name = $holiday->name;
        $this->type = $holiday->type->value;
        $this->showForm = true;
    }

    public function save(): void
    {
        $validated = $this->validate([
            'date' => ['required', 'date', Rule::unique('holidays', 'date')->ignore($this->editingId)],
            'name' => ['required', 'string', 'max:120'],
            'type' => ['required', 'in:national,custom'],
        ]);

        if ($this->editingId) {
            $holiday = Holiday::query()->findOrFail($this->editingId);
            $holiday->update([
                'date' => $validated['date'],
                'name' => $validated['name'],
                'type' => HolidayType::from($validated['type']),
            ]);
            session()->flash('status', 'Hari libur berhasil diperbarui.');
        } else {
            Holiday::query()->create([
                'date' => $validated['date'],
                'name' => $validated['name'],
                'type' => HolidayType::from($validated['type']),
                'is_active' => true,
                'created_by' => auth()->id(),
            ]);
            session()->flash('status', 'Hari libur berhasil ditambahkan.');
        }

        $this->resetForm();
    }

    public function toggleActive(int $holidayId): void
    {
        $holiday = Holiday::query()->findOrFail($holidayId);
        $holiday->update(['is_active' => ! $holiday->is_active]);
    }

    public function confirmDelete(int $holidayId): void
    {
        $holiday = Holiday::query()->findOrFail($holidayId);
        $this->deletingId = $holiday->id;
        $this->deletingName = "{$holiday->name} ({$holiday->date->toDateString()})";
        $this->showDeleteModal = true;
    }

    public function deleteConfirmed(): void
    {
        if (! $this->deletingId) {
            return;
        }

        $this->deleteHoliday($this->deletingId);
        $this->reset(['showDeleteModal', 'deletingId', 'deletingName']);
    }

    public function deleteHoliday(int $holidayId): void
    {
        Holiday::query()->findOrFail($holidayId)->delete();
        session()->flash('status', 'Hari libur berhasil dihapus.');
    }

    private function resetForm(): void
    {
        $this->reset(['showForm', 'editingId', 'date', 'name']);
        $this->type = 'national';
        $this->resetValidation();
    }

    public function render()
    {
        $holidays = $this->paginateQuery(
            Holiday::query()
                ->with('creator')
                ->when($this->search !== '', function ($query): void {
                    $term = '%'.mb_strtolower(trim($this->search)).'%';
                    $query->whereRaw('LOWER(name) LIKE ?', [$term]);
                })
                ->when($this->typeFilter !== '', function ($query): void {
                    $query->where('type', $this->typeFilter);
                })
                ->when($this->yearFilter !== '', function ($query): void {
                    $year = (int) $this->yearFilter;
                    $query->whereBetween('date', ["{$year}-01-01", "{$year}-12-31"]);
                })
                ->orderByDesc('date')
        );

        $availableYears = Holiday::query()
            ->select('date')
            ->orderByDesc('date')
            ->get()
            ->map(fn (Holiday $h) => $h->date->year)
            ->unique()
            ->values();

        if ($availableYears->isEmpty()) {
            $availableYears = collect([now()->year]);
        }

        return view('livewire.admin.holidays', [
            'holidays' => $holidays,
            'availableYears' => $availableYears,
        ]);
    }
}
