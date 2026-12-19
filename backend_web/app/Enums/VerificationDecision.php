<?php

namespace App\Enums;

enum VerificationDecision: string
{
    case ACCEPT = 'ACCEPT';
    case SOFT_REJECT = 'SOFT_REJECT';
    case REJECT = 'REJECT';
    case OVERRIDE_APPROVED = 'OVERRIDE_APPROVED';
}
