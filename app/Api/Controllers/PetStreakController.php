<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Reply;
use Trevix\Services\PetStreakService;

final class PetStreakController extends ApiController
{
    /** GET /pet-streak/assets — modelos 3D y animación (se descargan y guardan en el teléfono). */
    public function assets(): never
    {
        Reply::ok(PetStreakService::assets());
    }

    /** POST /conversations/{id}/pet/invite — crea o reabre la invitación a criar mascota. */
    public function invite(string $id): never
    {
        Reply::ok(['pet' => PetStreakService::invite((int) $id, $this->uid())]);
    }

    /** POST /conversations/{id}/pet/accept */
    public function accept(string $id): never
    {
        Reply::ok(['pet' => PetStreakService::accept((int) $id, $this->uid())]);
    }

    /** POST /conversations/{id}/pet/decline */
    public function decline(string $id): never
    {
        Reply::ok(['pet' => PetStreakService::decline((int) $id, $this->uid())]);
    }

    /** PATCH /conversations/{id}/pet {pet_name?, pet_hidden?} */
    public function update(string $id): never
    {
        $name = Input::has('pet_name') ? trim((string) Input::str('pet_name', false)) : null;
        $hidden = Input::has('pet_hidden') ? Input::bool('pet_hidden') : null;
        Reply::ok([
            'pet'     => PetStreakService::update((int) $id, $this->uid(), $name, $hidden),
            'message' => 'Guardamos los cambios de tu mascota.',
        ]);
    }

    /** DELETE /conversations/{id}/pet */
    public function destroy(string $id): never
    {
        PetStreakService::destroy((int) $id, $this->uid());
        Reply::ok(['deleted' => true]);
    }
}