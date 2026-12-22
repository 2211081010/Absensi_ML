<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\AttendanceEvent;
use App\Models\FaceTemplateSample;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\StreamedResponse;

class PrivateMediaController extends Controller
{
    public function attendancePhoto(AttendanceEvent $attendanceEvent): StreamedResponse
    {
        $disk = $this->diskName();
        $path = $attendanceEvent->photo_path;
        abort_if(! $path || ! Storage::disk($disk)->exists($path), 404);

        return Storage::disk($disk)->response($path);
    }

    public function templateSample(FaceTemplateSample $sample): StreamedResponse
    {
        $disk = $this->diskName();
        $path = $sample->sample_photo_path;
        abort_if(! $path || ! Storage::disk($disk)->exists($path), 404);

        return Storage::disk($disk)->response($path);
    }

    private function diskName(): string
    {
        return (string) config('filesystems.private_media_disk', 'local');
    }
}
