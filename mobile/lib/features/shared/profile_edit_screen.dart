import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models/profile_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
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

  late AvatarKind _avatarKind;
  int? _presetId;
  String? _photoBase64;
  DateTime? _birthDate;
  bool _saving = false;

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
    _avatarKind = p.avatarKind;
    _presetId = p.avatarPresetId;
    _photoBase64 = p.avatarPhotoBase64;
    _birthDate = p.birthDate;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _aboutCtrl.dispose();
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
    await widget.appState.updateProfile(
      UserProfile(
        displayName: _nameCtrl.text.trim(),
        avatarKind: _avatarKind,
        avatarPresetId: _avatarKind == AvatarKind.preset ? _presetId : null,
        avatarPhotoBase64: _avatarKind == AvatarKind.photo ? _photoBase64 : null,
        email: _emailCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        birthDate: _birthDate,
        about: _aboutCtrl.text.trim(),
      ),
    );
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(s.tr3('Профиль сохранён', 'Профил захира шуд', 'Profile saved')),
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

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr3('Редактировать профиль', 'Таҳрири профил', 'Edit profile')),
      ),
      body: AbsorbPointer(
        absorbing: !canEdit,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!canEdit)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.warningBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.warningFg.withValues(alpha: 0.35),
                    ),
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
                ),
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
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(s.tr3('Загрузить фото', 'Акс бор кардан', 'Upload photo')),
                  ),
                  TextButton.icon(
                    onPressed: _resetAvatar,
                    icon: const Icon(Icons.restart_alt, size: 18),
                    label: Text(s.tr3('Сбросить', 'Аз нав', 'Reset')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                s.tr3('Или выберите аватар', 'Ё аватар интихоб кунед', 'Or pick an avatar'),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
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
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: s.tr3('Отображаемое имя', 'Номи намоишӣ', 'Display name'),
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? s.tr3('Укажите имя', 'Номро нависед', 'Enter a name')
                    : null,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              _readOnlyField(
                label: s.tr3('Телефон (логин)', 'Телефон (воридшавӣ)', 'Phone (login)'),
                value: widget.appState.session?.phone ?? '',
                icon: Icons.phone_outlined,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Email',
                  prefixIcon: const Icon(Icons.alternate_email),
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return null;
                  final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
                  return ok
                      ? null
                      : s.tr3('Неверный email', 'Email нодуруст', 'Invalid email');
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
                    labelText: s.tr3('Дата рождения', 'Санаи таваллуд', 'Date of birth'),
                    prefixIcon: const Icon(Icons.cake_outlined),
                    suffixIcon: _birthDate == null
                        ? const Icon(Icons.calendar_today_outlined, size: 18)
                        : IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () => setState(() => _birthDate = null),
                          ),
                  ),
                  child: Text(birthLabel),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _aboutCtrl,
                maxLines: 3,
                maxLength: 240,
                decoration: InputDecoration(
                  labelText: s.tr3('О себе', 'Дар бораи худ', 'About'),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (!canEdit || _saving) ? null : _save,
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
      ),
    );
  }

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

  Widget _readOnlyField({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        enabled: false,
      ),
      child: Text(value),
    );
  }
}
