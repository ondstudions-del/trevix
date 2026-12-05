<?php
declare(strict_types=1);

namespace Trevix\Api\Controllers;

use Trevix\Api\Input;
use Trevix\Core\Request;
use Trevix\Api\Reply;
use Trevix\Services\TrevixStream\TrevixStreamService;

/** Trevix Stream — streaming, llamadas y estudio OBS (API de producto). */
final class TrevixStreamController extends ApiController
{
    public function hub(): never
    {
        Reply::ok(TrevixStreamService::hub());
    }

    public function incoming(): never
    {
        Reply::ok(TrevixStreamService::incoming($this->user()));
    }

    public function startCall(): never
    {
        Reply::ok(TrevixStreamService::startCall($this->user(), Input::int('user_id'), Input::str('kind')));
    }

    public function acceptCall(string $id): never
    {
        Reply::ok(TrevixStreamService::acceptCall($this->user(), (int) $id));
    }

    public function declineCall(string $id): never
    {
        Reply::ok(TrevixStreamService::declineCall($this->user(), (int) $id));
    }

    public function endCall(string $id): never
    {
        Reply::ok(TrevixStreamService::end($this->user(), (int) $id));
    }

    public function prepareObs(): never
    {
        Reply::ok(TrevixStreamService::prepareObs($this->user()));
    }

    public function overlayFeed(string $token): never
    {
        $afterMsg = max(0, (int) (Request::query('after_msg') ?: 0));
        $afterGift = max(0, (int) (Request::query('after_gift') ?: 0));
        $kind = strtolower(trim((string) (Request::query('kind') ?: 'all')));
        Reply::ok(TrevixStreamService::overlayFeed($token, $afterMsg, $afterGift, $kind));
    }

    public function startLive(): never
    {
        $meta = [];
        foreach (['title', 'description', 'hashtags', 'category', 'cover_url', 'live_mode'] as $field) {
            if (Input::has($field)) {
                $meta[$field] = Input::str($field);
            }
        }
        if (Input::has('is_adult')) {
            $meta['is_adult'] = Input::bool('is_adult');
        }
        Reply::ok(TrevixStreamService::startLive($this->user(), $meta));
    }

    public function lives(): never
    {
        Reply::ok(TrevixStreamService::listLives($this->user()));
    }

    public function endSession(string $id): never
    {
        Reply::ok(TrevixStreamService::end($this->user(), (int) $id));
    }

    public function token(string $id): never
    {
        Reply::ok(TrevixStreamService::token($this->user(), (int) $id));
    }

    public function show(string $id): never
    {
        Reply::ok(TrevixStreamService::show($this->user(), (int) $id));
    }

    public function like(string $id): never
    {
        Reply::ok(TrevixStreamService::like($this->user(), (int) $id));
    }

    public function messages(string $id): never
    {
        $after = max(0, (int) (Request::query('after') ?: 0));
        Reply::ok(TrevixStreamService::messages($this->user(), (int) $id, $after));
    }

    public function postMessage(string $id): never
    {
        $replyTo = Input::has('reply_to_id') ? Input::int('reply_to_id') : null;
        Reply::ok(TrevixStreamService::postMessage($this->user(), (int) $id, Input::str('body'), $replyTo ?: null), [], 201);
    }

    public function viewers(string $id): never
    {
        Reply::ok(TrevixStreamService::viewers($this->user(), (int) $id));
    }

    public function speakers(string $id): never
    {
        Reply::ok(TrevixStreamService::speakers($this->user(), (int) $id));
    }

    public function inviteSpeaker(string $id): never
    {
        Reply::ok(TrevixStreamService::inviteSpeaker($this->user(), (int) $id, Input::int('user_id')));
    }

    public function acceptSpeaker(string $id): never
    {
        Reply::ok(TrevixStreamService::acceptSpeaker($this->user(), (int) $id));
    }

    public function removeSpeaker(string $id): never
    {
        Reply::ok(TrevixStreamService::removeSpeaker($this->user(), (int) $id, Input::int('user_id')));
    }
}