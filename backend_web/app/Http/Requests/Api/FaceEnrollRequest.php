<?php

namespace App\Http\Requests\Api;

use Illuminate\Foundation\Http\FormRequest;

class FaceEnrollRequest extends FormRequest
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
            'mode' => ['required', 'string', 'in:INITIAL,RE_ENROLL'],
            'password' => ['required_if:mode,RE_ENROLL', 'nullable', 'string'],
            'nonce' => ['required', 'string', 'max:128'],
            'liveness_verified' => ['required', 'boolean'],
            'photos' => ['required', 'array', 'min:3', 'max:5'],
            'photos.*' => ['required', 'image', 'mimes:jpg,jpeg,png', 'max:512'],
            'test_label' => ['nullable', 'string', 'max:64'],
        ];
    }
}
