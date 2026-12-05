<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Api\Present;
use Trevix\Api\Reply;
use Trevix\Core\ActionError;
use Trevix\Models\User;
use Trevix\Services\PetEmoteService;
use Trevix\Services\PetStreakService;

final class PetStreakController extends ApiController
{
    /** GET /pet-streak/assets — modelos 3D y animación (se descargan y guardan en el teléfono). */
    public function assets(): never
    {
        Reply::ok(PetStreakService::assets());
    }

    /** GET /pet-streak/emotes — catálogo 3D, desbloqueos y precios. */
    public function emotes(): never
    {
        $uid = $this->uid();
        $user = User::findActiveById($uid);
        Reply::ok(PetEmoteService::catalog($uid, $user));
    }

    /** GET /pet-streak/emotes/assets — metadatos de descarga masiva de GLB de emotes. */
    public function emoteAssets(): never
    {
        Reply::ok(PetEmoteService::assetsCatalog());
    }

    /** POST /conversations/{id}/pet/emote { key, motion? } */
    public function sendEmote(string $id): never
    {
        $key = trim((string) Input::str('key', false));
        if ($key === '') {
            throw ActionError::field('key', 'Elige un emote.');
        }
        $motion = trim((string) Input::str('motion', false));
        $user = User::findActiveById($this->uid()) ?? throw new ActionError('Inicia sesión para continuar.', 401);
        $result = PetEmoteService::send($user, (int) $id, $key, $motion !== '' ? $motion : null);
        Reply::ok([
            'message'  => Present::message($result['message'], ''),
            'unlocked' => $result['unlocked'],
            'balance'  => $result['balance'],
        ]);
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

    /** PATCH /conversations/{id}/pet {pet_name?, pet_hidden?, pet_attention_push?} */
    public function update(string $id): never
    {
        $name = Input::has('pet_name') ? trim((string) Input::str('pet_name', false)) : null;
        $hidden = Input::has('pet_hidden') ? Input::bool('pet_hidden') : null;
        $attention = Input::has('pet_attention_push') ? Input::bool('pet_attention_push') : null;
        Reply::ok([
            'pet'     => PetStreakService::update((int) $id, $this->uid(), $name, $hidden, $attention),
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