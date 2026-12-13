import 'package:flutter/material.dart';
import '../apiMapper/priest.dart';
import '../apiMapper/session.dart';
import '../components/api_error_view.dart';
import '../components/sign_in_needed.dart';
import '../dto/priest.dart';
import '../store/actions/actions.dart';
import '../store/store.dart';

class PriestAccessPage extends StatefulWidget {
  const PriestAccessPage({
    super.key,
    this.repository = const PriestRepository(),
  });
  final PriestRepository repository;
  @override
  State<PriestAccessPage> createState() => _PriestAccessPageState();
}

class _PriestAccessPageState extends State<PriestAccessPage>
    with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _url = TextEditingController();
  final _email = TextEditingController(), _evidence = TextEditingController();
  PriestProfile? _profile;
  Object? _error;
  bool _loading = true, _busy = false;
  bool _filled = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  Future<void> _load() async {
    final owner = appStore?.state.auth.userId;
    try {
      final profile = await widget.repository.profile();
      if (!mounted || owner != appStore?.state.auth.userId) return;
      appStore?.dispatch(CommemoratorCheckedAction(profile.approved));
      if (!_filled) {
        _title.text = profile.claim?.title ?? '';
        _url.text = profile.claim?.dioceseUrl ?? '';
        _email.text = profile.claim?.email ?? '';
        _evidence.text = profile.claim?.evidence ?? '';
        _filled = true;
      }
      setState(() {
        _profile = profile;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final domain = await widget.repository.submitClaim({
        'title': _title.text.trim(),
        'dioceseUrl': _url.text.trim(),
        'email': _email.text.trim(),
        'evidence': _evidence.text.trim(),
      });
      if (!mounted) return;
      if (domain != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(domain)));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureMessage(e, 'Заявка не отправлена'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in [_title, _url, _email, _evidence]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final claim = profile?.claim;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Доступ для священнослужителей'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить статус',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error is SessionExpiredException
          ? const SignInNeeded(message: 'Войдите, чтобы подать заявку.')
          : _error != null
          ? ApiErrorView(
              error: _error,
              message: 'Не удалось открыть заявку',
              onRetry: _load,
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (profile?.approved == true) ...[
                  Text(
                    profile!.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  const Text('Доступ подтверждён администрацией.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () =>
                        Navigator.pushReplacementNamed(context, '/priest'),
                    child: const Text('Открыть кабинет иерея'),
                  ),
                ] else ...[
                  const Text(
                    'Подайте заявку, чтобы принимать записки на поминовение. '
                    'Нужны страница епархии, где вы названы, и почта для подтверждения. '
                    'Письмо отправляет модератор; ответьте на него, сохранив код.',
                  ),
                  if (claim != null) ...[
                    const SizedBox(height: 20),
                    Text(claim.statusText),
                    if (claim.decisionNote?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Причина: ${claim.decisionNote}'),
                      ),
                  ],
                  if (claim == null || claim.status == 'rejected') ...[
                    const SizedBox(height: 20),
                    Form(
                      key: _form,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _title,
                            enabled: !_busy,
                            maxLength: 120,
                            decoration: const InputDecoration(
                              labelText: 'Сан и имя',
                              hintText: 'Иерей Николай Петров',
                            ),
                            validator: (s) => s?.trim().isNotEmpty == true
                                ? null
                                : 'Укажите сан и имя',
                          ),
                          TextFormField(
                            controller: _url,
                            enabled: !_busy,
                            maxLength: 300,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(
                              labelText: 'Страница епархии',
                            ),
                            validator: (s) {
                              final u = Uri.tryParse(s?.trim() ?? '');
                              return u != null &&
                                      ['http', 'https'].contains(u.scheme) &&
                                      u.host.contains('.')
                                  ? null
                                  : 'Укажите полный адрес страницы';
                            },
                          ),
                          TextFormField(
                            controller: _email,
                            enabled: !_busy,
                            maxLength: 200,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Почта для подтверждения',
                            ),
                            validator: (s) =>
                                RegExp(
                                  r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                ).hasMatch(s?.trim() ?? '')
                                ? null
                                : 'Проверьте адрес почты',
                          ),
                          TextFormField(
                            controller: _evidence,
                            enabled: !_busy,
                            maxLength: 1000,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Комментарий · необязательно',
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: Text(
                              _busy
                                  ? 'Отправляем…'
                                  : claim == null
                                  ? 'Подать заявку'
                                  : 'Подать повторно',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    Text(claim.title),
                    SelectableText(claim.dioceseUrl),
                    Text(claim.email),
                  ],
                ],
              ],
            ),
    );
  }
}
