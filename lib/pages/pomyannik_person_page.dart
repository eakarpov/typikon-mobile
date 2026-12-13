import '../domain/pomyannik_age.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import 'package:typikon/components/dossier.dart';

import '../apiMapper/pomyannik.dart';
import '../apiMapper/commemoration.dart';
import '../apiMapper/session.dart';
import '../components/api_error_view.dart';
import '../components/sign_in_needed.dart';
import '../components/pomyannik_suffix_selector.dart';
import '../utils/pomyannik_suffix.dart';
import '../dto/pomyannik.dart';
import '../store/pomyannik_cache.dart';
import '../utils/notification_permission.dart';
import '../utils/pomyannik_labels.dart';

/// Карточка лица: даты и то, что из них следует.
///
/// **Счёт приходит с сервера целиком.** День преставления считается первым,
/// оттого третий день — через двое суток, девятый — через восемь, сороковой —
/// через тридцать девять. Повторять это здесь мы не станем: ошибка вышла бы на
/// день и ровно в ту сторону, где день пропускают.
///
/// **Счёт этот — обычай, а не уставное предписание**, и страница обязана
/// сказать об этом словами: спорить с человеком о дне поминовения его родителя
/// у нас нет права.
///
/// **Всё посчитанное протухает в полночь.** «Новопреставленный» живёт сорок
/// дней, годовщина прибавляется в свой день; карточка, пролежавшая открытой
/// через полночь, перезапрашивается при возврате в приложение.
class PomyannikPersonPage extends StatefulWidget {
  const PomyannikPersonPage(context, {super.key, required this.id});

  final String id;

  @override
  State<PomyannikPersonPage> createState() => _PomyannikPersonPageState();
}

class _PomyannikPersonPageState extends State<PomyannikPersonPage>
    with WidgetsBindingObserver {
  late Future<PersonCard> card;
  PersonCard? _loaded;

  /// Правили или убирали — списку позади надо перечитаться.
  bool _changed = false;
  Vocabulary _vocabulary = const Vocabulary();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _loadVocabulary();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Карточка, оставленная открытой на ночь, назавтра неверна: «сороковой день
    // — завтра» превратится в «сегодня», а помета «новопреставленный» однажды
    // просто перестанет быть правдой.
    if (_loaded != null && _loaded!.staleOn(today())) setState(_load);
  }

  void _load() {
    card = getPerson(widget.id);
    card
        .then((value) {
          if (mounted) setState(() => _loaded = value);
        })
        .catchError((Object _) {});
  }

  Future<void> _loadVocabulary() async {
    try {
      final vocabulary = await getVocabulary();
      if (mounted) setState(() => _vocabulary = vocabulary);
    } catch (_) {}
  }

  Future<void> _edit(Person person) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            EditPomyannikPerson(person: person, vocabulary: _vocabulary),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _load();
        // Список позади тоже показывает имя и чин: вернувшись в него, хозяин
        // должен увидеть правку, а не прежнее.
        _changed = true;
      });
    }
  }

  Future<void> _remove(Person person) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          "Убрать имя?",
          style: TextStyle(fontFamily: "OldStandard"),
        ),
        content: Text(
          "${person.display} — из помянника. Запись будет перенесена в корзину, откуда её можно восстановить.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Отмена"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Убрать"),
          ),
        ],
      ),
    );
    if (sure != true) return;

    try {
      await removePerson(person.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failureMessage(e, "имя не убрано"))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Системная «назад» и жест возвращают `null`, а не `_changed`: список после
    // правки имени показывал бы прежнее. Поэтому уход перехватываем и отдаём
    // признак сами — одним путём для кнопки в шапке, кнопки системы и жеста.
    //
    // Перехват включается, только когда есть о чём сообщить: `canPop: false`
    // гасит боковой жест возврата, и держать его выключенным всё время ради
    // случая, который может не наступить, незачем.
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          // Имени в заголовке нет нарочно: список недавних экранов — не то место,
          // где имени из чужого помянника стоит показываться через плечо.
          title: const Text(
            "Помянник",
            style: TextStyle(fontFamily: "OldStandard"),
          ),
          actions: [
            if (_loaded != null) ...[
              IconButton(
                tooltip: "Править",
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(_loaded!.person),
              ),
              IconButton(
                tooltip: "Убрать",
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _remove(_loaded!.person),
              ),
            ],
          ],
        ),
        body: Container(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: FutureBuilder<PersonCard>(
            future: card,
            builder: (context, future) {
              if (future.error is SessionExpiredException) {
                return const SignInNeeded(
                  message:
                      "Помянник хранится при вашей учётной записи и виден только вам.",
                );
              }
              if (future.hasError) {
                return ApiErrorView(
                  error: future.error,
                  message: "Не удалось открыть запись.",
                  onRetry: () => setState(_load),
                );
              }
              if (!future.hasData)
                return const Center(child: CircularProgressIndicator());

              return PomyannikPersonDetails(
                card: future.data!,
                vocabulary: _vocabulary,
                // Список позади помечает отмеченных колокольчиком.
                onReminderChanged: () => setState(() => _changed = true),
              );
            },
          ),
        ),
      ),
    );
  }
}

