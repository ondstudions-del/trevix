import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';
import 'auth_widgets.dart';
import 'device_link_screens.dart';
import 'forgot_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  Map<String, String> _errors = {};

  /// La cuenta está en fase de eliminación (true) o suspendida (false); null = sin bloqueo.
  bool? _blockedForDeletion;
  bool _canRestore = false;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final errors = <String, String>{};
    if (_identifier.text.trim().isEmpty) errors['identifier'] = tr('Escribe tu usuario o correo.');
    if (_password.text.isEmpty) errors['password'] = tr('Escribe tu contraseña.');
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AppState>().login(_identifier.text.trim(), _password.text);
      TextInput.finishAutofillContext();
      if (asBool(data['reactivated']) && mounted) toast(context, tr('¡Qué bueno verte de nuevo! Tu cuenta se reactivó.'));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errors = {...e.fields};
        if (!_errors.containsKey('form') && e.fields.isEmpty) _errors['form'] = e.message;
        _blockedForDeletion = e.fields['pending_deletion'] == '1' ? true : (e.fields['suspended'] == '1' ? false : null);
        _canRestore = e.fields['can_restore'] == '1';
      });
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AppState>().restoreAccount(_identifier.text.trim(), _password.text);
      TextInput.finishAutofillContext();
      if (mounted) toast(context, asStr(data['message'], tr('¡Recuperaste tu cuenta! Ya no se eliminará.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errors = {'form': e.fields['form'] ?? e.message};
        if (e.fields['appeal'] == '1') _canRestore = false;
      });
    }
  }

  Future<void> _appeal() async {
    final message = await prompt(
      context,
      tr('Enviar apelación'),
      hint: tr('Explica por qué deberíamos revisar la decisión'),
      action: tr('Enviar'),
      maxLength: 1000,
      multiline: true,
      message: _blockedForDeletion == true
          ? tr('El equipo revisará tu caso antes de que la cuenta se borre. Te responderemos al correo de la cuenta.')
          : tr('El equipo revisará tu suspensión. Te responderemos al correo de la cuenta.'),
    );
    if (message == null || !mounted) return;
    if (message.trim().length < 20) {
      toast(context, tr('Explica tu apelación en al menos 20 caracteres.'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await api.post('auth/appeal', {
        'identifier': _identifier.text.trim(),
        'password': _password.text,
        'message': message.trim(),
      });
      if (mounted) toast(context, asStr(res.map['message'], tr('Recibimos tu apelación.')));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final adding = state.addingAccount;
    return PopScope(
      canPop: !adding,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && adding) state.cancelAddAccount();
      },
      child: Scaffold(
      body: AuthBackground(
        child: SafeArea(
          child: Stack(children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: TrevixLogo(size: 76, glow: true)),
                  const SizedBox(height: 26),
                  Text(adding ? tr('Agregar cuenta') : tr('Bienvenido de nuevo'), textAlign: TextAlign.center, style: Tx.display(30)),
                  const SizedBox(height: 8),
                  Text(
                      adding
                          ? tr('Inicia sesión con otra cuenta. La de @{username} seguirá abierta en este teléfono.', {'username': state.me?.username ?? ''})
                          : tr('Inicia sesión para seguir conectando.'),
                      textAlign: TextAlign.center, style: Tx.body(15.5, color: Tx.muted)),
                  const SizedBox(height: 30),
                  if (state.announcement.isNotEmpty) FormBanner(text: state.announcement, error: false),
                  if (state.maintenance)
                    FormBanner(text: tr('TREVIX está en mantenimiento. Volveremos en breve.'), error: false),
                  if (_errors['form'] != null) FormBanner(text: _errors['form']!),
                  if (_blockedForDeletion != null) ...[
                    if (_blockedForDeletion! && _canRestore) ...[
                      GradientButton(label: tr('Recuperar mi cuenta'), icon: CupertinoIcons.arrow_uturn_left, loading: _busy, onPressed: _restore),
                      const SizedBox(height: 10),
                    ] else ...[
                      SoftButton(label: tr('Enviar apelación'), icon: CupertinoIcons.doc_text, expand: true, height: 46, onPressed: _busy ? null : _appeal),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 6),
                  ],
                  AuthField(
                    controller: _identifier,
                    hint: tr('Usuario o correo'),
                    icon: CupertinoIcons.person,
                    error: _errors['identifier'],
                    keyboard: TextInputType.emailAddress,
                    autofill: const [AutofillHints.username, AutofillHints.email],
                  ),
                  AuthField(
                    controller: _password,
                    hint: tr('Contraseña'),
                    icon: CupertinoIcons.lock,
                    password: true,
                    error: _errors['password'],
                    action: TextInputAction.done,
                    onSubmit: _submit,
                    autofill: const [AutofillHints.password],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      onPressed: () => push(context, const ForgotScreen()),
                      child: Text(tr('¿Olvidaste tu contraseña?'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  GradientButton(label: tr('Iniciar sesión'), loading: _busy, onPressed: _submit),
                  const SizedBox(height: 14),
                  SoftButton(
                    label: tr('Entrar con VINCRIPTAR'),
                    icon: CupertinoIcons.link,
                    expand: true,
                    height: 46,
                    onPressed: () => push(context, const LinkGuestScreen()),
                  ),
                  const SizedBox(height: 26),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(tr('¿No tienes cuenta?'), style: Tx.body(15, color: Tx.muted)),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: state.registrationOpen
                          ? () => push(context, const RegisterScreen())
                          : () => toast(context, tr('El registro está cerrado por ahora.'), error: true),
                      child: Text(tr('Regístrate'), style: Tx.body(15, weight: FontWeight.w700, color: Tx.accent)),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
          if (adding)
            Positioned(
              left: 4,
              top: 4,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                onPressed: state.cancelAddAccount,
                child: Text(tr('Cancelar'), style: Tx.body(16, weight: FontWeight.w600, color: Tx.accent)),
              ),
            ),
          ]),
        ),
      ),
      ),
    );
  }
}
