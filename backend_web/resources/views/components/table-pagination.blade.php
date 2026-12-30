@props([
    'paginator',
    'perPageOptions' => [10, 25, 50, 100],
    'perPageModel' => 'perPage',
    'itemLabel' => 'data',
])

@php
    use Illuminate\Contracts\Pagination\LengthAwarePaginator;
    use Illuminate\Pagination\UrlWindow;

    $isLengthAware = $paginator instanceof LengthAwarePaginator;
    $total = $isLengthAware ? $paginator->total() : 0;
    $firstItem = $isLengthAware ? ($paginator->firstItem() ?? 0) : 0;
    $lastItem = $isLengthAware ? ($paginator->lastItem() ?? 0) : 0;
    $currentPage = $paginator->currentPage();
    $lastPage = $isLengthAware ? $paginator->lastPage() : $currentPage;
    $pageName = $paginator->getPageName();

    $elements = [];
    if ($isLengthAware && $paginator->hasPages()) {
        $window = UrlWindow::make($paginator);
        $elements = array_filter([
            $window['first'],
            is_array($window['slider']) ? '...' : null,
            $window['slider'],
            is_array($window['last']) ? '...' : null,
            $window['last'],
        ]);
    }

    $loadingTargets = "previousPage,nextPage,gotoPage,setPage,{$perPageModel}";
    $scrollScript = "const card = \$el.closest('[data-table-card]'); if (card && card.getBoundingClientRect().top < 16) { card.scrollIntoView({ behavior: 'smooth', block: 'start' }); }";
    $selectId = 'per-page-'.md5($pageName.'-'.$itemLabel);
@endphp

