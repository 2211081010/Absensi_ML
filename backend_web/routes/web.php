<?php

use App\Http\Controllers\Admin\PrivateMediaController;
use App\Livewire\Admin\AttendanceSettings;
use App\Livewire\Admin\EvaluationExport;
use App\Livewire\Admin\FaceAuditHistory;
use App\Livewire\Admin\Holidays;
use App\Livewire\Admin\Reports;
use App\Livewire\Admin\SoftRejectReviewQueue;
use App\Livewire\Admin\Users;
use Illuminate\Support\Facades\Route;

Route::view('/', 'welcome');

Route::view('dashboard', 'dashboard')
    ->middleware(['auth', 'verified'])
    ->name('dashboard');

Route::view('profile', 'profile')
    ->middleware(['auth'])
    ->name('profile');

Route::middleware(['auth', 'role:admin'])->prefix('admin')->name('admin.')->group(function (): void {
    Route::get('/users', Users::class)->name('users');
    Route::get('/settings', AttendanceSettings::class)->name('settings');
    Route::get('/holidays', Holidays::class)->name('holidays');
    Route::get('/face-audit', FaceAuditHistory::class)->name('face-audit');
    Route::get('/soft-reject-queue', SoftRejectReviewQueue::class)->name('soft-reject-queue');
    Route::get('/reports', Reports::class)->name('reports');
    Route::get('/evaluation-export', EvaluationExport::class)->name('evaluation-export');
    Route::get('/media/attendance/{attendanceEvent}', [PrivateMediaController::class, 'attendancePhoto'])->name('media.attendance');
    Route::get('/media/sample/{sample}', [PrivateMediaController::class, 'templateSample'])->name('media.sample');
});

require __DIR__.'/auth.php';
