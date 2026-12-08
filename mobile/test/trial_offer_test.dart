import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

void main() {
  test('каталог: часть центров предлагает пробный, часть — нет', () async {
    final repo = MockEduRepository();
    final branches = await repo.listCatalogBranches();
    expect(branches, isNotEmpty);
    // Есть и предлагающие пробный, и не предлагающие — видимость опции имеет смысл.
    expect(branches.any((b) => b.offersTrial), isTrue);
    expect(branches.any((b) => !b.offersTrial), isTrue);
  });
}
