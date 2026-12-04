import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

void main() {
  late MockEduRepository repo;

  setUp(() {
    repo = MockEduRepository();
  });

  test('SYS-ACC-030 / BR-025: блокировка OTP после 5 неверных попыток',
      () async {
    for (var i = 0; i < 4; i++) {
      await expectLater(
        () => repo.verifyOtp(MockEduRepository.demoPhone, '0000'),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'UNAUTHENTICATED')),
      );
    }
    await expectLater(
      () => repo.verifyOtp(MockEduRepository.demoPhone, '0000'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'LOCKED')),
    );
  });

  test('BR-035: вход по OTP возвращает список ролей и открывает сессию teacher',
      () async {
    final res = await repo.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    expect(res.selectToken, isNotNull);
    expect(res.memberships.length, greaterThan(1));

    final session = await repo.selectMembership(
      selectToken: res.selectToken!,
      tenantId: 1,
      role: 'teacher',
    );
    expect(session.role, 'teacher');
    expect(session.tenantName, 'Сино Академия');
  });

  test('LRN-TCH-010: гео-чек-ин проверяет радиус 100 м от филиала', () async {
    final branches = await repo.listBranches(1, token: 't');
    final b = branches.first;

    await expectLater(
      () => repo.startShift(
        centerId: 1,
        teacherId: 1,
        branch: b.name,
        lat: b.lat + 0.004,
        lng: b.lng,
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CONFLICT')),
    );

    final shift = await repo.startShift(
      centerId: 1,
      teacherId: 1,
      branch: b.name,
      lat: b.lat + 0.0002,
      lng: b.lng,
      token: 't',
    );
    expect(shift.isActive, isTrue);
    expect(shift.geoChecked, isTrue);
  });

  test('LRN-TCH-040 / BR-011: причина < 5 символов и превышение бюджета отклоняются',
      () async {
    await expectLater(
      () => repo.grantPoints(
        centerId: 1,
        groupId: 10,
        studentId: 101,
        amount: 20,
        reason: 'ок',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    await expectLater(
      () => repo.grantPoints(
        centerId: 1,
        groupId: 10,
        studentId: 101,
        amount: 9999,
        reason: 'Отличное решение задачи',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final remaining = await repo.grantPoints(
      centerId: 1,
      groupId: 10,
      studentId: 101,
      amount: 30,
      reason: 'Активность на уроке',
      token: 't',
    );
    expect(remaining, 350);
  });

  test('LRN-TCH-020 / CTR-PAY-010: проведение урока начисляет зарплату',
      () async {
    final before = await repo.listSalaryAccruals(
      centerId: 1,
      teacherId: 1,
      token: 't',
    );
    final detail = await repo.getLesson(centerId: 1, lessonId: 200, token: 't');
    await repo.setAttendance(
      centerId: 1,
      lessonId: 200,
      entries: detail.students
          .map((s) => s.copyWith(status: AttendanceStatus.present))
          .toList(),
      token: 't',
    );
    final conducted = await repo.conductLesson(
      centerId: 1,
      lessonId: 200,
      token: 't',
    );
    expect(conducted.isConducted, isTrue);

    final after = await repo.listSalaryAccruals(
      centerId: 1,
      teacherId: 1,
      token: 't',
    );
    expect(after.length, before.length + 1);
    expect(after.first.amountDirams, 10000); // 5 учеников × 20 сомони
  });

  test('updateLessonNotes сохраняет тему и домашнее задание занятия',
      () async {
    final updated = await repo.updateLessonNotes(
      centerId: 1,
      lessonId: 200,
      topic: 'Функции и области видимости',
      homework: 'Сделать задачи 1..5',
      token: 't',
    );
    expect(updated.topic, 'Функции и области видимости');
    expect(updated.homework, 'Сделать задачи 1..5');

    final reloaded =
        await repo.getLesson(centerId: 1, lessonId: 200, token: 't');
    expect(reloaded.lesson.topic, 'Функции и области видимости');
  });

  test('listPointTransactions фиксирует аудит начисления баллов', () async {
    await repo.grantPoints(
      centerId: 1,
      groupId: 10,
      studentId: 102,
      amount: 40,
      reason: 'Помощь одногруппникам с проектом',
      token: 't',
    );
    final txs = await repo.listPointTransactions(
      centerId: 1,
      groupId: 10,
      token: 't',
    );
    expect(txs.first.studentName, 'Мадина Сафарова');
    expect(txs.first.amount, 40);
  });

  test('submitTestAttempt автопроверяет тест и начисляет монеты ученику',
      () async {
    final beforeDash = await repo.loadStudentDashboard(centerId: 3, token: 't');
    final res = await repo.submitTestAttempt(
      centerId: 3,
      testId: 1,
      answers: [1, 2],
      token: 't',
    );
    expect(res.scorePct, 100);
    expect(res.correctAnswers, 2);
    expect(res.earnedCoins, 30);

    final afterDash = await repo.loadStudentDashboard(centerId: 3, token: 't');
    expect(afterDash.coins, beforeDash.coins + 30);
  });

  test('listNotifications и контур родителя (дети и оплата счёта в дирамах)',
      () async {
    final teacherNotifs =
        await repo.listNotifications(centerId: 1, role: 'teacher', token: 't');
    final studentNotifs =
        await repo.listNotifications(centerId: 3, role: 'student', token: 't');
    expect(teacherNotifs, isNotEmpty);
    expect(studentNotifs, isNotEmpty);

    final children = await repo.listParentChildren(centerId: 2, token: 't');
    expect(children.length, 4,
        reason: 'двое базовых детей и двое из групп центра 2');

    final invoices = await repo.listParentInvoices(centerId: 2, token: 't');
    final unpaid = invoices.firstWhere((i) => !i.paid);
    final paid = await repo.payParentInvoice(
      centerId: 2,
      invoiceId: unpaid.id,
      token: 't',
    );
    expect(paid.paid, isTrue);
    expect(paid.paidAt, isNotNull);
  });

  test('LRN-CAT-010 / CTR-CRM-010: фильтрация каталога и заявка на пробный урок',
      () async {
    final all = await repo.listCatalogBranches();
    expect(all.length, greaterThanOrEqualTo(4));

    final robotics =
        await repo.listCatalogBranches(direction: 'Робототехника', childAge: 10);
    expect(robotics.length, 1);
    expect(robotics.first.centerName, 'Сино Академия');

    await expectLater(
      () => repo.submitTrialLead(
        branchId: robotics.first.id,
        childName: 'А',
        childAge: 2,
        direction: 'Робототехника',
        preferredTime: 'Утро',
        phone: '123',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final lead = await repo.submitTrialLead(
      branchId: robotics.first.id,
      childName: 'Тимур',
      childAge: 10,
      direction: 'Робототехника',
      preferredTime: 'Будни после 15:00',
      phone: '905551122',
    );
    expect(lead.phone, '+992905551122');
    expect(lead.status, 'new');

    final leads = await repo.listTrialLeads(token: 't');
    expect(leads.first.childName, 'Тимур');
  });

  test('LRN-PRN-010: shadow-профиль ребёнка и предупреждение о пропуске',
      () async {
    await expectLater(
      () => repo.addShadowChild(centerId: 2, name: 'Я', age: 25, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final child = await repo.addShadowChild(
      centerId: 2,
      name: 'Самир Рахимов',
      age: 9,
      token: 't',
    );
    expect(child.isShadowProfile, isTrue);
    expect(child.age, 9);

    await expectLater(
      () => repo.submitAbsenceNotice(
        centerId: 2,
        childId: 101,
        dateLabel: 'Сегодня',
        reason: 'ок',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    await repo.submitAbsenceNotice(
      centerId: 2,
      childId: 101,
      dateLabel: 'Сегодня',
      reason: 'Приём у стоматолога',
      token: 't',
    );
    final sched =
        await repo.listChildSchedule(centerId: 2, childId: 101, token: 't');
    expect(sched.first.status, 'absent_notified');
  });

  test('LRN-PRN-030: обмен награды в магазине ученика и проверка баланса',
      () async {
    await expectLater(
      () => repo.redeemReward(centerId: 3, rewardId: 4, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final redeemed =
        await repo.redeemReward(centerId: 3, rewardId: 1, token: 't');
    expect(redeemed.redeemed, isTrue);
    expect(redeemed.stock, 8);

    final dash = await repo.loadStudentDashboard(centerId: 3, token: 't');
    expect(dash.coins, 100); // 180 - 80

    final history =
        await repo.listStudentPointHistory(centerId: 3, token: 't');
    expect(history.first.delta, -80);
  });

  test('CTR-FIN-030 / SYS-DOC-010: оплата баллами (до 50%) и квитанция с QR',
      () async {
    final beforeReceipts =
        await repo.listParentReceipts(centerId: 2, token: 't');
    final paid = await repo.payParentInvoice(
      centerId: 2,
      invoiceId: 701, // 48000 дирам = 480 с., у Алишера 180 б.
      method: ParentPaymentMethod.bankTransfer,
      pointsToUse: 999, // должно ограничиться доступными 180 б.
      token: 't',
    );
    expect(paid.paid, isTrue);
    expect(paid.pointsUsed, 180);
    expect(paid.paymentMethod, 'bank_transfer');

    final afterReceipts =
        await repo.listParentReceipts(centerId: 2, token: 't');
    expect(afterReceipts.length, beforeReceipts.length + 1);
    final rec = afterReceipts.first;
    expect(rec.pointsDiscountDirams, 9000); // 180 * 50 дирамов
    expect(rec.paidAmountDirams, 39000); // 480 - 90 = 390 с.
    expect(rec.qrCodeToken, contains('LINIYA-REC-'));
  });

  test('LRN-PRN-040: оценка урока NPS <= 3 создаёт сигнал директору', () async {
    await expectLater(
      () => repo.submitLessonNps(
        centerId: 2,
        lessonId: 199,
        stars: 6,
        role: 'parent',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final pendingBefore =
        await repo.listPendingNps(centerId: 2, role: 'parent', token: 't');
    expect(pendingBefore, isNotEmpty);

    await repo.submitLessonNps(
      centerId: 2,
      lessonId: 199,
      stars: 2,
      comment: 'Было душно в классе',
      role: 'parent',
      token: 't',
    );

    final pendingAfter =
        await repo.listPendingNps(centerId: 2, role: 'parent', token: 't');
    expect(pendingAfter, isEmpty);

    final notifs =
        await repo.listNotifications(centerId: 2, role: 'parent', token: 't');
    expect(notifs.first.title, contains('2/5'));
  });

  test('SYS-ACC-010: смена пароля и отзыв активных сеансов', () async {
    await expectLater(
      () => repo.changePassword(
        currentPassword: 'wrong',
        newPassword: 'NewPass123',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    await repo.changePassword(
      currentPassword: 'Pass1234',
      newPassword: 'NewPass123',
      token: 't',
    );
    final session = await repo.loginWithPassword('ustod', 'NewPass123');
    expect(session.role, 'teacher');

    final beforeSessions = await repo.listActiveSessions(token: 't');
    expect(beforeSessions.length, 2);
    await repo.revokeOtherSessions(token: 't');
    final afterSessions = await repo.listActiveSessions(token: 't');
    expect(afterSessions.length, 1);
    expect(afterSessions.single.isCurrent, isTrue);
  });

  test('LRN-TCH-030: добавление текстового материала с привязкой к уроку',
      () async {
    final added = await repo.addMaterial(
      centerId: 1,
      groupId: 10,
      lessonId: 200,
      title: 'Конспект: Словари в Python',
      kind: 'text',
      urlOrSize: 'Заметка · 2 мин',
      textContent: 'dict.get(key, default) безопасно читает ключ.',
      attachmentName: 'dicts_cheatsheet.txt',
      token: 't',
    );
    expect(added.kind, 'text');
    expect(added.lessonId, 200);
    expect(added.textContent, contains('dict.get'));

    final all = await repo.listMaterials(centerId: 1, groupId: 10, token: 't');
    expect(all.any((m) => m.id == added.id && m.attachmentName == 'dicts_cheatsheet.txt'), isTrue);
  });

  test('LRN-TCH-020 + ClassDojo: отметка нарушения, опоздания и ДЗ синхронизируется родителю, ученику и центру',
      () async {
    final incBefore = await repo.listCenterIncidents(centerId: 1, token: 't');
    final detail = await repo.getLesson(centerId: 1, lessonId: 200, token: 't');

    final updatedEntries = detail.students.map((e) {
      if (e.studentId == 101) {
        return e.copyWith(
          status: AttendanceStatus.late,
          lateMin: 15,
          grade: 4,
          gradeKind: GradeKind.exam,
          hwStatus: HomeworkStatus.notDone,
          tags: 'Мешал на уроке',
          comment: 'Отвлекался на телефон',
          reportToCenter: true,
        );
      }
      return e;
    }).toList();

    await repo.setAttendance(
      centerId: 1,
      lessonId: 200,
      entries: updatedEntries,
      token: 't',
    );

    final incAfter = await repo.listCenterIncidents(centerId: 1, token: 't');
    expect(incAfter.length, greaterThan(incBefore.length));
    expect(
      incAfter.any((i) => i.studentId == 101 && i.details.contains('Мешал на уроке')),
      isTrue,
    );

    final childAtt =
        await repo.listChildAttendance(centerId: 2, childId: 101, token: 't');
    expect(childAtt.first.hasNegativeBehavior, isTrue);
    expect(childAtt.first.hwStatus, 'not_done');
    expect(childAtt.first.comment, 'Отвлекался на телефон');

    final dash = await repo.loadStudentDashboard(centerId: 3, token: 't');
    expect(
      dash.recentGrades.any((g) => g.grade == 4 && g.gradeKind == 'exam'),
      isTrue,
    );

    final parentNotifs =
        await repo.listNotifications(centerId: 2, role: 'parent', token: 't');
    expect(parentNotifs.any((n) => n.title.contains('Алишер Рахимов')), isTrue);
  });

  test('Class Story и двустороннее ДЗ: публикация, реакции, сдача и проверка',
      () async {
    final post = await repo.publishClassStory(
      centerId: 1,
      groupId: 10,
      lessonId: 200,
      title: 'Практика по кортежам',
      body: 'Все команды успешно решили задачу со звёздочкой!',
      attachmentLabel: 'tasks_tuples.pdf',
      token: 't',
    );
    expect(post.reactionsCount, 0);
    expect(post.likedByMe, isFalse);

    final liked = await repo.toggleStoryReaction(
      centerId: 1,
      storyId: post.id,
      token: 't',
    );
    expect(liked.likedByMe, isTrue);
    expect(liked.reactionsCount, 1);

    await expectLater(
      () => repo.submitHomework(
        centerId: 3,
        homeworkId: 1,
        answerText: 'ok',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final submitted = await repo.submitHomework(
      centerId: 3,
      homeworkId: 1,
      answerText: 'Решил задачи 1-3 через срезы [::-2]',
      attachmentLabel: 'Код_проекта.py',
      token: 't',
    );
    expect(submitted.status, 'submitted');

    final graded = await repo.reviewHomework(
      centerId: 1,
      homeworkId: 1,
      grade: 5,
      feedback: 'Отличный срез с отрицательным шагом!',
      token: 't',
    );
    expect(graded.status, 'graded');
    expect(graded.grade, 5);
  });

  test('CTR-DSH-010: дашборд центра, разбор инцидентов, QR чек-ин и чат с родителем',
      () async {
    final dashBefore =
        await repo.loadCenterDashboard(centerId: 1, token: 't');
    expect(dashBefore.openIncidentsCount, greaterThan(0));

    final checkInMsg = await repo.checkInStudentByQr(
      centerId: 1,
      qrToken: 'LINIYA-STU-101',
      token: 't',
    );
    expect(checkInMsg, contains('Алишер Рахимов'));

    final resolved = await repo.resolveCenterIncident(
      centerId: 1,
      incidentId: 1,
      note: 'Созвонились с мамой, предупредили',
      token: 't',
    );
    expect(resolved.resolved, isTrue);

    final msg = await repo.sendCenterChatMessage(
      centerId: 1,
      senderRole: 'parent',
      text: 'Будем сегодня ровно в 14:00',
      childName: 'Алишер Рахимов',
      token: 't',
    );
    expect(msg.senderRole, 'parent');
    final adminNotifs = await repo.listNotifications(
      centerId: 1,
      role: 'center_admin',
      token: 't',
    );
    expect(adminNotifs.first.body, contains('14:00'));
  });

  test('CTR-CRM-020: updateTrialLeadStatus переводит заявку по воронке и проверяет наличие заявки',
      () async {
    final leadsBefore = await repo.listTrialLeads(token: 't');
    expect(leadsBefore, isNotEmpty);
    final leadId = leadsBefore.first.id;

    final updated = await repo.updateTrialLeadStatus(
      centerId: 1,
      leadId: leadId,
      status: 'enrolled',
      token: 't',
    );
    expect(updated.status, 'enrolled');

    final leadsAfter = await repo.listTrialLeads(token: 't');
    expect(
      leadsAfter.firstWhere((l) => l.id == leadId).status,
      'enrolled',
    );

    await expectLater(
      () => repo.updateTrialLeadStatus(
        centerId: 1,
        leadId: 999999,
        status: 'visited',
        token: 't',
      ),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'LEAD_NOT_FOUND'),
      ),
    );
  });
}

