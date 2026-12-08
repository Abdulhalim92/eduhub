import '../../data/models/material_models.dart';
import '../materials/content_logic.dart';

/// Состояние узла в пути уроков (в духе Duolingo).
enum PathNodeState {
  /// Элемент пройден/изучен/сдан.
  completed,

  /// Текущий активный шаг («Старт / Далее»), к которому ведёт основной фокус.
  current,

  /// Доступен для прохождения, но не является главным активным шагом.
  available,

  /// Заблокирован (для ученика — предыдущим шагом при `sequentialUnlock`;
  /// для преподавателя — скрыт от учеников: черновик, архив или дата в будущем).
  locked,
}

/// Узел пути уроков, соответствующий одному [ContentItem] внутри темы.
class PathNode {
  const PathNode({
    required this.item,
    required this.topicId,
    required this.topicTitle,
    required this.stepIndex,
    required this.state,
    this.progress,
    this.lockedByTitle,
  });

  final ContentItem item;
  final int topicId;
  final String topicTitle;

  /// Порядковый номер узла внутри юнита (начиная с 1).
  final int stepIndex;
  final PathNodeState state;

  /// Статистика группы по элементу (используется в контуре преподавателя).
  final ItemProgress? progress;

  /// Название предыдущего шага, который нужно завершить для разблокировки.
  final String? lockedByTitle;

  bool get isLocked => state == PathNodeState.locked;
  bool get isCompleted => state == PathNodeState.completed;
  bool get isCurrent => state == PathNodeState.current;
  bool get isInteractive => !isLocked;

  /// Базовый бонус XP за прохождение шага.
  int get xpReward => switch (item.kind) {
        ContentKind.material => 10,
        ContentKind.assignment => 20,
        ContentKind.quiz => 25,
      };
}

/// Тематический раздел (юнит) пути уроков.
class PathUnit {
  const PathUnit({
    required this.topic,
    required this.nodes,
    required this.completedCount,
    required this.totalCount,
    required this.hiddenCount,
    this.draftsCount = 0,
    this.toReviewCount = 0,
  });

  final Topic topic;
  final List<PathNode> nodes;
  final int completedCount;
  final int totalCount;

  /// Количество элементов темы, скрытых от учеников (черновики, архив, будущая дата).
  final int hiddenCount;

  /// Количество черновиков/запланированных (для преподавателя).
  final int draftsCount;

  /// Количество сдач, ожидающих проверки преподавателем.
  final int toReviewCount;

  double get progress => totalCount == 0 ? 0 : completedCount / totalCount;
  bool get isCompleted => totalCount > 0 && completedCount >= totalCount;
}

/// Агрегированная сводка по всему пути уроков (для шапки и быстрого продолжения).
class CoursePathSummary {
  const CoursePathSummary({
    required this.units,
    required this.completedNodes,
    required this.totalNodes,
    this.currentNode,
  });

  final List<PathUnit> units;
  final int completedNodes;
  final int totalNodes;
  final PathNode? currentNode;

  double get progress => totalNodes == 0 ? 0 : completedNodes / totalNodes;
  bool get isEmpty => units.every((u) => u.nodes.isEmpty);
  bool get isAllCompleted => totalNodes > 0 && completedNodes >= totalNodes;

  PathUnit? get currentUnit {
    final cur = currentNode;
    if (cur == null) return units.isEmpty ? null : units.first;
    for (final u in units) {
      if (u.topic.id == cur.topicId) return u;
    }
    return units.isEmpty ? null : units.first;
  }
}

/// Чистая бизнес-логика построения пути уроков поверх [Topic] и [studentView].
class LessonPathEngine {
  LessonPathEngine._();