class PomyannikPersonDetails extends StatelessWidget {
  const PomyannikPersonDetails({
    super.key,
    required this.card,
    required this.vocabulary,
    required this.onReminderChanged,
  });

  final PersonCard card;
  final Vocabulary vocabulary;
  final VoidCallback onReminderChanged;

  @override
  Widget build(BuildContext context) {
    final person = card.person;
    final small = Theme.of(context).textTheme.bodySmall;
    final memorial = card.memorial;
    final sorokoust = card.sorokoust;

    final about = <String>[
      if ((person.signature ?? '').trim().isNotEmpty) person.signature!,
      rankLabel(vocabulary, person),
      if ((person.relation ?? "").isNotEmpty) person.relation!,
      if (commemorationSuffixLabels[person.commemorationSuffix] != null)
        commemorationSuffixLabels[person.commemorationSuffix]!,
    ].where((part) => part.isNotEmpty).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.display,
                style: const TextStyle(
                  fontFamily: "OldStandard",
                  fontSize: 20.0,
                ),
              ),
              if (about.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: Text(about.join(" · "), style: small),
                ),
              if (person.kind == departed && memorial?.newlyDeparted == true)
                Padding(
                  padding: const EdgeInsets.only(top: 6.0),
                  child: Text(
                    "новопреставленный",
                    style: small?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (person.kind == departed && memorial != null) ...[
          const DossierSection(title: "Дни поминовения"),
          _FactLine("Третий день", humanDate(memorial.third)),
          _FactLine("Девятый день", humanDate(memorial.ninth)),
          _FactLine("Сороковой день", humanDate(memorial.fortieth)),
          if (memorial.years > 0)
            _FactLine("Со дня преставления", years(memorial.years)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
            child: Text(
              "День преставления считается первым. Счёт этот повсеместный, но он обычай "
              "счисления, а не уставное предписание.",
              style: small,
            ),
          ),
        ],
        if (sorokoust != null) ...[
          // Отдельным разделом и под своим именем: сорокоуст считается со дня
          // заказа, а не со дня кончины, и заказанный на девятый день кончится
          // на сорок восьмой. Под одним заголовком с сороковым днём они слились
          // бы в одно, чем они не являются.
          DossierSection(
            title: person.kind == living
                ? "Сорокоуст о здравии"
                : "Сорокоуст о упокоении",
          ),
          _FactLine("Начат", humanDate(sorokoust.from)),
          _FactLine("Оканчивается", humanDate(sorokoust.to)),
          _FactLine(
            sorokoust.done ? "Окончен" : "Идёт",
            sorokoust.done
                ? ""
                : "день ${sorokoust.passed} из 40, осталось ${sorokoust.left}",
          ),
          if ((person.sorokoust?.where ?? "").isNotEmpty)
            _FactLine("Где", person.sorokoust!.where!),
        ],
        // Раздел показывается, только если в нём есть чему быть. Заголовок над
        // пустотой обещает то, чего под ним нет.
        if ((person.born ?? "").isNotEmpty ||
            (person.baptized ?? "").isNotEmpty ||
            (person.died ?? "").isNotEmpty ||
            person.nameDay != null) ...[
          const DossierSection(title: "Даты"),
          if ((person.born ?? "").isNotEmpty)
            _FactLine("Рождение", humanDate(person.born)),
          if ((person.baptized ?? "").isNotEmpty)
            _FactLine("Крещение", humanDate(person.baptized)),
          if (person.kind == departed && (person.died ?? "").isNotEmpty)
            _FactLine("Преставление", humanDate(person.died)),
          if (person.nameDay != null) _NameDay(nameDay: person.nameDay!),
        ],
        // Именины считаются от дня рождения: ближайшая память после него. Без
        // дня рождения их не посчитать, и молчать об этом нельзя — пустота
        // читается как «памяти нет», а её просто не от чего отсчитать.
        if (person.nameDay == null && (person.born ?? "").isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 20.0, 16.0, 0.0),
            child: Text(
              "Именины считаются по дню рождения — ближайшая память после него. "
              "Укажите день рождения, и они появятся сами.",
              style: small,
            ),
          ),
        if (!person.isDeparted) ...[
          const DossierSection(title: "Напоминания"),
          _PersonReminder(person: person, onChanged: onReminderChanged),
        ],
        const SizedBox(height: 24.0),
      ],
    );
  }
}

