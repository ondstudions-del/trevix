<?php
declare(strict_types=1);

namespace Trevix\Controllers\Admin;

use DomainException;
use Trevix\Core\Request;
use Trevix\Core\Session;
use Trevix\Models\AppSetting;
use Trevix\Models\AuditLog;
use Trevix\Services\Agora\AgoraSettings;
use Trevix\Services\LiveKitSettings;
use Trevix\Services\TrevixStream\AdminStats;

/** Trevix Stream (realtime): estadísticas, credenciales LiveKit y funciones en la app. */
final class LiveKitController extends AdminController
{
    public function handle(): void
    {
        $this->guard('livekit');
        if (Request::isPost()) {
            if (Request::input('action') === 'save_agora') {
                $this->saveAgora();
            } else {
                $this->save();
            }
        }
        $resolved = LiveKitSettings::resolve();
        $hasSecret = LiveKitSettings::configured() || AppSetting::get('livekit_api_secret') !== '';
        $streamStats = null;
        try {
            $streamStats = AdminStats::dashboard();
        } catch (\Throwable) {
        }
        $agora = AgoraSettings::resolve();
        $hasAgoraCert = AppSetting::get('agora_app_certificate') !== '';
        $hasAgoraCust = AppSetting::get('agora_customer_secret') !== '';
        $this->page('livekit', 'livekit', [
            'stream' => $streamStats,
            'agora'  => [
                'configured'   => AgoraSettings::configuredForObs(),
                'obs_provider' => AgoraSettings::obsProvider(),
                'app_id'       => $agora['app_id'] !== '' ? $agora['app_id'] : AppSetting::get('agora_app_id'),
                'customer_id'  => $agora['customer_id'] !== '' ? $agora['customer_id'] : AppSetting::get('agora_customer_id'),
                'region'       => $agora['region'],
                'has_cert'     => $hasAgoraCert,
                'has_cust_sec' => $hasAgoraCust,
            ],
            'livekit' => [
                'configured' => LiveKitSettings::configured(),
                'url'        => $resolved['url'] !== '' ? $resolved['url'] : AppSetting::get('livekit_url'),
                'api_key'    => $resolved['api_key'] !== '' ? $resolved['api_key'] : AppSetting::get('livekit_api_key'),
                'source'     => $resolved['source'],
                'has_secret' => $hasSecret,
                'audio'      => AppSetting::flag('livekit_calls_audio'),
                'video'      => AppSetting::flag('livekit_calls_video'),
                'live'       => AppSetting::flag('livekit_live_broadcast'),
            ],
        ]);
    }

    private function save(): never
    {
        $back = $this->sectionUrl('livekit');
        $staff = $this->beginAction('admin', $back);
        try {
            $result = LiveKitSettings::saveFromPanel(
                Request::text('livekit_url', false),
                Request::text('livekit_api_key', false),
                Request::text('livekit_api_secret', false),
                [
                    'audio_calls' => Request::input('livekit_calls_audio') === '1',
                    'video_calls' => Request::input('livekit_calls_video') === '1',
                    'live'        => Request::input('livekit_live_broadcast') === '1',
                ],
            );
            AuditLog::record((int) $staff['id'], 'settings.update', 'livekit', null, [
                'livekit' => ['', $result['url']],
            ]);
            Session::flash('success', 'LiveKit configurado. La app ya puede pedir tokens de sala.');
        } catch (DomainException $e) {
            Session::flash('error', $e->getMessage());
        }
        $this->redirectBack($back);
    }

    private function saveAgora(): never
    {
        $back = $this->sectionUrl('livekit');
        $staff = $this->beginAction('admin', $back);
        try {
            $result = AgoraSettings::saveFromPanel(
                Request::text('agora_app_id', false),
                Request::text('agora_app_certificate', false),
                Request::text('agora_customer_id', false),
                Request::text('agora_customer_secret', false),
                Request::text('agora_region', false),
                Request::text('obs_ingest_provider', false),
            );
            AuditLog::record((int) $staff['id'], 'settings.update', 'agora', null, [
                'obs_provider' => ['', $result['obs_provider']],
            ]);
            if ($result['obs_provider'] === 'agora') {
                try {
                    $probe = \Trevix\Services\Agora\AgoraObsGateway::createStreamingKey('trevix-obs-check', 999999);
                    \Trevix\Services\Agora\AgoraObsGateway::deleteStreamingKey($probe['stream_key']);
                    Session::flash('success', 'Agora OBS configurado y verificado. OBS ya usa Agora Media Gateway.');
                } catch (\Throwable $e) {
                    AppSetting::set('obs_ingest_provider', 'livekit');
                    Session::flash('error', 'Credenciales guardadas, pero Agora las rechazó: ' . $e->getMessage() . ' OBS sigue en LiveKit.');
                }
            } else {
                Session::flash('success', 'Agora OBS configurado.');
            }
        } catch (DomainException $e) {
            Session::flash('error', $e->getMessage());
        }
        $this->redirectBack($back);
    }
}