  /// Строит путь уроков для ученика:
  /// - учитывает публикацию и `openAt` через [studentView];
  /// - соблюдает линейную блокировку при [Topic.sequentialUnlock];
  /// - выделяет ровно один главный узел [PathNodeState.current] — первый
  ///   открытый незавершённый шаг, чтобы вести ученика вперёд как в Duolingo.
  static CoursePathSummary buildStudentPath({
    required List<Topic> topics,
    required Set<int> completedItemIds,
    required DateTime now,
  }) {
    final sortedTopics = [...topics]..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });

    final units = <PathUnit>[];
    var totalNodes = 0;
    var completedNodes = 0;
    PathNode? firstCurrent;
    var currentAssigned = false;

    for (final topic in sortedTopics) {
      final view = studentView(topic, now, submittedIds: completedItemIds);
      final hiddenCount = topic.items.length - view.length;
      if (view.isEmpty) continue;

      final nodes = <PathNode>[];
      var unitDone = 0;
      String? blockerTitle;

      for (var i = 0; i < view.length; i++) {
        final entry = view[i];
        final isDone = !entry.locked && completedItemIds.contains(entry.item.id);

        late final PathNodeState state;
        if (entry.locked) {
          state = PathNodeState.locked;
        } else if (isDone) {
          state = PathNodeState.completed;
          unitDone++;
        } else if (!currentAssigned) {
          state = PathNodeState.current;
          currentAssigned = true;
        } else {
          state = PathNodeState.available;
        }

        if (!isDone && blockerTitle == null && !entry.locked) {
          blockerTitle = entry.item.title;
        }

        final node = PathNode(
          item: entry.item,
          topicId: topic.id,
          topicTitle: topic.title,
          stepIndex: i + 1,
          state: state,
          lockedByTitle: entry.locked ? blockerTitle : null,
        );
        if (state == PathNodeState.current) {
          firstCurrent = node;
        }
        nodes.add(node);
      }

      totalNodes += nodes.length;
      completedNodes += unitDone;
      units.add(
        PathUnit(
          topic: topic,
          nodes: nodes,
          completedCount: unitDone,
          totalCount: nodes.length,
          hiddenCount: hiddenCount < 0 ? 0 : hiddenCount,
        ),
      );
    }

    return CoursePathSummary(
      units: units,
      completedNodes: completedNodes,
      totalNodes: totalNodes,
      currentNode: firstCurrent,
    );
  }

  /// Строит карту пути уроков для преподавателя по выбранной группе:
  /// включает все элементы (даже черновики/архив) с агрегированной статистикой группы.
  static CoursePathSummary buildTeacherPath({
    required List<Topic> topics,
    required Map<int, ItemProgress> progressByItemId,
    required DateTime now,
  }) {
    final sortedTopics = [...topics]..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });

    final units = <PathUnit>[];
    var totalNodes = 0;
    var completedNodes = 0;
    PathNode? firstFocus;

    for (final topic in sortedTopics) {
      final items = [...topic.items]..sort((a, b) {
          final byOrder = a.order.compareTo(b.order);
          return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
        });

      final nodes = <PathNode>[];
      var unitDone = 0;
      var drafts = 0;
      var toReview = 0;

      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final visible = isVisibleToStudents(item, now);
        final progress = progressByItemId[item.id];
        if (!visible) drafts++;
        if (progress != null && progress.toReview > 0) {
          toReview += progress.toReview;
        }

        final groupDone = visible &&
            progress != null &&
            progress.total > 0 &&
            (item.kind == ContentKind.material
                ? progress.opened >= progress.total
                : progress.submitted >= progress.total);

        late final PathNodeState state;
        if (!visible) {
          state = PathNodeState.locked;
        } else if (groupDone) {
          state = PathNodeState.completed;
          unitDone++;
        } else if (progress != null && progress.toReview > 0) {
          state = PathNodeState.current;
        } else {
          state = PathNodeState.available;
        }

        final node = PathNode(
          item: item,
          topicId: topic.id,
          topicTitle: topic.title,
          stepIndex: i + 1,
          state: state,
          progress: progress,
        );
        if (firstFocus == null && state == PathNodeState.current) {
          firstFocus = node;
        }
        nodes.add(node);
      }

      totalNodes += nodes.length;
      completedNodes += unitDone;
      units.add(
        PathUnit(
          topic: topic,
          nodes: nodes,
          completedCount: unitDone,
          totalCount: nodes.length,
          hiddenCount: drafts,
          draftsCount: drafts,
          toReviewCount: toReview,
        ),
      );
    }

    return CoursePathSummary(
      units: units,
      completedNodes: completedNodes,
      totalNodes: totalNodes,
      currentNode: firstFocus,
    );
  }
}
