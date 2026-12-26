<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\Deferred;
use Trevix\Models\PushCampaign;
use Trevix\Models\PushDevice;

/**
 * Avisos al salir del modo mantenimiento: push masivo «TREVIX ya está disponible».
 */
final class MaintenanceService
{
    /**
     * @param array<string, array{0:string,1:string}> $changes AppSetting::save()
     */
    public static function afterSettingsChange(int $adminId, array $changes): void
    {
        if (!isset($changes['maintenance_mode'])) {
            return;
        }
        [$before, $after] = $changes['maintenance_mode'];
        if ($before !== '1' || $after !== '0') {
            return;
        }
        if (!Fcm::configured()) {
            return;
        }
        $total = PushDevice::count(null, null);
        if ($total < 1) {
            return;
        }
        $id = PushCampaign::create(
            $adminId,
            'TREVIX',
            t('TREVIX ya está disponible. Gracias por tu paciencia: ya puedes volver a conectar, compartir y descubrir.'),
            null,
            'all',
            null,
            $total
        );
        Deferred::run(static fn () => PushNotifier::campaign($id));
    }
}
