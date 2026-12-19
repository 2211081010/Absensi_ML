<?php

namespace App\Enums;

enum FaceStatus: string
{
    case UNREGISTERED = 'unregistered';
    case APPROVED = 'approved';
    case REENROLL_REQUIRED = 'reenroll_required';
    case DISABLED = 'disabled';
}
