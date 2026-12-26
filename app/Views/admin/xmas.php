<?php

use Trevix\Controllers\Admin\XmasController;
use Trevix\Models\Xmas;
use Trevix\Services\WalletService;

/**
 * Regalos de Navidad (panel).
 *
 * @var string     $tab
 * @var array      $seasons
 * @var array|null $season
 * @var string     $state
 * @var array      $totals      Xmas::seasonTotals()
 * @var string     $filter
 * @var array      $gifts       Xmas::adminList()
 * @var array      $suspicious
 * @var array      $mismatches
 * @var array      $settings
 * @var array      $options
 * @var int        $page
 * @var array|null $staff
 */
$money = static fn (int $cents): string => WalletService::money($cents);
$disabled = $staff === null ? ' disabled' : '';
$sid = $season !== null ? (int) $season['id'] : null;
$action = url('admin/xmas.php', ['tab' => $tab === 'overview' ? null : $tab, 'season' => $sid]);
$off = array_filter(array_map('trim', explode(',', (string) ($settings['xmas_disabled_options'] ?? ''))));
$cards = [
    ['gift', t('Regalos'), 'gifts', false],
    ['users', t('Personas que regalaron'), 'senders', false],
    ['tree-pine', t('Árboles'), 'trees', false],
    ['lock', t('Retenido (sin abrir)'), 'held', true],
    ['wallet', t('Acreditado a quienes abrieron'), 'released', true],
    ['banknote', t('Comisiones de TREVIX'), 'commissions', true],
    ['rotate-ccw', t('Reembolsado'), 'refunded_amount', true],
    ['flag', t('Notas por revisar'), 'flagged', false],
];
?>
<section class="card admin-card">
    <form method="get" action="<?= e(url('admin/xmas.php')) ?>" class="admin-inline-form">
        <label class="field__label" for="xs"><?= e(t('Temporada')) ?></label>
        <select class="select" id="xs" name="season">
            <?php foreach ($seasons as $s): ?>
                <option value="<?= (int) $s['id'] ?>"<?= (int) $s['id'] === $sid ? ' selected' : '' ?>><?= (int) $s['year'] ?></option>
            <?php endforeach; ?>
        </select>
        <?php if ($tab !== 'overview'): ?><input type="hidden" name="tab" value="<?= e($tab) ?>"><?php endif; ?>
        <button class="btn btn--secondary btn--sm" type="submit"><?= e(t('Ver')) ?></button>
    </form>
    <p class="appeals-item__meta"><?= e(t('Estado: {state} · zona horaria {tz}', ['state' => $state, 'tz' => $settings['xmas_timezone'] ?? ''])) ?></p>
</section>

<section class="stat-grid" aria-label="<?= e(t('Resumen de Navidad')) ?>">
    <?php foreach ($cards as [$iconName, $label, $key, $isMoney]): ?>
        <article class="stat-card">
            <span class="stat-card__icon"><?= icon($iconName) ?></span>
            <p class="stat-card__label"><?= e($label) ?></p>
            <p class="stat-card__value"><?= isset($totals[$key]) ? e($isMoney ? $money((int) $totals[$key]) : compact_number((int) $totals[$key])) : '—' ?></p>
        </article>
    <?php endforeach; ?>
</section>

<nav class="admin-tabs" aria-label="<?= e(t('Secciones de Navidad')) ?>">
    <?php foreach (XmasController::TABS as $key => $label): ?>
        <a class="<?= cx('admin-tabs__item', ['is-active' => $tab === $key]) ?>" href="<?= e(url('admin/xmas.php', ['tab' => $key === 'overview' ? null : $key, 'season' => $sid])) ?>"
            <?= $tab === $key ? 'aria-current="page"' : '' ?>><?= e(t($label)) ?></a>
    <?php endforeach; ?>
</nav>

