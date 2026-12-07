<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Reply;
use Trevix\Services\PetGameService;

final class PetGameController extends ApiController
{
    /** GET /pet-game — perfil, nivel del dragón y récord. */
    public function profile(): never
    {
        Reply::ok(['profile' => PetGameService::profile($this->uid())]);
    }

    /** GET /pet-game/assets — modelos 3D descargables. */
    public function assets(): never
    {
        Reply::ok(PetGameService::assets());
    }

    /** POST /pet-game/runs { run_id, score, coins, distance, enemies, duration } */
    public function submit(): never
    {
        $profile = PetGameService::submitRun(
            $this->uid(),
            trim((string) Input::str('run_id', false)),
            Input::int('score'),
            Input::int('coins'),
            Input::int('distance'),
            Input::int('enemies'),
            Input::int('duration')
        );
        Reply::ok(['profile' => $profile]);
    }
}
