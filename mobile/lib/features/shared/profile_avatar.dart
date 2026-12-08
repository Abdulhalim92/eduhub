import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models/profile_models.dart';

/// Пресет аватара: цвет фона + цвет иконки + иконка.
class AvatarPreset {
  const AvatarPreset(this.background, this.foreground, this.icon);
  final Color background;
  final Color foreground;
  final IconData icon;
}

/// Набор пресетов аватара (цвета — токены темы, не литералы).
const List<AvatarPreset> kAvatarPresets = [
  AvatarPreset(LiniyaColors.brandSubtle, LiniyaColors.brandDark, Icons.person),
  AvatarPreset(LiniyaColors.accent100, LiniyaColors.accent700, Icons.school),
  AvatarPreset(LiniyaColors.success50, LiniyaColors.success700, Icons.star),
  AvatarPreset(LiniyaColors.amber50, LiniyaColors.amber700, Icons.rocket_launch),
  AvatarPreset(LiniyaColors.brandLight, LiniyaColors.brandDark, Icons.sports_esports),
  AvatarPreset(LiniyaColors.success100, LiniyaColors.success800, Icons.music_note),
  AvatarPreset(LiniyaColors.accent100, LiniyaColors.accent600, Icons.palette),
  AvatarPreset(LiniyaColors.brandSubtle, LiniyaColors.brandDark, Icons.emoji_emotions),
];

/// Декодирует base64-фото аватара в байты; `null` при пустом/битом значении.
Uint8List? decodeAvatarPhoto(String? base64Data) {
  if (base64Data == null || base64Data.isEmpty) return null;
  try {
    return base64Decode(base64Data);
  } catch (_) {
    return null;
  }
}

/// Аватар пользователя: фото, пресет или инициалы (fallback).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.profile,
    required this.fallbackName,
    this.radius = 28,
  });

  final UserProfile profile;
  final String fallbackName;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (profile.avatarKind == AvatarKind.photo) {
      final bytes = decodeAvatarPhoto(profile.avatarPhotoBase64);
      if (bytes != null) {
        return CircleAvatar(
          radius: radius,
          backgroundImage: MemoryImage(bytes),
        );
      }
    }

    if (profile.avatarKind == AvatarKind.preset &&
        profile.avatarPresetId != null &&
        profile.avatarPresetId! >= 0 &&
        profile.avatarPresetId! < kAvatarPresets.length) {
      final preset = kAvatarPresets[profile.avatarPresetId!];
      return CircleAvatar(
        radius: radius,
        backgroundColor: preset.background,
        child: Icon(preset.icon, color: preset.foreground, size: radius * 0.9),
      );
    }

    final initial = fallbackName.trim().isNotEmpty
        ? fallbackName.trim()[0].toUpperCase()
        : 'У';
    return CircleAvatar(
      radius: radius,
      backgroundColor: context.infoBg,
      child: Text(
        initial,
        style: TextStyle(
          color: context.infoFg,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.8,
        ),
      ),
    );
  }
}