<?php if ($tab === 'overview'): ?>
    <?php if ($season !== null): ?>
        <section class="card admin-card">
            <h2 class="admin-card__title"><?= e(t('Temporada {year}', ['year' => (int) $season['year']])) ?></h2>
            <form method="post" action="<?= e($action) ?>">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="save_season">
                <input type="hidden" name="season_id" value="<?= (int) $season['id'] ?>">
                <label class="field__label" for="xs-start"><?= e(t('Inicio (hora local)')) ?></label>
                <input class="input" id="xs-start" type="datetime-local" name="starts_at" value="<?= e(str_replace(' ', 'T', substr((string) $season['starts_at'], 0, 16))) ?>">
                <label class="field__label" for="xs-end"><?= e(t('Apertura de regalos (hora local)')) ?></label>
                <input class="input" id="xs-end" type="datetime-local" name="ends_at" value="<?= e(str_replace(' ', 'T', substr((string) $season['ends_at'], 0, 16))) ?>">
                <label class="check"><input type="checkbox" name="enabled" value="1"<?= (int) $season['is_enabled'] === 1 ? ' checked' : '' ?>> <?= e(t('Temporada activa (apagada: no se envían ni se abren regalos)')) ?></label>
                <button class="btn btn--primary" type="submit"<?= $disabled ?>><?= e(t('Guardar temporada')) ?></button>
            </form>
        </section>
    <?php endif; ?>
    <section class="card admin-card">
        <h2 class="admin-card__title"><?= e(t('Crear temporada')) ?></h2>
        <form method="post" action="<?= e($action) ?>" class="admin-inline-form">
            <?= csrf_field() ?>
            <input type="hidden" name="action" value="create_season">
            <input class="input" type="number" name="year" min="2020" max="2100" value="<?= (int) date('Y') ?>">
            <button class="btn btn--secondary" type="submit"<?= $disabled ?>><?= e(t('Crear (1 dic → 1 ene)')) ?></button>
        </form>
    </section>
<?php elseif ($tab === 'gifts'): ?>
    <nav class="admin-tabs admin-tabs--sub">
        <?php foreach (XmasController::FILTERS as $key => $label): ?>
            <a class="<?= cx('admin-tabs__item', ['is-active' => $filter === $key]) ?>" href="<?= e(url('admin/xmas.php', ['tab' => 'gifts', 'season' => $sid, 'filter' => $key === 'all' ? null : $key])) ?>"><?= e(t($label)) ?></a>
        <?php endforeach; ?>
    </nav>
    <section class="card admin-card">
        <div class="table-wrap">
            <table class="table">
                <thead><tr>
                    <th>#</th><th><?= e(t('De')) ?></th><th><?= e(t('Para')) ?></th><th><?= e(t('Valor')) ?></th><th><?= e(t('Neto')) ?></th>
                    <th><?= e(t('Diseño')) ?></th><th><?= e(t('Nota')) ?></th><th><?= e(t('Estado')) ?></th><th></th>
                </tr></thead>
                <tbody>
                <?php foreach ($gifts['items'] as $g): ?>
                    <tr>
                        <td><?= (int) $g['id'] ?><?= (int) $g['is_demo'] === 1 ? ' <small>demo</small>' : '' ?></td>
                        <td>@<?= e((string) ($g['sender_username'] ?? '—')) ?></td>
                        <td>@<?= e((string) ($g['recipient_username'] ?? '—')) ?></td>
                        <td><?= e($money((int) $g['price_cents'])) ?></td>
                        <td><?= e($money((int) $g['net_cents'])) ?> <small>(<?= (int) $g['commission_pct'] ?>%)</small></td>
                        <td><small><?= e($g['color'] . ' · ' . $g['size'] . ' · ' . $g['texture'] . ' · ' . $g['bow']) ?></small></td>
                        <td><?= (int) $g['note_flagged'] === 1 ? '⚠️ ' : '' ?><small><?= e((string) ($g['note'] ?? '')) ?></small></td>
                        <td><?= e(t(Xmas::STATUSES[$g['status']] ?? $g['status'])) ?></td>
                        <td>
                            <?php if ($g['status'] === 'pending'): ?>
                                <form method="post" action="<?= e($action) ?>" class="admin-inline-form">
                                    <?= csrf_field() ?>
                                    <input type="hidden" name="action" value="refund">
                                    <input type="hidden" name="season_id" value="<?= (int) $sid ?>">
                                    <input type="hidden" name="gift_id" value="<?= (int) $g['id'] ?>">
                                    <input class="input input--sm" name="reason" required minlength="5" maxlength="255" placeholder="<?= e(t('Motivo')) ?>">
                                    <button class="btn btn--danger btn--sm" type="submit"<?= $disabled ?>><?= e(t('Reembolsar')) ?></button>
                                </form>
                            <?php endif; ?>
                        </td>
                    </tr>
                <?php endforeach; ?>
                <?php if ($gifts['items'] === []): ?><tr><td colspan="9"><?= e(t('No hay regalos con este filtro.')) ?></td></tr><?php endif; ?>
                </tbody>
            </table>
        </div>
        <?php if ($gifts['hasMore']): ?>
            <a class="btn btn--secondary btn--sm" href="<?= e(url('admin/xmas.php', ['tab' => 'gifts', 'season' => $sid, 'filter' => $filter === 'all' ? null : $filter, 'page' => $page + 1])) ?>"><?= e(t('Siguiente página')) ?></a>
        <?php endif; ?>
    </section>