/// Напоминать ли об именинах и дне рождения этого человека.
///
/// Только у живых. Поминальные дни усопших напоминаются все и без отметки —
/// ради них напоминания и включают; а о здравии вписывают многих, и именины
/// каждого из них утренним уведомлением были бы шумом (см. [notifiedPersons]).
class _PersonReminder extends StatefulWidget {
  const _PersonReminder({required this.person, required this.onChanged});

  final Person person;
  final VoidCallback onChanged;

  @override
  State<_PersonReminder> createState() => _PersonReminderState();
}

class _PersonReminderState extends State<_PersonReminder> {
  bool? _on;
  bool _remindersOn = true;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final notified = await notifiedPersons();
    final enabled = await remindersEnabled();
    if (!mounted) return;
    setState(() {
      _on = notified.contains(widget.person.id);
      _remindersOn = enabled;
    });
  }

  Future<void> _toggle(bool value) async {
    // Разрешение спрашиваем здесь же, если напоминания уже включены: иначе
    // отметка стояла бы, а сказать было бы нечем.
    if (value && _remindersOn && !await ensureNotificationPermission()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Без разрешения на уведомления напомнить нечем. "
            "Его можно дать в настройках системы.",
          ),
        ),
      );
      return;
    }
    await setPersonNotified(widget.person.id, value);
    if (!mounted) return;
    setState(() => _on = value);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final nothingToSay = person.nameDay == null && (person.born ?? "").isEmpty;

    // Каждое «почему не придёт» названо словами: отметка, которая молча ничего
    // не делает, хуже отсутствующей.
    final String subtitle;
    if (!_remindersOn) {
      subtitle =
          "Напоминания помянника выключены в настройках — пока их не включить, "
          "отметка ничего не даст.";
    } else if (nothingToSay) {
      subtitle =
          "В карточке нет ни дня рождения, ни именин — напоминать пока не о чем.";
    } else {
      subtitle =
          "В сам день или накануне в 18:00 — по настройке времени напоминаний в помяннике.";
    }

    return SwitchListTile(
      title: const Text("Напоминать об именинах и дне рождения"),
      subtitle: Text(subtitle),
      value: _on ?? false,
      onChanged: _on == null ? null : _toggle,
    );
  }
}

class _NameDay extends StatelessWidget {
  const _NameDay({required this.nameDay});

  final NameDay nameDay;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;

    // Подвижная память ходит вместе с Пасхой, и числа у неё нет вовсе: назвать
    // его здесь значило бы соврать про всякий другой год.
    final when = nameDay.movable
        ? "переходящая память"
        : (nameDay.month != null && nameDay.day != null
              ? humanDate(
                  "2000-${nameDay.month.toString().padLeft(2, "0")}-"
                  "${nameDay.day.toString().padLeft(2, "0")}",
                  withYear: false,
                )
              : "");

    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Именины",
                style: TextStyle(fontFamily: "OldStandard"),
              ),
              Text(when, style: const TextStyle(fontFamily: "OldStandard")),
            ],
          ),
          Text(
            [
              // «Посчитано нами» и «названо человеком» — разные вещи: у первого
              // мы могли и промахнуться, у второго спрашивать нечего.
              nameDay.source == "manual"
                  ? "названы вами"
                  : "посчитаны по дню рождения и святцам",
              if (nameDay.style == "old" && !nameDay.movable)
                "число месяцесловное",
            ].join(", "),
            style: small,
          ),
        ],
      ),
    );
  }
}

