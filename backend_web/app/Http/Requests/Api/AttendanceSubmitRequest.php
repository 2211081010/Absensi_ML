<?php

namespace App\Http\Requests\Api;

use Illuminate\Foundation\Http\FormRequest;

class AttendanceSubmitRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'type' => ['required', 'string', 'in:check_in,check_out'],
            'photo' => ['required_if:liveness_verified,1,true', 'nullable', 'image', 'mimes:jpg,jpeg,png', 'max:512'],
            'liveness_verified' => ['required', 'boolean'],
            'nonce' => ['required', 'string', 'max:128'],
            'captured_at' => ['required', 'date'],
            'blur_score' => ['nullable', 'numeric'],
            'yaw_deg' => ['nullable', 'numeric'],
            'pitch_deg' => ['nullable', 'numeric'],
            'test_label' => ['nullable', 'string', 'max:64'],
            'evaluation_only' => ['nullable', 'boolean'],
        ];
    }
}
