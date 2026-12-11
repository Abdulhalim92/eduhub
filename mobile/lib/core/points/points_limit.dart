/// Лимит баллов группы (LRN-TCH-040): общий бюджет задаёт администратор,
/// преподаватель тратит его по ученикам. Проверка клиента — только подсказка;
/// источник истины — сервер (`N × X <= остаток`).

/// Сколько всего нужно баллов, чтобы дать [perStudent] каждому из [students].
int batchTotal(int students, int perStudent) => students * perStudent;

/// Наибольшее число баллов на ученика при [students] получателях и остатке [remaining].
int maxPerStudent(int remaining, int students) =>
    students <= 0 || remaining <= 0 ? 0 : remaining ~/ students;

enum BatchCheck { ok, noStudents, badAmount, overLimit }

/// Проверка перед отправкой начисления группе. Порядок важен: сначала выбор,
/// затем значение, затем лимит.
BatchCheck checkBatch({
  required int students,
  required int perStudent,
  required int remaining,
}) {
  if (students <= 0) return BatchCheck.noStudents;
  if (perStudent < 1 || perStudent > 10000) return BatchCheck.badAmount;
  if (batchTotal(students, perStudent) > remaining) return BatchCheck.overLimit;
  return BatchCheck.ok;
}
