import 'dart:convert';

/// Способ задания аватара пользователя.
enum AvatarKind {
  /// Инициалы на цветном фоне (по умолчанию).
  none,

  /// Пресет из набора: цвет фона + иконка.
  preset,

  /// Загруженное фото (локально, base64).
  photo,
}

AvatarKind _avatarKindFromName(String? name) {
  switch (name) {
    case 'preset':
      return AvatarKind.preset;
    case 'photo':
      return AvatarKind.photo;
    default:
      return AvatarKind.none;
  }
}

/// Редактируемый профиль пользователя (локальный, mock): отображаемое имя,
/// аватар и контактная информация. Хранится локально по аккаунту; серверного
/// эндпоинта нет, в режиме API редактирование недоступно.
class UserProfile {
  const UserProfile({
    this.displayName = '',
    this.avatarKind = AvatarKind.none,
    this.avatarPresetId,
    this.avatarPhotoBase64,
    this.email = '',
    this.city = '',
    this.birthDate,
    this.about = '',
    this.specialization = '',
    this.experienceYears,
    this.education = '',
    this.certificates = '',
    this.telegram = '',
  });

  final String displayName;
  final AvatarKind avatarKind;

  /// Индекс пресета аватара (0..N-1) при [avatarKind] == preset.
  final int? avatarPresetId;

  /// Base64 изображения при [avatarKind] == photo.
  final String? avatarPhotoBase64;

  final String email;
  final String city;
  final DateTime? birthDate;
  final String about;

  /// Профессиональные сведения сотрудника / преподавателя.
  final String specialization;
  final int? experienceYears;
  final String education;
  final String certificates;
  final String telegram;

  static const UserProfile empty = UserProfile();

  /// Профиль без заполненных полей (используется как «ещё не задан»).
  bool get isEmpty =>
      displayName.isEmpty &&
      avatarKind == AvatarKind.none &&
      email.isEmpty &&
      city.isEmpty &&
      birthDate == null &&
      about.isEmpty &&
      specialization.isEmpty &&
      experienceYears == null &&
      education.isEmpty &&
      certificates.isEmpty &&
      telegram.isEmpty;

  UserProfile copyWith({
    String? displayName,
    AvatarKind? avatarKind,
    int? avatarPresetId,
    bool clearPresetId = false,
    String? avatarPhotoBase64,
    bool clearPhoto = false,
    String? email,
    String? city,
    DateTime? birthDate,
    bool clearBirthDate = false,
    String? about,
    String? specialization,
    int? experienceYears,
    bool clearExperienceYears = false,
    String? education,
    String? certificates,
    String? telegram,
  }) {
    return UserProfile(
      displayName: displayName ?? this.displayName,
      avatarKind: avatarKind ?? this.avatarKind,
      avatarPresetId:
          clearPresetId ? null : (avatarPresetId ?? this.avatarPresetId),
      avatarPhotoBase64:
          clearPhoto ? null : (avatarPhotoBase64 ?? this.avatarPhotoBase64),
      email: email ?? this.email,
      city: city ?? this.city,
      birthDate: clearBirthDate ? null : (birthDate ?? this.birthDate),
      about: about ?? this.about,
      specialization: specialization ?? this.specialization,
      experienceYears: clearExperienceYears
          ? null
          : (experienceYears ?? this.experienceYears),
      education: education ?? this.education,
      certificates: certificates ?? this.certificates,
      telegram: telegram ?? this.telegram,
    );
  }

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'avatarKind': avatarKind.name,
        if (avatarPresetId != null) 'avatarPresetId': avatarPresetId,
        if (avatarPhotoBase64 != null) 'avatarPhotoBase64': avatarPhotoBase64,
        'email': email,
        'city': city,
        if (birthDate != null)
          'birthDate': birthDate!.toIso8601String(),
        'about': about,
        if (specialization.isNotEmpty) 'specialization': specialization,
        if (experienceYears != null) 'experienceYears': experienceYears,
        if (education.isNotEmpty) 'education': education,
        if (certificates.isNotEmpty) 'certificates': certificates,
        if (telegram.isNotEmpty) 'telegram': telegram,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawDate = json['birthDate']?.toString();
    return UserProfile(
      displayName: (json['displayName'] ?? '').toString(),
      avatarKind: _avatarKindFromName(json['avatarKind']?.toString()),
      avatarPresetId: (json['avatarPresetId'] as num?)?.toInt(),
      avatarPhotoBase64: json['avatarPhotoBase64']?.toString(),
      email: (json['email'] ?? '').toString(),
      city: (json['city'] ?? '').toString(),
      birthDate:
          (rawDate == null || rawDate.isEmpty) ? null : DateTime.tryParse(rawDate),
      about: (json['about'] ?? '').toString(),
      specialization: (json['specialization'] ?? '').toString(),
      experienceYears: (json['experienceYears'] as num?)?.toInt(),
      education: (json['education'] ?? '').toString(),
      certificates: (json['certificates'] ?? '').toString(),
      telegram: (json['telegram'] ?? '').toString(),
    );
  }

  String encode() => jsonEncode(toJson());

  static UserProfile decode(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return UserProfile.fromJson(map);
    } catch (_) {
      // Повреждённое значение — возвращаем пустой профиль, не роняем приложение.
    }
    return UserProfile.empty;
  }
}
