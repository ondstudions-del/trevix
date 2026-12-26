<?php
declare(strict_types=1);

namespace Trevix\Controllers\Admin;

use DomainException;
use Trevix\Core\ActionError;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Core\Session;
use Trevix\Models\AppSetting;
use Trevix\Models\AuditLog;
use Trevix\Models\Xmas;
use Trevix\Services\WalletService;
use Trevix\Services\XmasService;

/**
 * Regalos de Navidad (solo administradores): temporadas (fechas, pausa), valores, comisión, personalizaciones,
 * notas, cifras globales, conciliación del dinero retenido, envíos sospechosos y reembolsos.
 */
final class XmasController extends AdminController
{
    public const TABS = [
        'overview' => 'Resumen',
        'gifts'    => 'Regalos',
        'fraud'    => 'Fraude y conciliación',
        'settings' => 'Configuración',
    ];

    public const FILTERS = ['all' => 'Todos', 'pending' => 'Pendientes', 'credited' => 'Acreditados', 'refunded' => 'Reembolsados', 'flagged' => 'Notas por revisar'];

    public function handle(): void
    {
        $this->guard('xmas');
        if (Request::isPost()) {
            $this->act();
        }
        $tab = $this->filter('tab', array_keys(self::TABS)) ?? 'overview';
        $live = $this->staff() !== null;
        $seasons = [];
        $season = null;
        if ($live) {
            try {
                XmasService::season();
                $seasons = Xmas::seasons();
            } catch (\Throwable) {
                $seasons = [];
            }
            $sid = (int) Request::query('season');
            foreach ($seasons as $s) {
                if ($sid === (int) $s['id'] || ($sid === 0 && $season === null)) {
                    $season = $s;
                }
            }
        }
        $filter = $this->filter('filter', array_keys(self::FILTERS)) ?? 'all';
        $this->page('xmas', 'xmas', [
            'tab'        => $tab,
            'seasons'    => $seasons,
            'season'     => $season,
            'state'      => XmasService::state($season),
            'totals'     => $season !== null ? Xmas::seasonTotals((int) $season['id']) : [],
            'filter'     => $filter,
            'gifts'      => $season !== null && $tab === 'gifts' ? Xmas::adminList((int) $season['id'], $filter, $this->pageNumber(), $this->perPage()) : ['items' => [], 'hasMore' => false],
            'suspicious' => $season !== null && $tab === 'fraud' ? Xmas::suspicious((int) $season['id']) : [],
            'mismatches' => $season !== null && $tab === 'fraud' ? Xmas::reconcile((int) $season['id']) : [],
            'settings'   => AppSetting::all(),
            'options'    => XmasService::options(true),
            'page'       => $this->pageNumber(),
        ]);
    }

    private function act(): never
    {
        $tab = $this->filter('tab', array_keys(self::TABS)) ?? 'overview';
        $season = (int) Request::input('season_id', 0);
        $fallback = $this->sectionUrl('xmas', ['tab' => $tab === 'overview' ? null : $tab, 'season' => $season ?: null]);
        $staff = $this->beginAction('admin', $fallback);
        try {
            switch (Request::text('action')) {
                case 'save_season':
                    XmasService::saveSeason($staff, $season, Request::text('starts_at'), Request::text('ends_at'), Request::input('enabled') === '1');
                    Session::flash('success', 'Guardamos la temporada.');
                    break;
                case 'create_season':
                    $id = XmasService::createSeason($staff, (int) Request::input('year', 0));
                    Session::flash('success', 'Creamos la temporada.');
                    $fallback = $this->sectionUrl('xmas', ['season' => $id]);
                    break;
                case 'refund':
                    $gift = XmasService::refund($staff, (int) Request::input('gift_id', 0), Request::text('reason', false));
                    Session::flash('success', t('Reembolsamos {amount} a quien lo envió.', ['amount' => WalletService::money((int) $gift['price_cents'])]));
                    break;
                case 'save_settings':
                    $prices = [];
                    foreach (explode(',', Request::text('xmas_prices', false)) as $raw) {
                        $c = WalletService::parseAmount(trim($raw));
                        if ($c === null || $c < 1 || $c > 100000) {
                            throw new DomainException('Escribe los valores en dólares separados por comas (por ejemplo 0.20, 0.50, 1).');
                        }
                        $prices[] = number_format($c / 100, 2, '.', '');
                    }
                    $commission = trim(Request::text('xmas_commission', false));
                    if (!preg_match('/^\d{1,2}$/', $commission) || (int) $commission > 90) {
                        throw new DomainException('La comisión debe ser un número entre 0 y 90.');
                    }
                    $noteMax = (int) Request::input('xmas_note_max', 200);
                    if ($noteMax < 20 || $noteMax > 500) {
                        throw new DomainException('La nota puede tener entre 20 y 500 caracteres.');
                    }
                    $tz = trim(Request::text('xmas_timezone', false));
                    if (!in_array($tz, \DateTimeZone::listIdentifiers(), true)) {
                        throw new DomainException('Esa zona horaria no existe (por ejemplo America/Bogota).');
                    }
                    $off = array_values(array_filter((array) ($_POST['off'] ?? []), static fn ($v) => is_string($v) && preg_match('/^(color|size|texture|bow):[a-z]+$/', $v)));
                    $changes = AppSetting::save([
                        'xmas_enabled'          => Request::input('xmas_enabled') === '1' ? '1' : '0',
                        'xmas_timezone'         => $tz,
                        'xmas_prices'           => implode(',', $prices),
                        'xmas_commission'       => (string) (int) $commission,
                        'xmas_note_max'         => (string) $noteMax,
                        'xmas_disabled_options' => implode(',', $off),
                        'xmas_blocked_words'    => mb_substr(trim(Request::text('xmas_blocked_words', false)), 0, 2000),
                    ]);
                    if ($changes !== []) {
                        AuditLog::record((int) $staff['id'], 'settings.update', 'settings', null, $changes);
                    }
                    Session::flash('success', $changes === [] ? 'No había cambios que guardar.' : 'Guardamos la configuración de Navidad.');
                    break;
                default:
                    Response::abort(400, 'Acción no válida.');
            }
        } catch (DomainException | ActionError $e) {
            Session::flash('error', $e->getMessage());
        }
        $this->redirectBack($fallback);
    }
}