/// Строка «имя — значение»: не то же, что DossierLine, где пояснение стоит под
/// именем. Здесь два столбца, и сводить их в один виджет значило бы склеивать
/// разное ради экономии на строчках.
class _FactLine extends StatelessWidget {
  const _FactLine(this.title, this.value);

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 4.0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(title, style: const TextStyle(fontFamily: "OldStandard")),
        ),
        const SizedBox(width: 12.0),
        Text(value, style: const TextStyle(fontFamily: "OldStandard")),
      ],
    ),
  );
}

/// Правка лица.
///
/// Уходит на сервер ЛИЦОМ ЦЕЛИКОМ, а не изменёнными полями: иначе пришлось бы
/// решать, что значит отсутствующее поле — «не трогай» или «сотри», — и на этом
/// вопросе рано или поздно теряется дата преставления.
///
/// Именины здесь не правятся: выбор памяти стоит на указателе святцев, которого
/// у приложения нет, и подставить вместо выбора догадку значило бы решить за
/// человека, чьё имя он носит. Правятся они на сайте.
class EditPomyannikPerson extends StatefulWidget {
  const EditPomyannikPerson({
    super.key,
    required this.person,
    required this.vocabulary,
    this.personSaver,
    this.groupsLoader,
    this.nameChecker,
  });
  final Future<Person> Function(Person)? personSaver;
  final Future<Map<String, dynamic>> Function()? groupsLoader;
  final Future<NameCheck?> Function(String)? nameChecker;

  final Person person;
  final Vocabulary vocabulary;

  @override
  State<EditPomyannikPerson> createState() => _EditPersonState();
}

