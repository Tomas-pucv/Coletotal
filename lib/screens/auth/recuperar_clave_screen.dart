import 'package:material_ui/material_ui.dart';

import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/screens/auth/auth_widgets.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/utils/auth_error_format.dart';
import 'package:taxi1/widgets/state_views.dart';

/// "¿Olvidaste tu contraseña?": manda un enlace para elegir otra.
///
/// Contesta lo mismo exista o no la cuenta: de otro modo serviría para averiguar
/// quién está registrado.
class RecuperarClaveScreen extends StatefulWidget {
  const RecuperarClaveScreen({super.key, this.correoInicial = ''});

  /// Lo que ya se escribió en el inicio de sesión, si era un correo.
  final String correoInicial;

  @override
  State<RecuperarClaveScreen> createState() => _RecuperarClaveScreenState();
}

class _RecuperarClaveScreenState extends State<RecuperarClaveScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _correo = TextEditingController(text: widget.correoInicial);
  bool _enviando = false;
  String? _enviadoA;
  String? _error;

  @override
  void dispose() {
    _correo.dispose();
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
      await AuthService.instance.enviarRecuperacion(correo);
    } on AuthFailure catch (e) {
      error = authErrorMessage(e.code, l10n, isDriver: false);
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

    return AuthScaffold(
      title: l10n.recoverTitle,
      children: [
        Text(l10n.recoverIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: AppSpacing.xl),
        Form(
          key: _formKey,
          child: EmailField(
            controller: _correo,
            textInputAction: TextInputAction.done,
            onSubmitted: _enviar,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_error ?? _enviadoA case final _?) ...[
          Semantics(
            liveRegion: true,
            child: _error == null
                ? InlineNotice(
                    icon: Icons.mark_email_read_outlined,
                    message: l10n.recoverSent(_enviadoA!),
                    tone: StatusTone.neutral,
                  )
                : InlineNotice(
                    icon: Icons.error_outline,
                    message: _error!,
                    tone: StatusTone.error,
                  ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        BotonDeEnvio(
          enviando: _enviando,
          etiqueta: _enviadoA == null ? l10n.recoverSend : l10n.recoverResend,
          onPressed: _enviar,
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(l10n.recoverPatenteTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.recoverPatenteBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
