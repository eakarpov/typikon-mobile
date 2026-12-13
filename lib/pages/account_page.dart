import 'dart:async';
import 'package:google_sign_in/google_sign_in.dart';
import '../apiMapper/auth.dart' as auth_api;
import '../utils/commemorator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import '../apiMapper/personal_profile.dart';
import '../apiMapper/session.dart';
import '../components/api_error_view.dart';
import '../components/sign_in_needed.dart';
import '../dto/personal_profile.dart';
import '../store/models/models.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    this.repository = const PersonalProfileRepository(),
  });
  final PersonalProfileRepository repository;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Аккаунт')),
    body: StoreConnector<AppState, AuthState>(
      converter: (s) => s.state.auth,
      distinct: true,
      builder: (context, auth) => !auth.isSignedIn || auth.userId == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Вы не вошли в аккаунт'),
                  const _AccountSignIn(signedIn: false),
                ],
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: _ProfileEditor(
                    key: ValueKey(auth.userId),
                    userId: auth.userId!,
                    isPriest: auth.isCommemorator,
                    repository: repository,
                  ),
                ),
                const SafeArea(
                  top: false,
                  child: _AccountSignIn(signedIn: true),
                ),
              ],
            ),
    ),
  );
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({
    super.key,
    required this.userId,
    required this.isPriest,
    required this.repository,
  });
  final String userId;
  final bool isPriest;
  final PersonalProfileRepository repository;
  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _surname = TextEditingController(),
      _email = TextEditingController(),
      _phone = TextEditingController();
  bool _loading = true, _saving = false;
  Object? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _surname, _email, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final profile = await widget.repository.load(widget.userId);
      if (!mounted) return;
      _name.text = profile.name;
      _surname.text = profile.surname;
      _email.text = profile.email;
      _phone.text = profile.phone;
      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.repository.save(
        PersonalProfile(
          userId: widget.userId,
          name: _name.text,
          surname: _surname.text,
          email: _email.text,
          phone: _phone.text,
        ),
      );
      if (!mounted) return;
      await _load();
      if (mounted && _error == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Данные сохранены')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureMessage(e, 'Данные не сохранены'))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error is SessionExpiredException) {
      return const SignInNeeded(
        message: 'Войдите, чтобы изменить данные аккаунта.',
      );
    }
    if (_error != null) {
      return ApiErrorView(
        error: _error,
        message: 'Не удалось загрузить профиль',
        onRetry: _load,
      );
    }
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Ваши данные', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextFormField(
            key: const ValueKey('profile-name'),
            controller: _name,
            enabled: !_saving,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Имя'),
          ),
          TextFormField(
            key: const ValueKey('profile-surname'),
            controller: _surname,
            enabled: !_saving,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Фамилия'),
          ),
          TextFormField(
            key: const ValueKey('profile-email'),
            controller: _email,
            enabled: !_saving,
            maxLength: 254,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Почта для связи',
              helperText:
                  'Изменение почты профиля не меняет аккаунт для входа.',
              helperMaxLines: 2,
            ),
            validator: (v) =>
                v?.trim().isNotEmpty == true &&
                    !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v!.trim())
                ? 'Проверьте адрес почты'
                : null,
          ),
          TextFormField(
            key: const ValueKey('profile-phone'),
            controller: _phone,
            enabled: !_saving,
            maxLength: 32,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Телефон'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Сохраняем…' : 'Сохранить данные'),
          ),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Доступ для священнослужителей'),
            subtitle: Text(
              widget.isPriest
                  ? 'Доступ подтверждён'
                  : 'Подать заявку или проверить её статус',
            ),
            onTap: () => Navigator.pushNamed(context, '/priest/access'),
          ),
          if (widget.isPriest)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Кабинет иерея'),
              onTap: () => Navigator.pushNamed(context, '/priest'),
            ),
        ],
      ),
    );
  }
}

class _AccountSignIn extends StatefulWidget {
  const _AccountSignIn({required this.signedIn});
  final bool signedIn;
  @override
  State<_AccountSignIn> createState() => _AccountSignInState();
}

class _AccountSignInState extends State<_AccountSignIn> {
  bool _authInProgress = false;
  void onSignIn(BuildContext context) async {
    if (_authInProgress) return;
    setState(() {
      _authInProgress = true;
    });
    try {
      await auth_api.signInWithGoogle(StoreProvider.of<AppState>(context));
      // Спрашиваем сразу: иначе раздел поданных записок появился бы у
      // подтверждённого только со следующим запуском.
      forgetCommemorator();
      unawaited(refreshCommemorator());
    } on GoogleSignInException catch (e) {
      // Закрыл окно входа — это не неудача, и сообщать о ней незачем.
      if (e.code != GoogleSignInExceptionCode.canceled && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Не удалось войти через Google")),
        );
      }
    } catch (e) {
      if (context.mounted) {
        // Не текст исключения: см. failureMessage.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureMessage(e, "Не удалось войти"))),
        );
      }
    } finally {
      if (mounted)
        setState(() {
          _authInProgress = false;
        });
    }
  }

  void onSignOut(BuildContext context) async {
    if (_authInProgress) return;
    setState(() {
      _authInProgress = true;
    });
    try {
      await auth_api.signOut(StoreProvider.of<AppState>(context));
      forgetCommemorator();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureMessage(e, "Не удалось выйти"))),
        );
      }
    } finally {
      if (mounted)
        setState(() {
          _authInProgress = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _authInProgress
        ? null
        : () => widget.signedIn ? onSignOut(context) : onSignIn(context),
    icon: Icon(widget.signedIn ? Icons.logout : Icons.login),
    label: Text(
      _authInProgress
          ? 'Подождите…'
          : widget.signedIn
          ? 'Выйти'
          : 'Войти через Google',
    ),
  );
}
