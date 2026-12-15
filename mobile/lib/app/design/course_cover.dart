import 'package:flutter/material.dart';

import '../theme.dart';

/// Пути к фотографиям-обложкам (`assets/images/`, лицензии — `LICENSES.md`).
class CoverAssets {
  CoverAssets._();

  static const String webDev = 'assets/images/cover_web_dev.jpg';
  static const String python = 'assets/images/course_python.jpg';
  static const String math = 'assets/images/course_math.jpg';
  static const String english = 'assets/images/course_english.jpg';
  static const String design = 'assets/images/cover_design.jpg';
  static const String science = 'assets/images/cover_science_lab.jpg';
  static const String nature = 'assets/images/cover_nature.jpg';
  static const String artKids = 'assets/images/cover_art_kids.jpg';
  static const String chess = 'assets/images/cover_chess_board.jpg';
  static const String library = 'assets/images/cover_library_shelf.jpg';
  static const String codeLaptop = 'assets/images/cover_code_laptop.jpg';
  static const String books = 'assets/images/cover_books_stack.jpg';
  static const String classroom = 'assets/images/cover_classroom.jpg';
}

bool _hasAny(String text, List<String> needles) =>
    needles.any((n) => text.contains(n));

/// Подбирает фото-обложку по предмету или названию курса/группы.
///
/// Порядок проверок важен: «Web Frontend» должен получить веб-обложку раньше,
/// чем общую «программирование». Незнакомое название — фото класса.
String coverAssetFor(String subjectOrTitle) {
  final t = subjectOrTitle.toLowerCase();
  if (_hasAny(t, ['web', 'веб', 'html', 'css', 'frontend', 'javascript'])) {
    return CoverAssets.webDev;
  }
  if (_hasAny(t, ['python', 'питон', 'программир', 'coding'])) {
    return CoverAssets.python;
  }
  if (_hasAny(t, ['информат', 'scratch', 'arduino', 'робот'])) {
    return CoverAssets.codeLaptop;
  }
  if (_hasAny(t, ['матем', 'алгебр', 'геометр', 'math', 'нцт'])) {
    return CoverAssets.math;
  }
  if (_hasAny(t, ['english', 'англ', 'ielts', 'лингв', 'язык', 'забон'])) {
    return CoverAssets.english;
  }
  if (_hasAny(t, ['дизайн', 'design', 'рисован'])) return CoverAssets.design;
  if (_hasAny(t, ['физик', 'хим', 'science', 'physics', 'chemistry'])) {
    return CoverAssets.science;
  }
  if (_hasAny(t, ['биолог', 'природ', 'nature', 'biology'])) {
    return CoverAssets.nature;
  }
  if (_hasAny(t, ['творч', 'art', 'лепк', 'ҳунар'])) return CoverAssets.artKids;
  if (_hasAny(t, ['шахмат', 'chess'])) return CoverAssets.chess;
  if (_hasAny(t, ['русск', 'литер', 'чтени'])) return CoverAssets.library;
  if (_hasAny(t, ['подгот', 'экзам', 'abiturient'])) return CoverAssets.books;
  return CoverAssets.classroom;
}

/// Фото-обложка курса или группы: квадрат (или баннер) со скруглением.
///
/// Фото берётся по [subject] (см. [coverAssetFor]) или задаётся явно через
/// [asset]. Если файл не загрузился, рисуется градиент с иконкой, чтобы
/// карточка не оставалась пустой. [semanticLabel] читает скринридер; без него
/// обложка декоративна и скрыта от доступности.
class CourseCover extends StatelessWidget {
  const CourseCover({
    super.key,
    this.subject = '',
    this.asset,
    this.size = 64,
    this.width,
    this.height,
    this.radius = 16,
    this.semanticLabel,
  });

  /// Предмет, курс или название группы: по нему подбирается фото.
  final String subject;

  /// Явный путь к ассету (приоритетнее [subject]).
  final String? asset;

  /// Сторона квадрата; [width] и [height] переопределяют её для баннера.
  final double size;
  final double? width;
  final double? height;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final path = asset ?? coverAssetFor(subject);
    final w = width ?? size;
    final h = height ?? size;
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: w,
        height: h,
        child: Image.asset(
          path,
          key: const Key('courseCoverImage'),
          fit: BoxFit.cover,
          width: w,
          height: h,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => _CoverFallback(width: w, height: h),
        ),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: image);
    return Semantics(image: true, label: semanticLabel, child: image);
  }
}

/// Запасной вариант: градиент бренда и иконка книги (токены темы).
class _CoverFallback extends StatelessWidget {
  const _CoverFallback({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      key: const Key('courseCoverFallback'),
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [LiniyaColors.darkInfoBg, LiniyaColors.darkHeader]
              : const [LiniyaColors.brandDark, LiniyaColors.brandBright],
        ),
      ),
      child: Icon(
        Icons.menu_book_rounded,
        size: (width < height ? width : height) * 0.42,
        color: LiniyaColors.onScrimMint,
      ),
    );
  }
}
