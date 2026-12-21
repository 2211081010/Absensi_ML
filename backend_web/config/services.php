<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Third Party Services
    |--------------------------------------------------------------------------
    |
    | This file is for storing the credentials for third party services such
    | as Mailgun, Postmark, AWS and more. This file provides the de facto
    | location for this type of information, allowing packages to have
    | a conventional file to locate the various service credentials.
    |
    */

    'postmark' => [
        'key' => env('POSTMARK_API_KEY'),
    ],

    'resend' => [
        'key' => env('RESEND_API_KEY'),
    ],

    'ses' => [
        'key' => env('AWS_ACCESS_KEY_ID'),
        'secret' => env('AWS_SECRET_ACCESS_KEY'),
        'region' => env('AWS_DEFAULT_REGION', 'us-east-1'),
    ],

    'slack' => [
        'notifications' => [
            'bot_user_oauth_token' => env('SLACK_BOT_USER_OAUTH_TOKEN'),
            'channel' => env('SLACK_BOT_USER_DEFAULT_CHANNEL'),
        ],
    ],

    'ai_service' => [
        'url' => rtrim((string) env('AI_SERVICE_URL', 'http://127.0.0.1:8000'), '/'),
        'token' => (string) env('INTERNAL_API_TOKEN', ''),
        'connect_timeout_seconds' => (int) env('AI_SERVICE_CONNECT_TIMEOUT_SECONDS', 5),
        'timeout_seconds' => (int) env('AI_SERVICE_TIMEOUT_SECONDS', 15),
        'model_version' => (string) env('AI_SERVICE_MODEL_VERSION', 'buffalo_l'),
    ],

    'evaluation' => [
        'enabled' => (bool) env('EVALUATION_MODE_ENABLED', false),
        'save_debug_crops' => (bool) env('EVALUATION_SAVE_DEBUG_CROPS', false),
    ],

];
