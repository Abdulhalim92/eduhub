import '../../data/repositories/mock_edu_repository.dart';

/// Теги поведения для комментария к ученику (LRN-TCH-020). В данных тег
/// хранится по-русски (канонический ключ), подпись на экране локализуется
/// через `AppStrings.behaviorTagLabel`.
const List<String> kPositiveBehaviorTags = [
  'Отлично вёл себя',
  'Активен на уроке',
  'Помог группе',
  'Сдал ДЗ',
  'Отличная работа',
];

/// Замечания: при выборе в комментарии ставится сигнал центру.
const List<String> kWarningBehaviorTags = [
  'Мешал на уроке',
  'Не делал ДЗ',
  'Отвлекался (телефон)',
  'Без тетради',
  'Ушёл раньше',
];

/// Замечание ли это. Кроме набора [kWarningBehaviorTags] учитываются прежние
/// формулировки («Без тетради/материалов» и т.п.), которые уже есть в данных.
bool isWarningBehaviorTag(String tag) =>
    kWarningBehaviorTags.contains(tag) ||
    MockEduRepository.isNegativeBehaviorTag(tag);

/// Разбор строки тегов `a, b, c` в список без пустых элементов.
List<String> parseBehaviorTags(String raw) =>
    raw.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
