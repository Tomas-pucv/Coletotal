import 'package:material_ui/material_ui.dart';

import 'package:taxi1/l10n/app_localizations.dart';
import 'package:taxi1/models/app_user.dart';
import 'package:taxi1/screens/auth/auth_widgets.dart';
import 'package:taxi1/screens/auth/recuperar_clave_screen.dart';
import 'package:taxi1/screens/auth/register_screen.dart';
import 'package:taxi1/services/auth_service.dart';
import 'package:taxi1/theme/app_spacing.dart';
import 'package:taxi1/utils/auth_error_format.dart';
import 'package:taxi1/utils/patente.dart';
import 'package:taxi1/widgets/state_views.dart';

/// Inicio de sesión para colectiveros y administradores.
///
/// Se entra con el correo. El chofer puede entrar también con su **patente**
/// (informe §7.3.1-A): así son las cuentas anteriores a la 0.4.5, que por debajo
/// tienen un correo sintético (ver [AuthService.signInColectivero]).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialRole = UserRole.colectivero});

  final UserRole initialRole;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();

  late UserRole _role = widget.initialRole;
  int _conductor = 1;
  bool _submitting = false;
  String? _error;

  bool get _isDriver => _role == UserRole.colectivero;

  /// Si está entrando con una patente y no con su correo.
  bool get _conPatente =>
      _isDriver &&
      !pareceCorreo(_identifier.text) &&
      isValidPatente(_identifier.text);

  void _recuperar() {
    final escrito = _identifier.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecuperarClaveScreen(
          correoInicial: pareceCorreo(escrito) ? escrito : '',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  void _setRole(UserRole role) {
    if (role == _role) return;
    setState(() {
      _role = role;
      // Una patente no sirve para entrar como administrador; un correo, sí.
      if (!pareceCorreo(_identifier.text)) _identifier.clear();
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });

    final l10n = AppLocalizations.of(context)!;
    try {
      if (_isDriver) {
        await AuthService.instance.signInColectivero(
          identificador: _identifier.text,
          clave: _password.text,
          conductor: _conductor,
        );
      } else {
        await AuthService.instance.signInAdministrador(
          email: _identifier.text,
          clave: _password.text,
        );
      }
      if (!mounted) return;
      final nombre = AuthService.instance.profile?.displayName ?? '';
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.authWelcome(nombre))));
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = authErrorMessage(e.code, l10n, isDriver: _conPatente);
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = l10n.errAuthUnknown;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return AuthScaffold(
      title: l10n.authLoginTitle,
      children: [
        Text(l10n.authRoleQuestion, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        AuthRoleSelector(value: _role, onChanged: _setRole),
        const SizedBox(height: AppSpacing.xl),

        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmailField(
                controller: _identifier,
                oPatente: _isDriver,
                textInputAction: TextInputAction.next,
              ),
              // Sólo con una patente: varios choferes pueden compartir el auto,
              // pero cada correo es de uno.
              ListenableBuilder(
                listenable: _identifier,
                builder: (context, _) => _conPatente
                    ? Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: ConductorSlotSelector(
                          value: _conductor,
                          onChanged: (v) => setState(() => _conductor = v),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: AppSpacing.md),
              PasswordField(
                controller: _password,
                textInputAction: TextInputAction.done,
                onSubmitted: _submit,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _submitting ? null : _recuperar,
                  child: Text(l10n.authForgotPassword),
                ),
              ),
            ],
          ),
        ),

        if (_error case final error?) ...[
          const SizedBox(height: AppSpacing.lg),
          InlineNotice(
            icon: Icons.error_outline,
            message: error,
            tone: StatusTone.error,
          ),
        ],

        const SizedBox(height: AppSpacing.md),
        BotonDeEnvio(
          enviando: _submitting,
          etiqueta: l10n.authSubmitLogin,
          onPressed: _submit,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => RegisterScreen(initialRole: _role),
                  ),
                ),
          child: Text(l10n.authNoAccount),
        ),

        const SizedBox(height: AppSpacing.lg),
        // Recordatorio de que no hay puerta cerrada: quien sólo quiere ver el
        // mapa no necesita nada de esto.
        Text(
          l10n.authGuestHint,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