@if ($isLengthAware && $total > 0)
    <div
        {{ $attributes->class('border-t border-zinc-100 bg-zinc-50/40 px-4 py-3 dark:border-zinc-800 dark:bg-zinc-950/30 sm:px-5') }}
        data-table-pagination
    >
        <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
            {{-- Kiri: Ringkasan rentang data + pemilih baris per halaman --}}
            <div class="flex flex-wrap items-center justify-between gap-x-4 gap-y-2 sm:justify-start">
                <p
                    class="text-xs text-zinc-500 tabular-nums dark:text-zinc-400"
                    aria-live="polite"
                >
                    Menampilkan
                    <span class="font-semibold text-zinc-800 dark:text-zinc-100">
                        @if ($firstItem === $lastItem)
                            {{ number_format($firstItem, 0, ',', '.') }}
                        @else
                            {{ number_format($firstItem, 0, ',', '.') }}&ndash;{{ number_format($lastItem, 0, ',', '.') }}
                        @endif
                    </span>
                    dari
                    <span class="font-semibold text-zinc-800 dark:text-zinc-100">{{ number_format($total, 0, ',', '.') }}</span>
                    {{ $itemLabel }}
                </p>

                <div class="hidden h-4 w-px bg-zinc-200 dark:bg-zinc-700 sm:block" aria-hidden="true"></div>

                <div class="flex items-center gap-2">
                    <label for="{{ $selectId }}" class="text-xs text-zinc-500 dark:text-zinc-400">
                        Per halaman
                    </label>
                    <select
                        id="{{ $selectId }}"
                        wire:model.live="{{ $perPageModel }}"
                        wire:loading.attr="disabled"
                        wire:target="{{ $loadingTargets }}"
                        aria-label="Jumlah {{ $itemLabel }} per halaman"
                        class="h-8 rounded-lg border border-zinc-200 bg-white px-2.5 text-xs font-medium tabular-nums text-zinc-700 shadow-2xs transition hover:border-zinc-300 focus:border-zinc-400 focus:outline-none focus:ring-2 focus:ring-zinc-900/15 disabled:cursor-not-allowed disabled:opacity-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200 dark:hover:border-zinc-600 dark:focus:border-zinc-500 dark:focus:ring-zinc-100/20"
                    >
                        @foreach ($perPageOptions as $option)
                            <option value="{{ $option }}">{{ $option }}</option>
                        @endforeach
                    </select>
                </div>

                <span
                    wire:loading.flex
                    wire:target="{{ $loadingTargets }}"
                    class="items-center gap-1.5 text-xs text-zinc-500 dark:text-zinc-400"
                    role="status"
                >
                    <svg class="size-3.5 animate-spin text-zinc-400 dark:text-zinc-500" viewBox="0 0 24 24" fill="none" aria-hidden="true">
                        <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="3" />
                        <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8v3a5 5 0 00-5 5H4z" />
                    </svg>
                    <span>Memuat...</span>
                </span>
            </div>

            {{-- Kanan: Kontrol navigasi halaman --}}
            <nav role="navigation" aria-label="Navigasi halaman tabel" class="flex items-center justify-end">
                @if ($paginator->hasPages())
                    {{-- Mobile (< sm): Sebelumnya | Hal. X / Y | Berikutnya --}}
                    <div class="flex w-full items-center justify-between gap-2 sm:hidden">
                        @if ($paginator->onFirstPage())
                            <button
                                type="button"
                                disabled
                                aria-disabled="true"
                                aria-label="Halaman sebelumnya"
                                class="inline-flex min-h-9 items-center gap-1 rounded-lg border border-zinc-200 bg-white/60 px-3 text-xs font-medium text-zinc-300 dark:border-zinc-800 dark:bg-zinc-900/60 dark:text-zinc-600"
                            >
                                <flux:icon.chevron-left variant="micro" />
                                <span>Sebelumnya</span>
                            </button>
                        @else
                            <button
                                type="button"
                                wire:click="previousPage('{{ $pageName }}')"
                                x-on:click="{{ $scrollScript }}"
                                wire:loading.attr="disabled"
                                wire:target="{{ $loadingTargets }}"
                                aria-label="Halaman sebelumnya"
                                class="inline-flex min-h-9 cursor-pointer items-center gap-1 rounded-lg border border-zinc-200 bg-white px-3 text-xs font-medium text-zinc-700 shadow-2xs transition hover:bg-zinc-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-900/20 disabled:pointer-events-none disabled:opacity-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200 dark:hover:bg-zinc-800 dark:focus-visible:ring-zinc-100/25"
                            >
                                <flux:icon.chevron-left variant="micro" />
                                <span>Sebelumnya</span>
                            </button>
                        @endif

                        <span class="text-xs font-medium tabular-nums text-zinc-600 dark:text-zinc-300">
                            Hal. {{ number_format($currentPage, 0, ',', '.') }} / {{ number_format($lastPage, 0, ',', '.') }}
                        </span>

                        @if ($paginator->hasMorePages())
                            <button
                                type="button"
                                wire:click="nextPage('{{ $pageName }}')"
                                x-on:click="{{ $scrollScript }}"
                                wire:loading.attr="disabled"
                                wire:target="{{ $loadingTargets }}"
                                aria-label="Halaman berikutnya"
                                class="inline-flex min-h-9 cursor-pointer items-center gap-1 rounded-lg border border-zinc-200 bg-white px-3 text-xs font-medium text-zinc-700 shadow-2xs transition hover:bg-zinc-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-900/20 disabled:pointer-events-none disabled:opacity-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200 dark:hover:bg-zinc-800 dark:focus-visible:ring-zinc-100/25"
                            >
                                <span>Berikutnya</span>
                                <flux:icon.chevron-right variant="micro" />
                            </button>
                        @else
                            <button
                                type="button"
                                disabled
                                aria-disabled="true"
                                aria-label="Halaman berikutnya"
                                class="inline-flex min-h-9 items-center gap-1 rounded-lg border border-zinc-200 bg-white/60 px-3 text-xs font-medium text-zinc-300 dark:border-zinc-800 dark:bg-zinc-900/60 dark:text-zinc-600"
                            >
                                <span>Berikutnya</span>
                                <flux:icon.chevron-right variant="micro" />
                            </button>
                        @endif
                    </div>

                    {{-- Desktop (>= sm): ‹ 1 … 4 [5] 6 … 20 › --}}
                    <ul class="hidden items-center gap-1 sm:inline-flex">
                        <li>
                            @if ($paginator->onFirstPage())
                                <button
                                    type="button"
                                    disabled
                                    aria-disabled="true"
                                    aria-label="Halaman sebelumnya"
                                    class="inline-flex size-8 items-center justify-center rounded-lg border border-zinc-200/80 bg-white/50 text-zinc-300 dark:border-zinc-800 dark:bg-zinc-900/50 dark:text-zinc-600"
                                >
                                    <flux:icon.chevron-left variant="micro" />
                                </button>
                            @else
                                <button
                                    type="button"
                                    wire:click="previousPage('{{ $pageName }}')"
                                    x-on:click="{{ $scrollScript }}"
                                    wire:loading.attr="disabled"
                                    wire:target="{{ $loadingTargets }}"
                                    aria-label="Halaman sebelumnya"
                                    title="Halaman sebelumnya"
                                    class="inline-flex size-8 cursor-pointer items-center justify-center rounded-lg border border-zinc-200 bg-white text-zinc-600 shadow-2xs transition hover:border-zinc-300 hover:bg-zinc-50 hover:text-zinc-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-900/20 disabled:pointer-events-none disabled:opacity-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300 dark:hover:border-zinc-600 dark:hover:bg-zinc-800 dark:hover:text-white dark:focus-visible:ring-zinc-100/25"
                                >
                                    <flux:icon.chevron-left variant="micro" />
                                </button>
                            @endif
                        </li>

                        @foreach ($elements as $element)
                            @if (is_string($element))
                                <li aria-hidden="true">
                                    <span class="inline-flex h-8 w-7 select-none items-center justify-center text-xs font-medium text-zinc-400 dark:text-zinc-500">
                                        &hellip;
                                    </span>
                                </li>
                            @endif

                            @if (is_array($element))
                                @foreach ($element as $page => $url)
                                    <li wire:key="paginator-{{ $pageName }}-page-{{ $page }}">
                                        @if ($page == $currentPage)
                                            <span
                                                aria-current="page"
                                                aria-label="Halaman {{ $page }}, halaman saat ini"
                                                class="inline-flex h-8 min-w-8 items-center justify-center rounded-lg border border-zinc-900 bg-zinc-900 px-2.5 text-xs font-semibold tabular-nums text-white shadow-2xs dark:border-zinc-100 dark:bg-zinc-100 dark:text-zinc-900"
                                            >
                                                {{ number_format((int) $page, 0, ',', '.') }}
                                            </span>
                                        @else
                                            <button
                                                type="button"
                                                wire:click="gotoPage({{ $page }}, '{{ $pageName }}')"
                                                x-on:click="{{ $scrollScript }}"
                                                wire:loading.attr="disabled"
                                                wire:target="{{ $loadingTargets }}"
                                                aria-label="Ke halaman {{ $page }}"
                                                class="inline-flex h-8 min-w-8 cursor-pointer items-center justify-center rounded-lg border border-transparent px-2.5 text-xs font-medium tabular-nums text-zinc-600 transition hover:border-zinc-200 hover:bg-white hover:text-zinc-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-900/20 disabled:pointer-events-none disabled:opacity-50 dark:text-zinc-400 dark:hover:border-zinc-700 dark:hover:bg-zinc-800 dark:hover:text-zinc-100 dark:focus-visible:ring-zinc-100/25"
                                            >
                                                {{ number_format((int) $page, 0, ',', '.') }}
                                            </button>
                                        @endif
                                    </li>
                                @endforeach
                            @endif
                        @endforeach

                        <li>
                            @if ($paginator->hasMorePages())
                                <button
                                    type="button"
                                    wire:click="nextPage('{{ $pageName }}')"
                                    x-on:click="{{ $scrollScript }}"
                                    wire:loading.attr="disabled"
                                    wire:target="{{ $loadingTargets }}"
                                    aria-label="Halaman berikutnya"
                                    title="Halaman berikutnya"
                                    class="inline-flex size-8 cursor-pointer items-center justify-center rounded-lg border border-zinc-200 bg-white text-zinc-600 shadow-2xs transition hover:border-zinc-300 hover:bg-zinc-50 hover:text-zinc-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-900/20 disabled:pointer-events-none disabled:opacity-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300 dark:hover:border-zinc-600 dark:hover:bg-zinc-800 dark:hover:text-white dark:focus-visible:ring-zinc-100/25"
                                >
                                    <flux:icon.chevron-right variant="micro" />
                                </button>
                            @else
                                <button
                                    type="button"
                                    disabled
                                    aria-disabled="true"
                                    aria-label="Halaman berikutnya"
                                    class="inline-flex size-8 items-center justify-center rounded-lg border border-zinc-200/80 bg-white/50 text-zinc-300 dark:border-zinc-800 dark:bg-zinc-900/50 dark:text-zinc-600"
                                >
                                    <flux:icon.chevron-right variant="micro" />
                                </button>
                            @endif
                        </li>
                    </ul>
                @else
                    <span class="hidden text-xs tabular-nums text-zinc-400 dark:text-zinc-500 sm:inline">
                        Hal. 1 dari 1
                    </span>
                @endif
            </nav>
        </div>
    </div>
@endif