<?php elseif ($tab === 'fraud'): ?>
    <section class="card admin-card">
        <h2 class="admin-card__title"><?= e(t('Conciliación del dinero retenido')) ?></h2>
        <?php if ($mismatches === []): ?>
            <p>✅ <?= e(t('Todo cuadra: cada regalo tiene su retención y, si se abrió o reembolsó, su cierre exacto.')) ?></p>
        <?php else: ?>
            <p>⚠️ <?= e(t('{n} regalos no cuadran con el libro mayor:', ['n' => count($mismatches)])) ?></p>
            <ul>
                <?php foreach ($mismatches as $m): ?>
                    <li>#<?= (int) $m['id'] ?> · <?= e($m['status']) ?> · <?= e(t('precio {p}, retenido {h}, liberado {r}, comisión {c}, reembolsado {f}', [
                        'p' => $money((int) $m['price_cents']), 'h' => $money((int) $m['held']), 'r' => $money((int) $m['released']),
                        'c' => $money((int) $m['commission']), 'f' => $money((int) $m['refunded']),
                    ])) ?></li>
                <?php endforeach; ?>
            </ul>
        <?php endif; ?>
    </section>
    <section class="card admin-card">
        <h2 class="admin-card__title"><?= e(t('Envíos sospechosos')) ?></h2>
        <p class="appeals-item__meta"><?= e(t('Pares de cuentas con 25 o más regalos o US$ 100 o más en la temporada.')) ?></p>
        <ul>
            <?php foreach ($suspicious as $s): ?>
                <li>@<?= e((string) $s['sender_username']) ?> → @<?= e((string) $s['recipient_username']) ?> · <?= (int) $s['gifts'] ?> · <?= e($money((int) $s['amount'])) ?> · <?= e((string) $s['first_at']) ?> – <?= e((string) $s['last_at']) ?></li>
            <?php endforeach; ?>
            <?php if ($suspicious === []): ?><li><?= e(t('Nada sospechoso por ahora.')) ?></li><?php endif; ?>
        </ul>
    </section>
<?php else: ?>
    <section class="card admin-card">
        <form method="post" action="<?= e($action) ?>">
            <?= csrf_field() ?>
            <input type="hidden" name="action" value="save_settings">
            <label class="check"><input type="checkbox" name="xmas_enabled" value="1"<?= ($settings['xmas_enabled'] ?? '1') === '1' ? ' checked' : '' ?>> <?= e(t('Regalos de Navidad activos')) ?></label>
            <label class="field__label" for="x-tz"><?= e(t('Zona horaria de la temporada')) ?></label>
            <input class="input" id="x-tz" name="xmas_timezone" value="<?= e((string) ($settings['xmas_timezone'] ?? 'America/Bogota')) ?>">
            <label class="field__label" for="x-prices"><?= e(t('Valores permitidos (USD, separados por comas)')) ?></label>
            <input class="input" id="x-prices" name="xmas_prices" value="<?= e((string) ($settings['xmas_prices'] ?? '')) ?>">
            <label class="field__label" for="x-com"><?= e(t('Comisión de TREVIX (%)')) ?></label>
            <input class="input" id="x-com" name="xmas_commission" inputmode="numeric" value="<?= e((string) ($settings['xmas_commission'] ?? '10')) ?>">
            <label class="field__label" for="x-note"><?= e(t('Caracteres máximos de la nota')) ?></label>
            <input class="input" id="x-note" name="xmas_note_max" type="number" min="20" max="500" value="<?= e((string) ($settings['xmas_note_max'] ?? '200')) ?>">
            <label class="field__label" for="x-words"><?= e(t('Palabras bloqueadas en notas (separadas por comas)')) ?></label>
            <textarea class="input" id="x-words" name="xmas_blocked_words" rows="3"><?= e((string) ($settings['xmas_blocked_words'] ?? '')) ?></textarea>
            <p class="field__label"><?= e(t('Personalizaciones apagadas')) ?></p>
            <?php foreach (['colors' => 'color', 'sizes' => 'size', 'textures' => 'texture', 'bows' => 'bow'] as $group => $kind): ?>
                <div class="admin-checks">
                    <?php foreach ($options[$group] as $o): ?>
                        <?php $k = $kind . ':' . $o['key']; ?>
                        <label class="check"><input type="checkbox" name="off[]" value="<?= e($k) ?>"<?= in_array($k, $off, true) ? ' checked' : '' ?>> <?= e($o['label']) ?></label>
                    <?php endforeach; ?>
                </div>
            <?php endforeach; ?>
            <button class="btn btn--primary" type="submit"<?= $disabled ?>><?= e(t('Guardar')) ?></button>
        </form>
    </section>
<?php endif; ?>
