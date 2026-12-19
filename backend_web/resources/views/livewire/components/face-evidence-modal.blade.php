<div>
    <flux:modal wire:model="show" class="w-full max-w-4xl">
        <div
            class="space-y-5"
            x-data="{
                natW: 1,
                natH: 1,
                showBbox: true,
                showLandmarks: true,
                bbox: @js($bbox),
                landmarks: @js($landmarks),
                updateSize(img) {
                    if (img.naturalWidth > 0) {
                        this.natW = img.naturalWidth;
                        this.natH = img.naturalHeight;
                    }
                }
            }"
            x-effect="bbox = @js($bbox); landmarks = @js($landmarks)"
        >
            <div class="flex flex-wrap items-start justify-between gap-3 border-b border-zinc-100 pb-3 pr-8 dark:border-zinc-800">
                <div>
                    <flux:heading size="lg">{{ $title }}</flux:heading>
                    @if ($subtitle)
                        <flux:subheading>{{ $subtitle }}</flux:subheading>
                    @endif
                </div>

                @if ($decision)
                    @php
                        $badgeColor = match ($decision) {
                            'ACCEPT', 'OVERRIDE_APPROVED' => 'green',
                            'SOFT_REJECT' => 'amber',
                            'REJECT' => 'red',
                            'INITIAL' => 'blue',
                            default => 'zinc',
                        };
                    @endphp
                    <flux:badge size="sm" variant="pill" color="{{ $badgeColor }}">{{ $decision }}</flux:badge>
                @endif
            </div>

            <div class="grid grid-cols-1 gap-6 md:grid-cols-12">
                <div class="space-y-3 md:col-span-6">
                    <div class="relative flex min-h-64 items-center justify-center overflow-hidden rounded-xl border border-zinc-200 bg-zinc-950 dark:border-zinc-800">
                        @if ($imageUrl)
                            <div class="relative inline-block">
                                <img
                                    src="{{ $imageUrl }}"
                                    alt="Bukti Wajah"
                                    class="block max-h-96 w-auto"
                                    x-on:load="updateSize($el)"
                                />
                                <svg
                                    class="pointer-events-none absolute inset-0 h-full w-full"
                                    x-bind:viewBox="`0 0 ${natW} ${natH}`"
                                    preserveAspectRatio="none"
                                >
                                    <template x-if="showBbox && bbox.length === 4">
                                        <rect
                                            x-bind:x="bbox[0]"
                                            x-bind:y="bbox[1]"
                                            x-bind:width="Math.max(0, bbox[2] - bbox[0])"
                                            x-bind:height="Math.max(0, bbox[3] - bbox[1])"
                                            fill="none"
                                            stroke="#22c55e"
                                            stroke-width="3"
                                        />
                                    </template>
                                    <template x-if="showLandmarks">
                                        <template x-for="(pt, idx) in landmarks" :key="idx">
                                            <circle
                                                x-bind:cx="pt[0]"
                                                x-bind:cy="pt[1]"
                                                r="4"
                                                fill="#facc15"
                                            />
                                        </template>
                                    </template>
                                </svg>
                            </div>
                        @else
                            <p class="p-8 text-sm text-zinc-400">Foto bukti tidak tersedia.</p>
                        @endif
                    </div>

                    <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-zinc-600 dark:text-zinc-300">
                        <label class="inline-flex cursor-pointer items-center gap-1.5 rounded-md border border-zinc-200 bg-zinc-50 px-2.5 py-1 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:hover:bg-zinc-700">
                            <input type="checkbox" x-model="showBbox" class="rounded border-zinc-300 text-zinc-900 focus:ring-zinc-900" />
                            <span class="inline-block size-2.5 rounded border-2 border-green-500"></span>
                            <span>BBox SCRFD</span>
                        </label>
                        <label class="inline-flex cursor-pointer items-center gap-1.5 rounded-md border border-zinc-200 bg-zinc-50 px-2.5 py-1 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:hover:bg-zinc-700">
                            <input type="checkbox" x-model="showLandmarks" class="rounded border-zinc-300 text-zinc-900 focus:ring-zinc-900" />
                            <span class="inline-block size-2.5 rounded-full bg-yellow-400"></span>
                            <span>5-Point Landmarks</span>
                        </label>
                    </div>
                </div>

                <div class="space-y-4 md:col-span-6">
                    @if (!empty($scores))
                        <div class="grid grid-cols-3 gap-2">
                            @foreach ($scores as $scoreKey => $scoreVal)
                                <div class="rounded-xl border border-zinc-200 bg-zinc-50 p-3 dark:border-zinc-800 dark:bg-zinc-950/60">
                                    <div class="text-[11px] font-medium uppercase tracking-wider text-zinc-500 dark:text-zinc-400">
                                        {{ str_replace('_', ' ', $scoreKey) }}
                                    </div>
                                    <div class="mt-1 font-mono text-base font-bold tabular-nums text-zinc-900 dark:text-white">
                                        {{ $scoreVal !== null ? number_format((float) $scoreVal, 4) : '-' }}
                                    </div>
                                </div>
                            @endforeach
                        </div>
                    @endif

                    <div class="space-y-2">
                        <flux:heading size="sm">Audit Metadata</flux:heading>
                        <dl class="divide-y divide-zinc-100 rounded-xl border border-zinc-200 bg-zinc-50/70 px-3.5 py-1 text-xs dark:divide-zinc-800 dark:border-zinc-800 dark:bg-zinc-950/60">
                            @foreach ($metadata as $key => $val)
                                <div class="flex items-center justify-between gap-3 py-2">
                                    <dt class="font-medium text-zinc-500 dark:text-zinc-400">{{ $key }}</dt>
                                    <dd class="break-all text-right font-mono tabular-nums text-zinc-900 dark:text-zinc-100">
                                        {{ is_scalar($val) || $val === null ? ($val ?? '-') : json_encode($val) }}
                                    </dd>
                                </div>
                            @endforeach
                        </dl>
                    </div>

                    @if (!empty($timingMs))
                        @php
                            $maxTiming = max(1, (float) collect($timingMs)->max());
                        @endphp
                        <div class="space-y-2 rounded-xl border border-zinc-200 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-950/60">
                            <div class="text-xs font-semibold text-zinc-700 dark:text-zinc-200">Latensi Pipeline CNN (ms)</div>
                            <div class="space-y-1.5">
                                @foreach ($timingMs as $stage => $ms)
                                    @php
                                        $barWidth = min(100, max(4, round(((float) $ms / $maxTiming) * 100)));
                                    @endphp
                                    <div class="space-y-0.5">
                                        <div class="flex justify-between font-mono text-[11px] tabular-nums text-zinc-700 dark:text-zinc-300">
                                            <span>{{ $stage }}</span>
                                            <span class="font-semibold">{{ number_format((float) $ms, 2) }} ms</span>
                                        </div>
                                        <div class="h-1.5 w-full overflow-hidden rounded-full bg-zinc-200 dark:bg-zinc-800">
                                            <div class="h-full rounded-full bg-zinc-800 dark:bg-zinc-200" style="width: {{ $barWidth }}%"></div>
                                        </div>
                                    </div>
                                @endforeach
                            </div>
                        </div>
                    @endif
                </div>
            </div>

            <div class="flex justify-end border-t border-zinc-100 pt-3 dark:border-zinc-800">
                <flux:button variant="ghost" wire:click="close">Tutup</flux:button>
            </div>
        </div>
    </flux:modal>
</div>
