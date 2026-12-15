import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/design/mint_header.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/salary/payout_mask.dart';
import '../../data/models/profile_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../teacher/payout_method_screen.dart';
import '../teacher/salary_payout_section.dart' show channelLabel;
import 'profile_avatar.dart';

/// Экран редактирования профиля: аватар (фото или пресет), имя и контактная
/// информация. Данные хранятся локально; в режиме API редактирование недоступно.
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _aboutCtrl;
  late final TextEditingController _telegramCtrl;
  late final TextEditingController _specCtrl;
  late final TextEditingController _expCtrl;
  late final TextEditingController _eduCtrl;
  late final TextEditingController _certCtrl;

  late AvatarKind _avatarKind;
  int? _presetId;
  String? _photoBase64;
  DateTime? _birthDate;
  bool _saving = false;
  bool _saved = false;

  /// Снимок профиля при открытии: по нему определяется «есть несохранённые правки».
  late final String _baseline;

  // Максимальный размер фото аватара (локальное хранение в prefs).
  static const int _maxPhotoBytes = 2 * 1024 * 1024;

  @override
  void initState() {
    super.initState();
    final p = widget.appState.profile;
    final sess = widget.appState.session;
    _nameCtrl = TextEditingController(
      text: p.displayName.isNotEmpty ? p.displayName : (sess?.name ?? ''),
    );
    _emailCtrl = TextEditingController(text: p.email);
    _cityCtrl = TextEditingController(text: p.city);
    _aboutCtrl = TextEditingController(text: p.about);
    _telegramCtrl = TextEditingController(text: p.telegram);
    _specCtrl = TextEditingController(text: p.specialization);
    _expCtrl = TextEditingController(text: p.experienceYears?.toString() ?? '');
    _eduCtrl = TextEditingController(text: p.education);
    _certCtrl = TextEditingController(text: p.certificates);
    _avatarKind = p.avatarKind;
    _presetId = p.avatarPresetId;
    _photoBase64 = p.avatarPhotoBase64;
    _birthDate = p.birthDate;
    _baseline = _draft().encode();
  }

  bool get _isTeacher => widget.appState.session?.role == 'teacher';

  /// Профиль из текущих значений формы.
  UserProfile _draft() => UserProfile(
        displayName: _nameCtrl.text.trim(),
        avatarKind: _avatarKind,
        avatarPresetId: _avatarKind == AvatarKind.preset ? _presetId : null,
        avatarPhotoBase64:
            _avatarKind == AvatarKind.photo ? _photoBase64 : null,
        email: _emailCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        birthDate: _birthDate,
        about: _aboutCtrl.text.trim(),
        telegram: _telegramCtrl.text.trim(),
        specialization: _specCtrl.text.trim(),
        experienceYears: int.tryParse(_expCtrl.text.trim()),
        education: _eduCtrl.text.trim(),
        certificates: _certCtrl.text.trim(),
      );

  bool get _dirty => !_saved && _draft().encode() != _baseline;

  Future<bool> _confirmDiscard() async {
    final s = L10n.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr3('Отменить изменения?', 'Тағйирот бекор шавад?',
            'Discard changes?')),
        content: Text(s.tr3(
            'Несохранённые правки будут потеряны.',
            'Тағйироти захиранашуда гум мешавад.',
            'Unsaved edits will be lost.')),
        actions: [
          TextButton(
            key: const Key('keepEditing'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.tr3('Продолжить', 'Идома додан', 'Keep editing')),
          ),
          TextButton(
            key: const Key('discardChanges'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.tr3('Отменить', 'Бекор кардан', 'Discard')),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _aboutCtrl.dispose();
    _telegramCtrl.dispose();
    _specCtrl.dispose();
    _expCtrl.dispose();
    _eduCtrl.dispose();
    _certCtrl.dispose();
    super.dispose();
  }

  UserProfile get _preview => UserProfile(
        displayName: _nameCtrl.text,
        avatarKind: _avatarKind,
        avatarPresetId: _presetId,
        avatarPhotoBase64: _photoBase64,
      );

  Future<void> _pickPhoto() async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final files = result?.files ?? const [];
      if (files.isEmpty) return;
      final bytes = files.first.bytes;
      if (bytes == null) return;
      if (bytes.length > _maxPhotoBytes) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(s.tr3(
              'Фото слишком большое (до 2 МБ)',
              'Акс хеле калон аст (то 2 МБ)',
              'Photo is too large (up to 2 MB)',
            )),
          ),
        );
        return;
      }
      setState(() {
        _photoBase64 = base64Encode(bytes);
        _avatarKind = AvatarKind.photo;
      });
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(s.tr3(
            'Не удалось выбрать фото',
            'Аксро интихоб кардан нашуд',
            'Could not pick a photo',
          )),
        ),
      );
    }
  }

  void _selectPreset(int id) {
    setState(() {
      _presetId = id;
      _avatarKind = AvatarKind.preset;
    });
  }

  void _resetAvatar() {
    setState(() {
      _avatarKind = AvatarKind.none;
      _presetId = null;
      _photoBase64 = null;
    });
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1950),
      lastDate: now,
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await widget.appState.updateProfile(_draft());
    _saved = true;
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
            s.tr3('Профиль сохранён', 'Профил захира шуд', 'Profile saved')),
      ),
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final canEdit = widget.appState.canEditProfile;
    final birthLabel = _birthDate == null
        ? s.tr3('Не указана', 'Нишон дода нашуд', 'Not set')
        : s.formatDate(_birthDate!);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmDiscard() && mounted) {
          _saved = true; // правки сброшены сознательно: повторно не спрашивать
          nav.pop();
        }
      },
      child: Scaffold(
        // Кабинет преподавателя: мятная шапка вместо `AppBar` (эскиз ProfileEdit).
        appBar: _isTeacher
            ? null
            : AppBar(
                title: Text(s.tr3('Редактировать профиль', 'Таҳрири профил',
                    'Edit profile')),
              ),
        body: _frame(s, AbsorbPointer(
          absorbing: !canEdit,
          child: Form(
            key: _formKey,
            onChanged: () => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!canEdit) _apiBanner(s),
                _card(
                  s.tr3('Фото профиля', 'Акси профил', 'Profile photo'),
                  Icons.account_circle_outlined,
                  [
                    Center(
                      child: ProfileAvatar(
                        profile: _preview,
                        fallbackName: _nameCtrl.text,
                        radius: 44,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickPhoto,
                          icon:
                              const Icon(Icons.photo_camera_outlined, size: 18),
                          label: Text(s.tr3('Загрузить фото', 'Акс бор кардан',
                              'Upload photo')),
                        ),
                        TextButton.icon(
                          onPressed: _resetAvatar,
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: Text(s.tr3('Сбросить', 'Аз нав', 'Reset')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        s.tr3('JPG или PNG, до 2 МБ', 'JPG ё PNG, то 2 МБ',
                            'JPG or PNG, up to 2 MB'),
                        style:
                            TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.tr3('Или выберите аватар', 'Ё аватар интихоб кунед',
                          'Or pick an avatar'),
                      style:
                          TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < kAvatarPresets.length; i++)
                          _presetChip(i),
                      ],
                    ),
                  ],
                ),
                _card(
                  s.tr3('Контакты', 'Тамосҳо', 'Contacts'),
                  Icons.contact_page_outlined,
                  [
                    TextFormField(
                      controller: _nameCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: s.tr3(
                            'Отображаемое имя', 'Номи намоишӣ', 'Display name'),
                        prefixIcon: const Icon(Icons.badge_outlined),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? s.tr3(
                              'Укажите имя', 'Номро нависед', 'Enter a name')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    InputDecorator(
                      decoration: InputDecoration(
                        labelText: s.tr3('Телефон (логин)',
                            'Телефон (воридшавӣ)', 'Phone (login)'),
                        prefixIcon: const Icon(Icons.phone_outlined),
                        enabled: false,
                        helperText:
                            s.tr3('Подтверждён', 'Тасдиқ шудааст', 'Verified'),
                        suffixIcon: Icon(Icons.verified,
                            key: const Key('phoneVerified'),
                            color: context.successFg),
                      ),
                      child: Text(widget.appState.session?.phone ?? ''),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.alternate_email),
                      ),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.isEmpty) return null;
                        final ok =
                            RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
                        return ok
                            ? null
                            : s.tr3('Неверный email', 'Email нодуруст',
                                'Invalid email');
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _telegramCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Telegram',
                        hintText: '@username',
                        prefixIcon: Icon(Icons.send_outlined),
                      ),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.isEmpty) return null;
                        return RegExp(r'^@?[A-Za-z0-9_]{5,32}$').hasMatch(t)
                            ? null
                            : s.tr3(
                                'Неверный Telegram (5–32 символа: буквы, цифры, _)',
                                'Telegram нодуруст (5–32 аломат)',
                                'Invalid Telegram (5–32 chars: letters, digits, _)');
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _cityCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: s.tr3('Город', 'Шаҳр', 'City'),
                        prefixIcon: const Icon(Icons.location_city_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: _pickBirthDate,
                      borderRadius: BorderRadius.circular(LiniyaRadii.field),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: s.tr3('Дата рождения', 'Санаи таваллуд',
                              'Date of birth'),
                          prefixIcon: const Icon(Icons.cake_outlined),
                          suffixIcon: _birthDate == null
                              ? const Icon(Icons.calendar_today_outlined,
                                  size: 18)
                              : IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () =>
                                      setState(() => _birthDate = null),
                                ),
                        ),
                        child: Text(birthLabel),
                      ),
                    ),
                  ],
                ),
                if (_isTeacher) ...[
                  _card(
                    s.tr3('Профессиональный профиль', 'Профили касбӣ',
                        'Professional profile'),
                    Icons.school_outlined,
                    [
                      TextFormField(
                        key: const Key('specField'),
                        controller: _specCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.tr3('Специализация / предметы',
                              'Ихтисос / фанҳо', 'Specialization / subjects'),
                          hintText: s.tr3('Математика, Физика', 'Риёзӣ, Физика',
                              'Math, Physics'),
                          prefixIcon: const Icon(Icons.menu_book_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('expField'),
                        controller: _expCtrl,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: s.tr3(
                              'Опыт преподавания, лет',
                              'Таҷрибаи таълим, сол',
                              'Teaching experience, years'),
                          prefixIcon: const Icon(Icons.timeline_outlined),
                        ),
                        validator: (v) {
                          final t = v?.trim() ?? '';
                          if (t.isEmpty) return null;
                          final n = int.tryParse(t);
                          return (n != null && n >= 0 && n <= 60)
                              ? null
                              : s.tr3(
                                  'От 0 до 60', 'Аз 0 то 60', 'From 0 to 60');
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _eduCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText:
                              s.tr3('Образование', 'Маълумот', 'Education'),
                          prefixIcon:
                              const Icon(Icons.account_balance_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _certCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: s.tr3(
                              'Сертификаты', 'Сертификатҳо', 'Certificates'),
                          alignLabelWithHint: true,
                          prefixIcon:
                              const Icon(Icons.workspace_premium_outlined),
                        ),
                      ),
                    ],
                  ),
                ],
                _card(
                  s.tr3('О себе', 'Дар бораи худ', 'About'),
                  Icons.notes_outlined,
                  [
                    TextFormField(
                      key: const Key('aboutField'),
                      controller: _aboutCtrl,
                      maxLines: 4,
                      maxLength: 300,
                      decoration: InputDecoration(
                        hintText: s.tr3('Кратко о себе',
                            'Мухтасар дар бораи худ', 'A few words about you'),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
                if (_isTeacher)
                  AnimatedBuilder(
                    animation: widget.appState,
                    builder: (context, _) {
                      final m = widget.appState.payoutMethod;
                      return _card(
                        s.tr3('Получение выплат', 'Гирифтани пардохт',
                            'Payout details'),
                        Icons.account_balance_wallet_outlined,
                        [
                          ListTile(
                            key: const Key('payoutMethodTile'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              m.needsRequisites &&
                                      maskRequisites(m.requisites).isNotEmpty
                                  ? '${channelLabel(s, m.channel)} · ${maskRequisites(m.requisites)}'
                                  : channelLabel(s, m.channel),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            subtitle: Text(s.tr3(
                                'Куда центр переводит зарплату',
                                'Маркази таълимӣ маошро ба куҷо мегузаронад',
                                'Where the center pays your salary')),
                            trailing: TextButton(
                              onPressed: () => pushInTab<void>(
                                  context,
                                  (_) => PayoutMethodScreen(
                                      appState: widget.appState)),
                              child:
                                  Text(s.tr3('Изменить', 'Тағйир', 'Change')),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    key: const Key('saveProfile'),
                    onPressed: (!canEdit || _saving || !_dirty) ? null : _save,
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: cs.onPrimary,
                            ),
                          )
                        : Text(s.save),
                  ),
                ),
              ],
            ),
          ),
        )),
      ),
    );
  }

  /// Для преподавателя форму оборачивает мятная шапка, для остальных — как есть.
  Widget _frame(AppStrings s, Widget form) {
    if (!_isTeacher) return form;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiniyaMintHeader(
          title: s.tr3('Редактирование профиля', 'Таҳрири профил',
              'Edit profile'),
          onBack: () => Navigator.of(context).maybePop(),
        ),
        Expanded(child: form),
      ],
    );
  }

  Widget _card(String title, IconData icon, List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon,
                      size: 20, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      );

  Widget _apiBanner(AppStrings s) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.warningBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.warningFg.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: context.warningFg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.tr3(
                  'Редактирование профиля недоступно в режиме API',
                  'Таҳрир дар ҳолати API дастрас нест',
                  'Profile editing is not available in API mode',
                ),
                style: TextStyle(
                  fontSize: 13,
                  color: context.warningFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _presetChip(int id) {
    final cs = Theme.of(context).colorScheme;
    final preset = kAvatarPresets[id];
    final selected = _avatarKind == AvatarKind.preset && _presetId == id;
    return InkResponse(
      key: Key('preset-$id'),
      radius: 30,
      onTap: () => _selectPreset(id),
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: preset.background,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? cs.primary : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: Icon(preset.icon, color: preset.foreground),
      ),
    );
  }
}
