<?php

namespace App\Enums;

enum EnrollMode: string
{
    case INITIAL = 'INITIAL';
    case RE_ENROLL = 'RE_ENROLL';
    case ROLLBACK = 'ROLLBACK';
}
