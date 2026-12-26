import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/config.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import 'common.dart';
import 'logo.dart';

/// Pantalla completa mientras `maintenance` está activo: no cierra la sesión.
class MaintenanceBanner extends StatelessWidget {
  const MaintenanceBanner({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, state, _) {
        final show = state.boot == BootState.ready &&
            state.maintenance &&
            state.signedIn &&
            !(state.me?.isStaff ?? false);
        return Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (show) const Positioned.fill(child: _MaintenanceGate()),
          ],
        );
      },
    );
  }
}

class _MaintenanceGate extends StatelessWidget {
  const _MaintenanceGate();

  @override
  Widget build(BuildContext context) {
    final notice = context.watch<AppState>().announcement;
    return Material(
      color: Tx.bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            children: [
              const Spacer(flex: 2),
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: Tx.brand,
                  boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .4), blurRadius: 28, offset: const Offset(0, 10))],
                ),
                child: const Icon(CupertinoIcons.wrench_fill, color: Colors.white, size: 40),
              ),
              const SizedBox(height: 22),
              const TrevixLogo(size: 36, glow: false),
              const SizedBox(height: 18),
              Text(
                tr('Estamos en mantenimiento'),
                textAlign: TextAlign.center,
                style: Tx.display(26, weight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                tr('TREVIX está temporalmente en mantenimiento. Perdona las molestias y gracias por tu paciencia.'),
                textAlign: TextAlign.center,
                style: Tx.body(15.5, color: Tx.muted, height: 1.4),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: Tx.brandSoft,
                  border: Border.all(color: Tx.alpha(Tx.purple500, .3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(CupertinoIcons.bell_fill, color: Tx.accent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr('Te enviaremos una notificación cuando la app vuelva a estar disponible en el servidor.'),
                        style: Tx.body(14, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              if (notice.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(notice, textAlign: TextAlign.center, style: Tx.body(13.5, color: Tx.subtle, height: 1.35)),
              ],
              const Spacer(flex: 3),
              Text(tr('Más información'), style: Tx.body(13, weight: FontWeight.w700, color: Tx.subtle)),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _LegalChip(
                    label: tr('Términos'),
                    onTap: () => openInApp(context, AppConfig.web('legal.php?doc=terminos')),
                  ),
                  _LegalChip(
                    label: tr('Privacidad'),
                    onTap: () => openInApp(context, AppConfig.web('legal.php?doc=privacidad')),
                  ),
                  _LegalChip(
                    label: tr('Cookies'),
                    onTap: () => openInApp(context, AppConfig.web('legal.php?doc=cookies')),
                  ),
                  _LegalChip(
                    label: tr('Reembolsos'),
                    onTap: () => openInApp(context, AppConfig.web('legal.php?doc=reembolsos')),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SoftButton(
                label: tr('Comprobar de nuevo'),
                icon: CupertinoIcons.arrow_clockwise,
                expand: true,
                height: 48,
                onPressed: () => context.read<AppState>().refreshConfig(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegalChip extends StatelessWidget {
  const _LegalChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Tx.surface3,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(label, style: Tx.body(13, weight: FontWeight.w600, color: Tx.accent)),
        ),
      ),
    );
  }
}
