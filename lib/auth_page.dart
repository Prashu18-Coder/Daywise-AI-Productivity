import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'theme.dart';
import 'widgets.dart';

/// Turns Supabase's auth errors into something a person can act on.
String friendlyAuthError(Object e) {
  if (e is! AuthException) return 'Network error. Check your internet and try again.';
  final m = e.message.toLowerCase();
  if (m.contains('invalid login credentials')) {
    return 'Wrong email or password. If you signed up with Google, use "Continue with Google".';
  }
  if (m.contains('email not confirmed')) return 'Confirm your email first: open the link we sent you.';
  if (m.contains('already registered')) return 'This email already has an account. Sign in instead.';
  if (m.contains('rate limit')) return 'Too many emails sent. Wait a while, then try again.';
  if (m.contains('not authorized')) {
    return 'Supabase cannot send email to this address. Turn off "Confirm email" or set up SMTP.';
  }
  if (m.contains('provider is not enabled')) return 'Google sign-in is not enabled in Supabase yet.';
  return e.message;
}

/// Where email links and Google return to. On web, null means the configured Site URL.
String? get authReturnUrl => kIsWeb ? null : Config.authRedirect;

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      pass = TextEditingController(),
      pass2 = TextEditingController();
  bool signUp = false, busy = false, hidden = true, failed = true;
  String? msg;
  StreamSubscription<AuthState>? _sub;

  GoTrueClient get auth => Supabase.instance.client.auth;

  @override
  void initState() {
    super.initState();
    // A Google or email link that comes back with an error arrives here.
    _sub = auth.onAuthStateChange.listen((_) {}, onError: (Object e) => _show(friendlyAuthError(e)));
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final c in [name, email, pass, pass2]) {
      c.dispose();
    }
    super.dispose();
  }

  void _show(String text, {bool error = true}) {
    if (mounted) {
      setState(() {
        msg = text;
        failed = error;
        busy = false;
      });
    }
  }

  /// Runs one auth request with the spinner on and errors shown under the form.
  Future<void> _run(Future<void> Function() request) async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      msg = null;
    });
    try {
      await request();
    } catch (e) {
      _show(friendlyAuthError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _submit() async {
    if (busy || !form.currentState!.validate()) return;
    final e = email.text.trim();
    await _run(() async {
      if (!signUp) {
        await auth.signInWithPassword(email: e, password: pass.text);
        return;
      }
      final r = await auth.signUp(
        email: e,
        password: pass.text,
        data: {'name': name.text.trim()},
        emailRedirectTo: authReturnUrl,
      );
      if (r.session != null) return; // signed in straight away
      // Supabase hides duplicates: an existing email comes back with no identities.
      if (r.user?.identities?.isEmpty ?? false) {
        _show('This email already has an account. Sign in instead.');
        return;
      }
      if (mounted) setState(() => signUp = false);
      _show('Account created. Open the link sent to $e, then sign in here.', error: false);
    });
  }

  Future<void> _google() => _run(() async {
        // Opens the browser; the session arrives later through the deep link.
        final opened = await auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: authReturnUrl,
          authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
        );
        if (!opened) _show('Could not open the browser for Google sign-in.');
      });

  Future<void> _reset() async {
    final e = email.text.trim();
    if (!e.contains('@')) {
      _show('Type your email above first.');
      return;
    }
    await _run(() async {
      await auth.resetPasswordForEmail(e, redirectTo: authReturnUrl);
      _show('Reset link sent. Open it on this phone to choose a new password.', error: false);
    });
  }

  void _switchMode(bool create) => setState(() {
        signUp = create;
        msg = null;
        pass.clear();
        pass2.clear();
        form.currentState?.reset();
      });

  Widget _password(TextEditingController c, String label, String? Function(String?) check, {bool last = true}) =>
      TextFormField(
        controller: c,
        obscureText: hidden,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        autofillHints: [signUp ? AutofillHints.newPassword : AutofillHints.password],
        onFieldSubmitted: last ? (_) => _submit() : null,
        validator: check,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: hidden ? 'Show password' : 'Hide password',
            icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => hidden = !hidden),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget tab(String label, bool create) => Expanded(
          child: signUp == create
              ? FilledButton(onPressed: () {}, child: Text(label))
              : TextButton(onPressed: busy ? null : () => _switchMode(create), child: Text(label)),
        );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
              const Center(child: AppLogo(112)),
              const SizedBox(height: 12),
              Text('DAYWISE', textAlign: TextAlign.center, style: appFont(28, color: cs.primary)),
              Text(signUp ? 'Create your account.' : 'Welcome back.',
                  textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
              const SizedBox(height: 24),
              Row(children: [tab('SIGN IN', false), const SizedBox(width: 8), tab('SIGN UP', true)]),
              const SizedBox(height: 16),
              Form(
                key: form,
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (signUp) ...[
                      TextFormField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                        decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.person_outline)),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      validator: (v) =>
                          RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
                      decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
                    ),
                    const SizedBox(height: 12),
                    _password(pass, 'Password', (v) {
                      if ((v ?? '').isEmpty) return 'Enter your password';
                      return signUp && v!.length < 6 ? 'Use 6 or more characters' : null;
                    }, last: !signUp),
                    if (signUp) ...[
                      const SizedBox(height: 12),
                      _password(pass2, 'Confirm password', (v) => v == pass.text ? null : 'Passwords do not match'),
                    ],
                  ]),
                ),
              ),
              if (!signUp)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: busy ? null : _reset, child: const Text('Forgot password?')),
                ),
              if (msg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(msg!, textAlign: TextAlign.center, style: TextStyle(color: failed ? cs.error : cs.primary)),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy ? null : _submit,
                child: busy
                    ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(signUp ? 'CREATE ACCOUNT' : 'SIGN IN'),
              ),
              const SizedBox(height: 16),
              Row(children: [
                const Expanded(child: Divider()),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text('OR', style: appFont(9, color: cs.onSurfaceVariant))),
                const Expanded(child: Divider()),
              ]),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: busy ? null : _google,
                icon: const Icon(Icons.g_mobiledata, size: 30),
                label: const Text('CONTINUE WITH GOOGLE'),
              ),
              const AppFooter(),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Shown after the user opens a password reset link.
class NewPasswordPage extends StatefulWidget {
  final VoidCallback onDone;
  const NewPasswordPage({super.key, required this.onDone});
  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final pass = TextEditingController();
  bool busy = false;
  String? msg;

  @override
  void dispose() {
    pass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (pass.text.length < 6) {
      setState(() => msg = 'Use 6 or more characters.');
      return;
    }
    setState(() {
      busy = true;
      msg = null;
    });
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(password: pass.text));
      widget.onDone();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          msg = friendlyAuthError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
              Text('NEW PASSWORD', textAlign: TextAlign.center, style: appFont(18, color: Pal.accent)),
              const SizedBox(height: 20),
              TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
              if (msg != null)
                Padding(padding: const EdgeInsets.only(top: 12), child: Text(msg!, style: const TextStyle(color: Pal.danger))),
              const SizedBox(height: 16),
              FilledButton(onPressed: busy ? null : _save, child: const Text('SAVE PASSWORD')),
              TextButton(onPressed: widget.onDone, child: const Text('Skip')),
            ]),
          ),
        ),
      );
}
