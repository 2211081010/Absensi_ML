<?php

namespace App\Livewire\Concerns;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Pagination\Paginator;
use Illuminate\Support\Collection;
use Livewire\WithPagination;

trait WithTablePagination
{
    use WithPagination;

    /**
     * Sentinel 0 menandakan nilai akan diinisialisasi ke defaultPerPage().
     * Tipe mixed mencegah TypeError bila query string URL dimanipulasi (mis. ?per_page=abc atau array).
     */
    public mixed $perPage = 0;

    /**
     * Opsi jumlah baris per halaman yang diizinkan (whitelist server-side).
     *
     * @return list<int>
     */
    public function perPageOptions(): array
    {
        return [10, 25, 50, 100];
    }

    /**
     * Default jumlah baris per halaman untuk komponen ini.
     * Override pada komponen dengan dataset lebih padat (mis. Reports & EvaluationExport).
     */
    protected function defaultPerPage(): int
    {
        return 10;
    }

    /**
     * Sinkronisasi ?per_page= pada URL; disembunyikan bila sama dengan nilai default komponen.
     *
     * @return array<string, array<string, mixed>>
     */
    public function queryStringWithTablePagination(): array
    {
        return [
            'perPage' => [
                'as' => 'per_page',
                'history' => true,
                'except' => $this->defaultPerPage(),
            ],
        ];
    }

    public function mountWithTablePagination(): void
    {
        $this->perPage = $this->sanitizedPerPage($this->perPage);
    }

    public function hydrateWithTablePagination(): void
    {
        $this->perPage = $this->sanitizedPerPage($this->perPage);
    }

    /**
     * Saat jumlah baris per halaman diubah, hitung ulang nomor halaman agar
     * item pertama yang sedang dilihat pengguna tetap berada di halaman baru.
     */
    public function updatingPerPage(mixed $value): void
    {
        $oldPerPage = $this->sanitizedPerPage($this->perPage);
        $newPerPage = $this->sanitizedPerPage($value);

        if ($oldPerPage === $newPerPage) {
            return;
        }

        $currentPage = max(1, (int) $this->getPage());
        $firstVisibleZeroIndex = ($currentPage - 1) * $oldPerPage;
        $targetPage = intdiv($firstVisibleZeroIndex, $newPerPage) + 1;

        $this->setPage($targetPage);
    }

    public function updatedPerPage(mixed $value): void
    {
        $this->perPage = $this->sanitizedPerPage($value);
    }

    protected function resolvedPerPage(): int
    {
        $sanitized = $this->sanitizedPerPage($this->perPage);
        $this->perPage = $sanitized;

        return $sanitized;
    }

    protected function sanitizedPerPage(mixed $value): int
    {
        $allowed = $this->perPageOptions();
        $default = in_array($this->defaultPerPage(), $allowed, true)
            ? $this->defaultPerPage()
            : $allowed[0];

        if (is_int($value) || (is_string($value) && ctype_digit(trim($value)))) {
            $intValue = (int) trim((string) $value);
            if (in_array($intValue, $allowed, true)) {
                return $intValue;
            }
        }

        return $default;
    }

    /**
     * Menjalankan pagination Eloquent dengan onEachSide(1) dan page clamping otomatis
     * agar tidak pernah menampilkan halaman kosong saat page > lastPage.
     *
     * @template TModel of \Illuminate\Database\Eloquent\Model
     *
     * @param  Builder<TModel>  $query
     * @return LengthAwarePaginator<int, TModel>
     */
    protected function paginateQuery(Builder $query, string $pageName = 'page'): LengthAwarePaginator
    {
        $perPage = $this->resolvedPerPage();
        $currentPage = max(1, (int) $this->getPage($pageName));

        $paginator = (clone $query)->paginate(
            perPage: $perPage,
            pageName: $pageName,
            page: $currentPage,
        );

        if ($paginator->total() > 0 && $currentPage > $paginator->lastPage()) {
            $clampedPage = $paginator->lastPage();
            $this->setPage($clampedPage, $pageName);

            $paginator = (clone $query)->paginate(
                perPage: $perPage,
                pageName: $pageName,
                page: $clampedPage,
            );
        }

        return $paginator->onEachSide(1);
    }

    /**
     * Menjalankan pagination pada Collection in-memory (mis. rekap harian) dengan
     * path resolver aman untuk Livewire, onEachSide(1), dan page clamping otomatis.
     *
     * @template TValue
     *
     * @param  Collection<int, TValue>  $items
     * @return LengthAwarePaginator<int, TValue>
     */
    protected function paginateCollection(Collection $items, string $pageName = 'page'): LengthAwarePaginator
    {
        $perPage = $this->resolvedPerPage();
        $total = $items->count();
        $lastPage = max(1, (int) ceil($total / $perPage));
        $currentPage = max(1, (int) $this->getPage($pageName));

        if ($total > 0 && $currentPage > $lastPage) {
            $currentPage = $lastPage;
            $this->setPage($currentPage, $pageName);
        }

        $paginator = new LengthAwarePaginator(
            items: $items->forPage($currentPage, $perPage)->values(),
            total: $total,
            perPage: $perPage,
            currentPage: $currentPage,
            options: [
                'path' => Paginator::resolveCurrentPath(),
                'pageName' => $pageName,
            ],
        );

        return $paginator->onEachSide(1);
    }
}
