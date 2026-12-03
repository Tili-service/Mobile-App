import 'package:flutter/material.dart';
import '../services/account_service.dart';
import '../theme/theme.dart';
import '../widgets/widgets.dart';
import 'credentials_page.dart';

/* Forgot password screen (mirrors Web-App /forgot-password): sends a password
reset link to the merchant's email address. */
class ResetPasswordLinkPage extends StatefulWidget {
  const ResetPasswordLinkPage({
    super.key,
    required this.isFullScreen,
    required this.onToggleFullScreen,
    this.initialEmail,
  });

  final bool isFullScreen;
  final VoidCallback onToggleFullScreen;
  final String? initialEmail;

  @override
  State<ResetPasswordLinkPage> createState() => _ResetPasswordLinkPageState();
}

class _ResetPasswordLinkPageState extends State<ResetPasswordLinkPage> {
  final _formKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(text: widget.initialEmail ?? '');
  bool _loading = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _goToLogin() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => CredentialsPage(
          isFullScreen: widget.isFullScreen,
          onToggleFullScreen: widget.onToggleFullScreen,
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() => _loading = true);
    try {
      await AccountService.forgotPassword(_emailController.text);
      if (!mounted) return;
      showMessage(context, 'Email envoyé');
    } catch (e) {
      if (mounted) showMessage(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AuthLayout(
      title: 'Mot de passe oublié',
      subtitle: 'Entrez votre adresse email pour recevoir un lien de réinitialisation.',
      headline: 'Pas de\npanique,\non vous aide.',
      tagline: 'Renseignez votre adresse email et nous vous enverrons un lien pour réinitialiser votre mot de passe.',
      onBack: _goToLogin,
      topAction: TiliIconButton(
        icon: widget.isFullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
        tooltip: widget.isFullScreen ? 'Quitter le plein écran' : 'Plein écran',
        bordered: true,
        size: TiliSizes.buttonMd,
        onPressed: widget.onToggleFullScreen,
      ),
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Vous vous souvenez de votre mot de passe ? ', style: context.text.bodyMedium?.copyWith(color: p.textMuted)),
          TextButton(onPressed: _goToLogin, child: const Text('Se connecter')),
        ],
      ),
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TiliField(
                controller: _emailController,
                label: 'Email',
                hint: 'vous@exemple.com',
                icon: Icons.mail_outline,
                large: true,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                onSubmitted: (_) => _submit(),
                validator: (v) => (v == null || v.trim().isEmpty || !v.contains('@')) ? 'Email invalide' : null,
              ),
              const SizedBox(height: TiliSpace.xl),
              TiliButton(
                label: 'Envoyer le lien',
                trailingIcon: Icons.arrow_forward,
                size: TiliButtonSize.lg,
                expand: true,
                loading: _loading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
