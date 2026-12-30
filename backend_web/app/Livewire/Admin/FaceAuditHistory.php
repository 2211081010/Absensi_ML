<?php

namespace App\Livewire\Admin;

use App\Enums\AuditAction;
use App\Enums\FaceStatus;
use App\Livewire\Concerns\WithTablePagination;
use App\Models\FaceTemplate;
use App\Models\User;
use App\Services\AuditLogger;
use Illuminate\Support\Facades\DB;
use Livewire\Attributes\Layout;
use Livewire\Component;

#[Layout('layouts.app')]
class FaceAuditHistory extends Component
{
    use WithTablePagination;

    public string $search = '';

    public string $modeFilter = '';

    public string $statusFilter = '';

    public function updatingSearch(): void
    {
        $this->resetPage();
    }

    public function updatingModeFilter(): void
    {
        $this->resetPage();
    }

    public function updatingStatusFilter(): void
    {
        $this->resetPage();
    }

    public function resetFilters(): void
    {
        $this->reset(['search', 'modeFilter', 'statusFilter']);
        $this->resetPage();
    }

    public function rollbackTemplate(int $templateId, AuditLogger $auditLogger): void
    {
        $targetTemplate = FaceTemplate::query()->with('user')->findOrFail($templateId);
        $user = $targetTemplate->user;
        $oldTemplateId = $user->active_template_id;

        DB::transaction(function () use ($targetTemplate, $user, $oldTemplateId, $auditLogger): void {
            FaceTemplate::query()
                ->where('user_id', $user->id)
                ->where('is_active', true)
                ->update(['is_active' => false]);

            $targetTemplate->update(['is_active' => true]);

            $user->update([
                'face_status' => FaceStatus::APPROVED,
                'active_template_id' => $targetTemplate->id,
            ]);

            $auditLogger->log(
                action: AuditAction::TEMPLATE_ROLLBACK,
                actor: auth()->user(),
                targetUser: $user,
                oldValue: ['active_template_id' => $oldTemplateId],
                newValue: ['active_template_id' => $targetTemplate->id],
                reason: "Rollback ke template #{$targetTemplate->id}",
            );
        });

        session()->flash('status', "Berhasil rollback wajah {$user->name} ke template #{$targetTemplate->id}.");
    }

    public function setFaceStatus(int $userId, string $status, AuditLogger $auditLogger): void
    {
        $targetStatus = FaceStatus::from($status);
        $user = User::query()->findOrFail($userId);
        $oldStatus = $user->face_status?->value;

        $user->update(['face_status' => $targetStatus]);

        $auditLogger->log(
            action: AuditAction::FACE_DISABLED,
            actor: auth()->user(),
            targetUser: $user,
            oldValue: ['face_status' => $oldStatus],
            newValue: ['face_status' => $targetStatus->value],
            reason: "Admin mengubah status wajah menjadi {$targetStatus->value}",
        );

        session()->flash('status', "Status wajah {$user->name} diubah menjadi {$targetStatus->value}.");
    }

    public function render()
    {
        $templates = $this->paginateQuery(
            FaceTemplate::query()
                ->with(['user', 'samples'])
                ->when($this->search !== '', function ($query): void {
                    $term = '%'.mb_strtolower(trim($this->search)).'%';
                    $query->whereHas('user', function ($q) use ($term): void {
                        $q->whereRaw('LOWER(name) LIKE ?', [$term])
                            ->orWhereRaw("LOWER(COALESCE(employee_number, '')) LIKE ?", [$term]);
                    });
                })
                ->when($this->modeFilter !== '', function ($query): void {
                    $query->where('enroll_mode', $this->modeFilter);
                })
                ->when($this->statusFilter === 'active', function ($query): void {
                    $query->where('is_active', true);
                })
                ->when($this->statusFilter === 'archived', function ($query): void {
                    $query->where('is_active', false);
                })
                ->orderByDesc('id')
        );

        return view('livewire.admin.face-audit-history', [
            'templates' => $templates,
        ]);
    }
}
