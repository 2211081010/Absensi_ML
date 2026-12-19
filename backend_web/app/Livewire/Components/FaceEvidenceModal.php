<?php

namespace App\Livewire\Components;

use App\Models\AttendanceEvent;
use App\Models\FaceTemplateSample;
use Livewire\Attributes\On;
use Livewire\Component;

class FaceEvidenceModal extends Component
{
    public bool $show = false;

    public string $title = 'Bukti Biometrik';

    public ?string $subtitle = null;

    public ?string $imageUrl = null;

    public ?string $decision = null;

    /** @var array<int, float> */
    public array $bbox = [];

    /** @var array<int, array<int, float>> */
    public array $landmarks = [];

    /** @var array<string, mixed> */
    public array $scores = [];

    /** @var array<string, mixed> */
    public array $metadata = [];

    /** @var array<string, mixed> */
    public array $timingMs = [];

    #[On('open-attendance-evidence')]
    public function openAttendance(int $eventId): void
    {
        $event = AttendanceEvent::query()->with('user')->findOrFail($eventId);

        $this->title = 'Bukti Absensi: '.($event->user?->name ?? 'User #'.$event->user_id);
        $this->subtitle = ($event->type?->value ?? '-').' • '.$event->captured_at?->format('d M Y H:i:s');
        $this->decision = $event->decision?->value;
        $this->imageUrl = $event->photo_path
            ? route('admin.media.attendance', $event)
            : null;
        $this->bbox = is_array($event->bbox_json) ? $event->bbox_json : [];
        $this->landmarks = is_array($event->landmarks_json) ? $event->landmarks_json : [];
        $this->scores = [
            'cosine_similarity' => $event->cosine_similarity,
            'fas_score' => $event->fas_score,
            'det_score' => $event->det_score,
        ];
        $this->timingMs = is_array($event->timing_ms_json) ? $event->timing_ms_json : [];
        $this->metadata = [
            'request_id' => $event->request_id,
            'nonce' => $event->nonce,
            'device_id' => $event->device_id ?? '-',
            'model_version' => $event->model_version,
            'fas_model_version' => $event->fas_model_version,
            'reason_code' => $event->reason_code ?? '-',
        ];
        $this->show = true;
    }

    #[On('open-sample-evidence')]
    public function openSample(int $sampleId): void
    {
        $sample = FaceTemplateSample::query()->with('template.user')->findOrFail($sampleId);

        $this->title = 'Sampel Enrollment: '.($sample->template?->user?->name ?? 'Template #'.$sample->template_id);
        $this->subtitle = 'Template #'.$sample->template_id.' • '.$sample->created_at?->format('d M Y H:i:s');
        $this->decision = $sample->template?->enroll_mode?->value;
        $this->imageUrl = route('admin.media.sample', $sample);
        $this->bbox = is_array($sample->bbox_json) ? $sample->bbox_json : [];
        $this->landmarks = is_array($sample->landmarks_json) ? $sample->landmarks_json : [];
        $this->scores = [
            'det_score' => $sample->det_score,
            'fas_score' => $sample->fas_score,
        ];
        $this->timingMs = [];
        $this->metadata = [
            'template_id' => $sample->template_id,
            'model_version' => $sample->template?->model_version ?? '-',
            'created_at' => $sample->created_at?->toDateTimeString(),
        ];
        $this->show = true;
    }

    public function close(): void
    {
        $this->show = false;
    }

    public function render()
    {
        return view('livewire.components.face-evidence-modal');
    }
}
