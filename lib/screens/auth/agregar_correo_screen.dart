import 'package:material_ui/material_ui.dart';

import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/screens/auth/auth_widgets.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/services/turno_service.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/utils/auth_error_format.dart';
import 'package:taxi1/widgets/state_views.dart';

/// Un chofer que entra con su patente agrega un correo de verdad, para poder
/// recuperar su contraseña.
///
/// Sólo fuera de turno: al confirmar el correo, Firebase cierra la sesión, y en
/// pleno turno eso borraría su auto del mapa.
class AgregarCorreoScreen extends StatefulWidget {
  const AgregarCorreoScreen({super.key});

  @override
  State<AgregarCorreoScreen> createState() => _AgregarCorreoScreenState();
}

class _AgregarCorreoScreenState extends State<AgregarCorreoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  bool _enviando = false;
  String? _enviadoA;
  String? _error;

  @override
  void dispose() {
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_enviando || !(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _enviando = true;
      _error = null;
    });
    final l10n = AppLocalizations.of(context)!;
    final correo = _correo.text.trim();
    String? error;
    try {
      await AuthService.instance.agregarCorreo(
        correo: correo,
        clave: _clave.text,
      );
    } on AuthFailure catch (e) {
      error = e.code == AuthErrorCode.credencialesInvalidas
          ? l10n.addEmailWrongPassword
          : authErrorMessage(e.code, l10n, isDriver: true);
    }
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _error = error;
      _enviadoA = error == null ? correo : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    if (_enviadoA case final correo?) {
      return AuthScaffold(
        title: l10n.addEmailTitle,
        children: [
          Icon(
            Icons.mark_email_read_outlined,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.addEmailSentTitle(correo),
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.addEmailSentBody, style: theme.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.lg),
          InlineNotice(
            icon: Icons.warning_amber_outlined,
            message: l10n.addEmailSentWarning,
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.gotIt),
          ),
        ],
      );
    }

    return ListenableBuilder(
      listenable: TurnoService.instance,
      builder: (context, _) {
        final enTurno = TurnoService.instance.enTurno;
        return AuthScaffold(
          title: l10n.addEmailTitle,
          children: [
            Text(l10n.addEmailIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.xl),
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EmailField(
                    controller: _correo,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  PasswordField(
                    controller: _clave,
                    label: l10n.addEmailCurrentPassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: enTurno ? null : _enviar,
                  ),
                ],
              ),
            ),
            if (enTurno || _error != null) ...[
              const SizedBox(height: AppSpacing.lg),
              Semantics(
                liveRegion: true,
                child: InlineNotice(
                  icon: enTurno ? Icons.navigation : Icons.error_outline,
                  message: enTurno ? l10n.addEmailInShift : _error!,
                  tone: enTurno ? StatusTone.warning : StatusTone.error,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            BotonDeEnvio(
              enviando: _enviando,
              etiqueta: l10n.addEmailSend,
              onPressed: enTurno ? null : _enviar,
            ),
          ],
        );
      },
    );
  }
}