class _EditPersonState extends State<EditPomyannikPerson> {
  late Person _draft;
  late final TextEditingController _name;
  late final TextEditingController _churchName;
  late final TextEditingController _relation;
  late final TextEditingController _signature;
  late final TextEditingController _manualGenitive, _manualDative;
  late bool _hasNameParadigm;
  late String _checkedName;
  Timer? _nameCheckTimer;
  Map<String, String> _groups = {};
  Object? _groupsError;
  late final TextEditingController _where;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.person.copyWith(
      rank: widget.person.statusRank,
      mark: widget.person.temporaryRank,
      died: widget.person.kind == living ? null : widget.person.died,
    );
    _hasNameParadigm = _draft.hasNameParadigm;
    _checkedName = _draft.commemorated.trim();
    _manualGenitive = TextEditingController(text: _draft.manualGenitive ?? '');
    _manualDative = TextEditingController(text: _draft.manualDative ?? '');
    _name = TextEditingController(text: _draft.name);
    _churchName = TextEditingController(text: _draft.churchName ?? "");
    _signature = TextEditingController(text: _draft.signature ?? "");
    _loadGroups();
    _relation = TextEditingController(text: _draft.relation ?? "");
    _where = TextEditingController(text: _draft.sorokoust?.where ?? "");
  }

  Future<void> _loadGroups() async {
    try {
      final data =
          await (widget.groupsLoader?.call() ?? personalBookRequest('groups'));
      if (mounted)
        setState(() {
          _groups = {
            for (final g in data['groups'])
              g['id'] as String: g['name'] as String,
          };
          _groupsError = null;
        });
    } catch (e) {
      if (mounted) setState(() => _groupsError = e);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _churchName.dispose();
    _relation.dispose();
    _signature.dispose();
    _manualGenitive.dispose();
    _manualDative.dispose();
    _nameCheckTimer?.cancel();

    _where.dispose();
    super.dispose();
  }

  Future<void> _pickDate(String field, String? current) async {
    if (field != 'sorokoust') {
      final value = await showDialog<String>(
        context: context,
        builder: (_) => _LifeDateDialog(current: current),
      );
      if (value != null && mounted)
        setState(() => _draft = _withDate(field, value.isEmpty ? null : value));
      return;
    }
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(current ?? "") ?? now,
      firstDate: DateTime(1800),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null || !mounted) return;
    setState(() => _draft = _withDate(field, today(picked)));
  }

  Person _withDate(String field, String? value) {
    switch (field) {
      case "born":
        return _draft.copyWith(born: value);
      case "baptized":
        return _draft.copyWith(baptized: value);
      case "died":
        return _draft.copyWith(died: value);
      default:
        return _draft.copyWith(
          sorokoust: value == null
              ? null
              : Sorokoust(from: value, where: _where.text.trim()),
        );
    }
  }

  void _checkChangedName() {
    final name = _churchName.text.trim().isEmpty
        ? _name.text.trim()
        : _churchName.text.trim();
    if (name == _checkedName) return;
    _checkedName = name;
    _nameCheckTimer?.cancel();
    _manualGenitive.clear();
    _manualDative.clear();
    setState(() => _hasNameParadigm = false);
    if (name.isEmpty) return;
    _nameCheckTimer = Timer(const Duration(milliseconds: 350), () async {
      final check = await (widget.nameChecker ?? getNameCheck)(name);
      if (mounted && name == _checkedName)
        setState(() => _hasNameParadigm = check?.hasNameParadigm ?? false);
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final dateError = lifeDatesError(_draft.born, _draft.died, _draft.kind);
      if (dateError != null) throw Exception(dateError);
      final person = _draft.copyWith(
        name: _name.text.trim(),
        churchName: _churchName.text.trim().isEmpty
            ? null
            : _churchName.text.trim(),
        manualGenitive: _manualGenitive.text.trim().isEmpty
            ? null
            : _manualGenitive.text.trim(),
        manualDative: _manualDative.text.trim().isEmpty
            ? null
            : _manualDative.text.trim(),
        signature: _signature.text.trim().isEmpty
            ? null
            : _signature.text.trim(),
        relation: _relation.text.trim().isEmpty ? null : _relation.text.trim(),
        sorokoust: _draft.sorokoust == null
            ? null
            : Sorokoust(
                from: _draft.sorokoust!.from,
                where: _where.text.trim().isEmpty ? null : _where.text.trim(),
              ),
      );
      await (widget.personSaver ?? savePerson)(person);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      // Правка не записана — и сказано об этом, а не показано «сохранено».
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failureMessage(e, "правка не записана"))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ranks = widget.vocabulary.ranks
        .where(
          (rank) =>
              rank.suits(_draft.kind) &&
              ageRankSuitsSex(rank.key, _draft.sex) &&
              !rank.isTemporary &&
              rank.key != 'arhierey',
        )
        .toList();
    final marks = widget.vocabulary.ranks
        .where((rank) => rank.suits(_draft.kind) && rank.isTemporary)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Правка",
          style: TextStyle(fontFamily: "OldStandard"),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? "…" : "Записать",
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          TextField(
            controller: _name,
            onChanged: (_) => _checkChangedName(),
            decoration: const InputDecoration(labelText: "Имя"),
          ),
          TextField(
            controller: _signature,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Подпись для себя',
              helperText:
                  'Фамилия, прозвище или уточнение; в молитвы и записку не идёт',
            ),
          ),
          const SizedBox(height: 12),
          const Text('Группы · не более десяти'),
          if (_groupsError != null)
            TextButton(
              onPressed: _loadGroups,
              child: const Text('Не удалось загрузить группы. Повторить'),
            ),
          for (final g in _groups.entries)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(g.value),
              value: _draft.groups.contains(g.key),
              onChanged:
                  _saving ||
                      (!_draft.groups.contains(g.key) &&
                          _draft.groups.length >= 10)
                  ? null
                  : (on) => setState(
                      () => _draft = _draft.copyWith(
                        groups: on == true
                            ? [..._draft.groups, g.key]
                            : _draft.groups.where((id) => id != g.key).toList(),
                      ),
                    ),
            ),
          TextField(
            controller: _relation,
            decoration: const InputDecoration(
              labelText: "Кем приходится",
              helperText:
                  "Для вас, чтобы не спутать двух Николаев. В записку не идёт",
            ),
          ),
          const SizedBox(height: 16.0),
          PomyannikSuffixSelector(
            value: _draft.commemorationSuffix,
            enabled: !_saving,
            onChanged: (value) => setState(
              () => _draft = _draft.copyWith(commemorationSuffix: value),
            ),
          ),
          const SizedBox(height: 16.0),
          DropdownButtonFormField<String>(
            initialValue: _draft.kind,
            decoration: const InputDecoration(labelText: "Раздел"),
            items: const [
              DropdownMenuItem(value: living, child: Text("О здравии")),
              DropdownMenuItem(value: departed, child: Text("О упокоении")),
            ],
            onChanged: (value) => setState(() {
              // Чин мог быть только живым или только усопшим — при переносе он
              // перестаёт подходить, и оставить его значило бы вписать в записку
              // «убиенного» о здравии.
              final rank = widget.vocabulary.rank(_draft.rank);
              _draft = _draft.copyWith(
                kind: value,
                died: value == living ? null : _draft.died,
                mark:
                    widget.vocabulary
                            .rank(_draft.mark)
                            ?.suits(value ?? living) ==
                        false
                    ? null
                    : _draft.mark,
                rankUntil:
                    widget.vocabulary
                            .rank(_draft.mark)
                            ?.suits(value ?? living) ==
                        false
                    ? null
                    : _draft.rankUntil,
                rank: rank != null && !rank.suits(value ?? living)
                    ? null
                    : _draft.rank,
              );
            }),
          ),
          DropdownButtonFormField<String?>(
            initialValue: _draft.sex,
            decoration: const InputDecoration(labelText: "Пол"),
            items: const [
              DropdownMenuItem(value: null, child: Text("не указан")),
              DropdownMenuItem(value: "m", child: Text("мужской")),
              DropdownMenuItem(value: "f", child: Text("женский")),
            ],
            onChanged: (value) => setState(
              () => _draft = _draft.copyWith(
                sex: value,
                rank: ageRankSuitsSex(_draft.rank, value) ? _draft.rank : null,
              ),
            ),
          ),
          if (_draft.rank == 'arhierey')
            const Text('Ранее: архиерей. Уточните чин.'),
          if (ranks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12.0),
              child: Text("Чины не загрузились — этот раз обойдёмся без чина."),
            )
          else
            DropdownButtonFormField<String?>(
              key: ValueKey('rank:${_draft.sex}'),
              initialValue: ranks.any((r) => r.key == _draft.rank)
                  ? _draft.rank
                  : null,
              decoration: const InputDecoration(labelText: "Чин"),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text("без чина"),
                ),
                ...ranks.map(
                  (rank) => DropdownMenuItem<String?>(
                    value: rank.key,
                    child: Text(rank.formFor(_draft.sex).label),
                  ),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _draft = _draft.copyWith(rank: value)),
            ),
          if (_draft.rank == null && _draft.activeRanks.any(ageRanks.contains))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'По датам: ${_draft.activeRanks.contains('mladenets')
                    ? 'младенец'
                    : _draft.activeRanks.contains('otrok')
                    ? 'отрок'
                    : 'отроковица'}',
              ),
            ),
          if (ageRanks.contains(_draft.rank) &&
              personAge(
                    born: _draft.born,
                    died: _draft.died,
                    kind: _draft.kind,
                    on: DateTime.now()
                        .toUtc()
                        .add(const Duration(hours: 3))
                        .toIso8601String()
                        .substring(0, 10),
                  ) ==
                  null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Для проверки возрастной пометы укажите полную дату рождения, а для усопшего — также дату преставления.',
                style: TextStyle(color: Colors.orange),
              ),
            ),
          if (ageRanks.contains(_draft.rank) &&
              !_draft.activeRanks.contains(_draft.rank))
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Выбранная возрастная помета не соответствует датам или полу. При выводе применяется возраст, рассчитанный по датам.',
                style: TextStyle(color: Colors.orange),
              ),
            ),
          DropdownButtonFormField<String?>(
            key: ValueKey('mark:${_draft.kind}'),
            initialValue: marks.any((m) => m.key == _draft.mark)
                ? _draft.mark
                : null,
            decoration: const InputDecoration(labelText: 'Временная помета'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('без пометы'),
              ),
              ...marks.map(
                (m) => DropdownMenuItem<String?>(
                  value: m.key,
                  child: Text(m.formFor(_draft.sex).label),
                ),
              ),
            ],
            onChanged: (v) => setState(
              () => _draft = _draft.copyWith(mark: v, rankUntil: null),
            ),
          ),
          if (_draft.activeRanks.contains('novoprestavlennyy'))
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Новопреставленный — автоматически по 40-й день со дня преставления включительно. На это время заменяет выбранную временную помету.',
              ),
            ),
          if (_draft.mark != null)
            TextFormField(
              key: ValueKey('until:${_draft.rankUntil}'),
              initialValue: _draft.rankUntil,
              decoration: const InputDecoration(
                labelText: 'Помета действует по (ГГГГ-ММ-ДД)',
                helperText: 'Пусто — без срока, последний день включительно',
              ),
              onChanged: (v) => _draft = _draft.copyWith(
                rankUntil: v.trim().isEmpty ? null : v.trim(),
              ),
            ),
          const SizedBox(height: 8.0),
          TextField(
            controller: _churchName,
            onChanged: (_) => _checkChangedName(),
            decoration: const InputDecoration(
              labelText: "Имя наречения",
              helperText: "Если оно другое: «Георгий» при «Юрии»",
            ),
          ),
          if (!_hasNameParadigm) ...[
            TextField(
              controller: _manualGenitive,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Родительный падеж (вручную)',
                helperText: 'Кого? Например: Дарии',
              ),
            ),
            TextField(
              controller: _manualDative,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Дательный падеж (вручную)',
                helperText: 'Кому? Например: Дарии',
              ),
            ),
          ],
          _DateField(
            label: "Рождение",
            value: _draft.born,
            onPick: () => _pickDate("born", _draft.born),
            onClear: () => setState(() => _draft = _draft.copyWith(born: null)),
          ),
          _DateField(
            label: "Крещение",
            value: _draft.baptized,
            onPick: () => _pickDate("baptized", _draft.baptized),
            onClear: () =>
                setState(() => _draft = _draft.copyWith(baptized: null)),
          ),
          if (_draft.kind == departed)
            _DateField(
              label: "Преставление",
              value: _draft.died,
              helper: "Дата преставления переносит имя на заупокойный разворот",
              onPick: () => _pickDate("died", _draft.died),
              onClear: () =>
                  setState(() => _draft = _draft.copyWith(died: null)),
            ),
          _DateField(
            label: _draft.kind == living
                ? "Сорокоуст о здравии начат"
                : "Сорокоуст о упокоении начат",
            value: _draft.sorokoust?.from,
            helper: _draft.kind == departed
                ? "Со дня заказа, а не со дня преставления"
                : null,
            onPick: () => _pickDate("sorokoust", _draft.sorokoust?.from),
            onClear: () =>
                setState(() => _draft = _draft.copyWith(sorokoust: null)),
          ),
          if (_draft.sorokoust != null)
            TextField(
              controller: _where,
              decoration: const InputDecoration(labelText: "Где заказан"),
            ),
          const SizedBox(height: 24.0),
          Text(
            "Именины правятся на сайте: выбор памяти стоит на указателе святцев, и подставлять "
            "вместо выбора догадку значило бы решать за вас, чьё имя вы носите.",
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onPick,
    required this.onClear,
    this.helper,
  });

  final String label;
  final String? value;
  final String? helper;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final set = (value ?? "").isNotEmpty;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        set ? humanDate(value) : (helper ?? "не указана"),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: set
          ? IconButton(
              tooltip: "Убрать дату",
              icon: const Icon(Icons.clear),
              onPressed: onClear,
            )
          : const Icon(Icons.event_outlined),
      onTap: onPick,
    );
  }
}

/// Owns the controller until the closing route animation has unmounted the field.
class _LifeDateDialog extends StatefulWidget {
  const _LifeDateDialog({this.current});
  final String? current;

  @override
  State<_LifeDateDialog> createState() => _LifeDateDialogState();
}

class _LifeDateDialogState extends State<_LifeDateDialog> {
  late final _controller = TextEditingController(text: widget.current ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Дата'),
    content: TextField(
      controller: _controller,
      decoration: const InputDecoration(
        helperText: 'ГГГГ-ММ-ДД, только ГГГГ или --ММ-ДД без года',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Применить'),
      ),
    ],
  );
}
