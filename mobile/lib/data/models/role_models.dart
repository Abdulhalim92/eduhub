import 'billing_models.dart';

/// Значение процента, когда сервер не отдаёт показатель (UI показывает «—»).
const int kUnknownPct = -1;

/// Подпись процента с учётом неизвестного значения.
String pctLabel(int value) => value < 0 ? '—' : '$value%';

/// Модель уведомления для всех ролей (SYS-NTF-010) с поддержкой deep-link навигации.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind, // shift | lesson | salary | points | payment | test | nps | lead | invite | homework
    required this.createdAt,
    this.read = false,
    this.targetKind, // lesson | group | review_queue | homework | salary | schedule | invitation
    this.targetId,
    this.targetDate,
    this.centerId,
  });

  final int id;
  final String title;
  final String body;
  final String kind;
  final DateTime createdAt;
  final bool read;

  /// Тип целевого экрана для перехода по нажатию на уведомление.
  final String? targetKind;

  /// Идентификатор целевой сущности (lessonId, groupId, invitationId и т.д.).
  final int? targetId;

  /// Дата целевого занятия (YYYY-MM-DD), если переход ведёт к слоту расписания.
  final String? targetDate;

  /// Учебный центр, к которому относится уведомление.
  final int? centerId;

  bool get hasTarget => targetKind != null && targetKind!.isNotEmpty;

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      id: id,
      title: title,
      body: body,
      kind: kind,
      createdAt: createdAt,
      read: read ?? this.read,
      targetKind: targetKind,
      targetId: targetId,
      targetDate: targetDate,
      centerId: centerId,
    );
  }
}

/// Запись об оценке ученика в дневнике.
class StudentGradeItem {
  const StudentGradeItem({
    required this.subject,
    required this.topic,
    required this.dateLabel,
    required this.grade,
    required this.maxGrade,
    this.tag = '',
    this.gradeKind = 'lesson', // lesson | homework | exam
    this.comment = '',
  });

  final String subject;
  final String topic;
  final String dateLabel;
  final int grade;
  final int maxGrade;
  final String tag;
  final String gradeKind;
  final String comment;
}

/// Занятие в недельном расписании ученика / ребёнка (LRN-PRN-020, LRN-PRN-030).
class ScheduleEventItem {
  const ScheduleEventItem({
    required this.id,
    required this.dateLabel,
    required this.weekdayShort,
    required this.timeRange,
    required this.subject,
    required this.groupName,
    required this.branchName,
    required this.teacherName,
    required this.room,
    this.topic = '',
    this.homework = '',
    this.status = 'planned', // planned | conducted | absent_notified
    this.isToday = false,
  });

  final int id;
  final String dateLabel;
  final String weekdayShort;
  final String timeRange;
  final String subject;
  final String groupName;
  final String branchName;
  final String teacherName;
  final String room;
  final String topic;
  final String homework;
  final String status;
  final bool isToday;

  ScheduleEventItem copyWith({String? status}) {
    return ScheduleEventItem(
      id: id,
      dateLabel: dateLabel,
      weekdayShort: weekdayShort,
      timeRange: timeRange,
      subject: subject,
      groupName: groupName,
      branchName: branchName,
      teacherName: teacherName,
      room: room,
      topic: topic,
      homework: homework,
      status: status ?? this.status,
      isToday: isToday,
    );
  }
}

/// Запись истории бонусных баллов / монет ученика (CTR-FIN-030).
class PointHistoryItem {
  const PointHistoryItem({
    required this.id,
    required this.title,
    required this.reason,
    required this.delta, // > 0 начисление, < 0 списание
    required this.dateLabel,
    this.expiresLabel,
  });

  final int id;
  final String title;
  final String reason;
  final int delta;
  final String dateLabel;
  final String? expiresLabel;
}

/// Товар / привилегия в витрине наград центра (геймификация, LRN-PRN-030).
class RewardItem {
  const RewardItem({
    required this.id,
    required this.title,
    required this.description,
    required this.costCoins,
    required this.category, // merch | discount | privilege | book
    required this.stock,
    this.redeemed = false,
  });

  final int id;
  final String title;
  final String description;
  final int costCoins;
  final String category;
  final int stock;
  final bool redeemed;

  RewardItem copyWith({int? stock, bool? redeemed}) {
    return RewardItem(
      id: id,
      title: title,
      description: description,
      costCoins: costCoins,
      category: category,
      stock: stock ?? this.stock,
      redeemed: redeemed ?? this.redeemed,
    );
  }
}

/// Бейдж достижения ученика (геймификация уровня Duolingo/Omuz).
class AchievementBadge {
  const AchievementBadge({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.iconName,
    required this.unlocked,
    required this.progress,
  });

  final String id;
  final String title;
  final String subtitle;
  final String iconName;
  final bool unlocked;
  final double progress; // 0..1
}

/// Событие посещаемости для ленты родителя (LRN-PRN-020).
class AttendanceRecordItem {
  const AttendanceRecordItem({
    required this.id,
    required this.childId,
    required this.dateLabel,
    required this.timeLabel,
    required this.subject,
    required this.status, // present | late | absent | excused
    this.lateMin = 0,
    this.grade,
    this.maxGrade = 5,
    this.tag = '',
    this.hwStatus = 'none',
    this.comment = '',
    this.hasNegativeBehavior = false,
  });

  final int id;
  final int childId;
  final String dateLabel;
  final String timeLabel;
  final String subject;
  final String status;
  final int lateMin;
  final int? grade;
  final int maxGrade;
  final String tag;
  final String hwStatus;
  final String comment;
  final bool hasNegativeBehavior;
}

/// Сводка кабинета ученика (LRN-PRN-030, BR-036).
class StudentDashboard {
  const StudentDashboard({
    required this.studentName,
    required this.groupName,
    required this.courseName,
    required this.branchName,
    required this.coins,
    required this.streakDays,
    required this.attendancePct,
    required this.nextLessonTime,
    required this.recentGrades,
    this.xp = 420,
    this.level = 4,
    this.levelTitle = 'Исследователь',
    this.age = 15,
    this.monthlyDebtDirams = 0,
  });

  final String studentName;
  final String groupName;
  final String courseName;
  final String branchName;
  final int coins;
  final int streakDays;
  final int attendancePct;
  final String nextLessonTime;
  final List<StudentGradeItem> recentGrades;
  final int xp;
  final int level;
  final String levelTitle;
  final int age;
  final int monthlyDebtDirams;

  StudentDashboard copyWith({int? coins, int? xp, String? studentName}) {
    return StudentDashboard(
      studentName: studentName ?? this.studentName,
      groupName: groupName,
      courseName: courseName,
      branchName: branchName,
      coins: coins ?? this.coins,
      streakDays: streakDays,
      attendancePct: attendancePct,
      nextLessonTime: nextLessonTime,
      recentGrades: recentGrades,
      xp: xp ?? this.xp,
      level: level,
      levelTitle: levelTitle,
      age: age,
      monthlyDebtDirams: monthlyDebtDirams,
    );
  }
}

/// Сводка по ребёнку в кабинете родителя (LRN-PRN-010, LRN-PRN-020).
class ParentChildSummary {
  const ParentChildSummary({
    required this.id,
    required this.name,
    required this.groupName,
    required this.branchName,
    required this.coins,
    required this.attendancePct,
    required this.lessonsLeft,
    required this.lastStatus,
    required this.recentGrades,
    this.age = 12,
    this.isShadowProfile = false,
  });

  final int id;
  final String name;
  final String groupName;
  final String branchName;
  final int coins;
  final int attendancePct;
  final int lessonsLeft;
  final String lastStatus;
  final List<StudentGradeItem> recentGrades;
  final int age;
  final bool isShadowProfile;
}

/// Способ фиксации оплаты через центр (BR-026).
enum ParentPaymentMethod {
  centerCash('center_cash'),
  bankTransfer('bank_transfer'),
  acquiringCard('acquiring_card');

  const ParentPaymentMethod(this.apiValue);
  final String apiValue;
}

/// Счёт за месяц в прежнем виде (деньги в целых дирамах, BR-027). Экраны используют
/// [MonthlyCharge]; этот тип остаётся для `payParentInvoice` и совместимости.
class ParentInvoice {
  const ParentInvoice({
    required this.id,
    required this.childName,
    required this.title,
    required this.amountDirams,
    required this.dueDate,
    required this.paid,
    this.paidAt,
    this.childId = 101,
    this.overdue = false,
    this.pointsUsed = 0,
    this.paymentMethod,
  });

  final int id;
  final String childName;
  final String title;
  final int amountDirams;
  final String dueDate;
  final bool paid;
  final DateTime? paidAt;
  final int childId;
  final bool overdue;
  final int pointsUsed;
  final String? paymentMethod;

  ParentInvoice copyWith({
    bool? paid,
    DateTime? paidAt,
    int? pointsUsed,
    String? paymentMethod,
  }) {
    return ParentInvoice(
      id: id,
      childName: childName,
      title: title,
      amountDirams: amountDirams,
      dueDate: dueDate,
      paid: paid ?? this.paid,
      paidAt: paidAt ?? this.paidAt,
      childId: childId,
      overdue: overdue,
      pointsUsed: pointsUsed ?? this.pointsUsed,
      paymentMethod: paymentMethod ?? this.paymentMethod,
    );
  }
}

/// Электронная квитанция об оплате (SYS-DOC-010, BR-026, Q-026): не фискальный документ.
///
/// [originalAmountDirams] — сумма платежа (деньги и баллы), [pointsDiscountDirams] — часть
/// баллами (отдельной строкой), [paidAmountDirams] — деньги. Поля ниже `qrCodeToken`
/// заполняются только для квитанций, созданных приёмом оплаты; у старых они пустые.
class PaymentReceipt {
  const PaymentReceipt({
    required this.id,
    required this.receiptNumber,
    required this.centerName,
    required this.childName,
    required this.title,
    required this.originalAmountDirams,
    required this.pointsDiscountDirams,
    required this.paidAmountDirams,
    required this.methodLabel,
    required this.paidAt,
    this.qrCodeToken = '',
    this.status = PaymentStatus.reconciled,
    this.method,
    this.groupName = '',
    this.period = '',
    this.cashierName = '',
    this.shiftLabel = '',
    this.paymentId,
  });

  final int id;
  final String receiptNumber;
  final String centerName;
  final String childName;
  final String title;
  final int originalAmountDirams;
  final int pointsDiscountDirams;
  final int paidAmountDirams;
  final String methodLabel;
  final DateTime paidAt;
  final String qrCodeToken;

  /// «Принят» / «Сверен» / «Сторнирован» (CTR-FIN-020, BR-031).
  final PaymentStatus status;
  final PayMethod? method;
  final String groupName;
  final String period;

  /// Для наличных: кассир и смена, принявшие деньги.
  final String cashierName;
  final String shiftLabel;
  final int? paymentId;

  /// Код проверки на квитанции: стабильный и без персональных данных.
  String get referenceCode =>
      qrCodeToken.isNotEmpty ? qrCodeToken : 'LINIYA-$receiptNumber';

  PaymentReceipt copyWith({PaymentStatus? status}) => PaymentReceipt(
        id: id,
        receiptNumber: receiptNumber,
        centerName: centerName,
        childName: childName,
        title: title,
        originalAmountDirams: originalAmountDirams,
        pointsDiscountDirams: pointsDiscountDirams,
        paidAmountDirams: paidAmountDirams,
        methodLabel: methodLabel,
        paidAt: paidAt,
        qrCodeToken: qrCodeToken,
        status: status ?? this.status,
        method: method,
        groupName: groupName,
        period: period,
        cashierName: cashierName,
        shiftLabel: shiftLabel,
        paymentId: paymentId,
      );
}

/// Ожидающий оценки качества урок (NPS, LRN-PRN-040).
class LessonNpsPending {
  const LessonNpsPending({
    required this.id,
    required this.lessonTitle,
    required this.teacherName,
    required this.centerName,
    required this.dateLabel,
    this.isTrial = false,
  });

  final int id;
  final String lessonTitle;
  final String teacherName;
  final String centerName;
  final String dateLabel;
  final bool isTrial;
}

/// Карточка проверенного модерацией филиала для каталога на карте (LRN-CAT-010, BR-017).
class CatalogBranch {
  const CatalogBranch({
    required this.id,
    required this.centerName,
    required this.branchName,
    required this.address,
    required this.district,
    required this.lat,
    required this.lng,
    required this.directions,
    required this.ageMin,
    required this.ageMax,
    required this.minPriceDirams,
    required this.rating,
    required this.reviewsCount,
    required this.scheduleSummary,
    required this.description,
    this.mapX = 0.5,
    this.mapY = 0.5,
    this.verified = true,
    this.offersTrial = true,
    this.nextIntakeDate,
  });

  final int id;
  final String centerName;
  final String branchName;
  final String address;
  final String district;
  final double lat;
  final double lng;
  final List<String> directions;
  final int ageMin;
  final int ageMax;
  final int minPriceDirams;
  final double rating;
  final int reviewsCount;
  final String scheduleSummary;
  final String description;
  final double mapX; // нормализованная координата на стилизованной карте 0..1
  final double mapY;
  final bool verified;

  /// Центр предлагает пробный урок. Если false — запись на пробный скрыта.
  final bool offersTrial;

  /// Ближайшая дата набора/старта занятий; null — набор открыт постоянно.
  final DateTime? nextIntakeDate;
}

/// Заявка на пробный урок из каталога центров (LRN-CAT-010, CTR-CRM-010).
class TrialLead {
  const TrialLead({
    required this.id,
    required this.branchId,
    required this.centerName,
    required this.branchName,
    required this.childName,
    required this.childAge,
    required this.direction,
    required this.preferredTime,
    required this.phone,
    required this.status, // new | contacted | scheduled
    required this.createdAt,
  });

  final int id;
  final int branchId;
  final String centerName;
  final String branchName;
  final String childName;
  final int childAge;
  final String direction;
  final String preferredTime;
  final String phone;
  final String status;
  final DateTime createdAt;

  TrialLead copyWith({String? status}) => TrialLead(
        id: id,
        branchId: branchId,
        centerName: centerName,
        branchName: branchName,
        childName: childName,
        childAge: childAge,
        direction: direction,
        preferredTime: preferredTime,
        phone: phone,
        status: status ?? this.status,
        createdAt: createdAt,
      );
}

/// Публикация в ленте урока / группы (Class Story в стиле ClassDojo, без ЛС с учителем).
class ClassStoryPost {
  const ClassStoryPost({
    required this.id,
    required this.groupId,
    required this.groupName,
    this.lessonId,
    required this.authorName,
    required this.title,
    required this.body,
    this.attachmentLabel = '',
    this.materialId,
    this.reactionsCount = 0,
    this.likedByMe = false,
    required this.createdAt,
  });

  final int id;
  final int groupId;
  final String groupName;
  final int? lessonId;
  final String authorName;
  final String title;
  final String body;
  final String attachmentLabel;
  final int? materialId;
  final int reactionsCount;
  final bool likedByMe;
  final DateTime createdAt;

  ClassStoryPost copyWith({int? reactionsCount, bool? likedByMe}) {
    return ClassStoryPost(
      id: id,
      groupId: groupId,
      groupName: groupName,
      lessonId: lessonId,
      authorName: authorName,
      title: title,
      body: body,
      attachmentLabel: attachmentLabel,
      materialId: materialId,
      reactionsCount: reactionsCount ?? this.reactionsCount,
      likedByMe: likedByMe ?? this.likedByMe,
      createdAt: createdAt,
    );
  }
}

/// Двустороннее домашнее задание (сдача учеником/родителем -> проверка преподавателем).
class HomeworkItem {
  const HomeworkItem({
    required this.id,
    required this.groupId,
    required this.lessonId,
    required this.subject,
    required this.groupName,
    required this.topic,
    required this.description,
    required this.dueLabel,
    required this.studentId,
    required this.studentName,
    required this.status, // assigned | submitted | graded | needs_revision
    this.answerText = '',
    this.attachmentLabel = '',
    this.grade,
    this.maxGrade = 5,
    this.teacherFeedback = '',
    this.submittedAt,
  });

  final int id;
  final int groupId;
  final int lessonId;
  final String subject;
  final String groupName;
  final String topic;
  final String description;
  final String dueLabel;
  final int studentId;
  final String studentName;
  final String status;
  final String answerText;
  final String attachmentLabel;
  final int? grade;
  final int maxGrade;
  final String teacherFeedback;
  final DateTime? submittedAt;

  HomeworkItem copyWith({
    String? status,
    String? answerText,
    String? attachmentLabel,
    int? grade,
    String? teacherFeedback,
    DateTime? submittedAt,
  }) {
    return HomeworkItem(
      id: id,
      groupId: groupId,
      lessonId: lessonId,
      subject: subject,
      groupName: groupName,
      topic: topic,
      description: description,
      dueLabel: dueLabel,
      studentId: studentId,
      studentName: studentName,
      status: status ?? this.status,
      answerText: answerText ?? this.answerText,
      attachmentLabel: attachmentLabel ?? this.attachmentLabel,
      grade: grade ?? this.grade,
      maxGrade: maxGrade,
      teacherFeedback: teacherFeedback ?? this.teacherFeedback,
      submittedAt: submittedAt ?? this.submittedAt,
    );
  }
}

/// Тревожный сигнал для администратора / владельца центра (пропуск, опоздание, дисциплина, ДЗ, низкий NPS).
class CenterIncident {
  const CenterIncident({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.groupName,
    required this.branchName,
    required this.teacherName,
    required this.kind, // absent | late | behavior | homework | nps
    required this.severity, // high | medium
    required this.title,
    required this.details,
    required this.createdAt,
    this.resolved = false,
    this.resolutionNote = '',
  });

  final int id;
  final int studentId;
  final String studentName;
  final String groupName;
  final String branchName;
  final String teacherName;
  final String kind;
  final String severity;
  final String title;
  final String details;
  final DateTime createdAt;
  final bool resolved;
  final String resolutionNote;

  CenterIncident copyWith({bool? resolved, String? resolutionNote}) {
    return CenterIncident(
      id: id,
      studentId: studentId,
      studentName: studentName,
      groupName: groupName,
      branchName: branchName,
      teacherName: teacherName,
      kind: kind,
      severity: severity,
      title: title,
      details: details,
      createdAt: createdAt,
      resolved: resolved ?? this.resolved,
      resolutionNote: resolutionNote ?? this.resolutionNote,
    );
  }
}

/// Краткая карточка группы или ближайшего урока на дашборде центра (CTR-DSH-010).
class CenterGroupHealth {
  const CenterGroupHealth({
    required this.groupId,
    required this.groupName,
    required this.courseName,
    required this.branchName,
    required this.teacherName,
    required this.membersCount,
    required this.capacity,
    required this.nextLessonLabel,
  });

  final int groupId;
  final String groupName;
  final String courseName;
  final String branchName;
  final String teacherName;
  final int membersCount;
  final int capacity;
  final String nextLessonLabel;
}

/// Лёгкий мобильный дашборд руководителя / администратора центра (CTR-DSH-010, NFR-CLI-010).
class CenterDashboardSummary {
  const CenterDashboardSummary({
    required this.totalStudents,
    required this.activeGroups,
    required this.lessonsToday,
    required this.attendancePct,
    required this.absentToday,
    required this.lateToday,
    required this.openIncidentsCount,
    required this.churnRiskCount,
    required this.nearestLessons,
    required this.lowOccupancyGroups,
  });

  final int totalStudents;
  final int activeGroups;
  final int lessonsToday;
  final int attendancePct;
  final int absentToday;
  final int lateToday;
  final int openIncidentsCount;
  final int churnRiskCount;
  final List<CenterGroupHealth> nearestLessons;
  final List<CenterGroupHealth> lowOccupancyGroups;
}

/// Сообщение в защищённом чате Родитель <-> Администратор центра (без контакта с учителем).
class CenterChatMessage {
  const CenterChatMessage({
    required this.id,
    required this.centerId,
    required this.parentName,
    required this.childName,
    required this.senderRole, // parent | admin
    required this.text,
    required this.createdAt,
  });

  final int id;
  final int centerId;
  final String parentName;
  final String childName;
  final String senderRole;
  final String text;
  final DateTime createdAt;
}


/// Оценка родителем учебного центра или курса ребёнка (звёзды 1–5 + отзыв).
/// Оценка однократная: на одну цель — одна оценка.
class ParentRating {
  const ParentRating({
    required this.targetKind, // center | course
    required this.targetRef,
    required this.targetLabel,
    required this.stars,
    this.comment = '',
    required this.at,
  });

  final String targetKind;

  /// Ключ цели: для центра — id центра, для курса — группа/курс ребёнка.
  final String targetRef;

  /// Человекочитаемое название цели (центр или курс).
  final String targetLabel;

  final int stars;
  final String comment;
  final DateTime at;

  factory ParentRating.fromJson(Map<String, dynamic> json) => ParentRating(
        targetKind: (json['targetKind'] ?? 'center').toString(),
        targetRef: (json['targetRef'] ?? '').toString(),
        targetLabel: (json['targetLabel'] ?? '').toString(),
        stars: (json['stars'] as num? ?? 0).toInt(),
        comment: (json['comment'] ?? '').toString(),
        at: DateTime.parse(json['at'].toString()),
      );
}

/// Строка списка учеников центра для администратора (обзор, без ЛС/долгов тут).
class CenterStudentRow {
  const CenterStudentRow({
    required this.id,
    required this.name,
    required this.groupName,
    required this.branchName,
    required this.attendancePct,
    required this.lastStatus, // present | late | absent | excused
  });

  final int id;
  final String name;
  final String groupName;
  final String branchName;
  final int attendancePct;
  final String lastStatus;
}

/// Преподаватель центра в списке штата (просмотр для админа).
class CenterStaffRow {
  const CenterStaffRow({
    required this.id,
    required this.name,
    required this.groupsCount,
    required this.subjects,
    required this.branchName,
  });

  final int id;
  final String name;
  final int groupsCount;
  final String subjects; // перечень курсов/предметов
  final String branchName;
}

/// Один отзыв в сводке NPS центра.
class CenterNpsComment {
  const CenterNpsComment({
    required this.stars,
    required this.comment,
    required this.kind, // lesson | monthly | trial | ...
    required this.at,
  });

  final int stars;
  final String comment;
  final String kind;
  final DateTime at;
}

/// Сводка NPS центра для админа: средняя оценка, распределение по звёздам и отзывы.
class CenterNpsSummary {
  const CenterNpsSummary({
    required this.average,
    required this.total,
    required this.distribution, // 5 значений: доля/счёт для 1..5 звёзд
    required this.comments,
  });

  final double average;
  final int total;
  final List<int> distribution;
  final List<CenterNpsComment> comments;
}

/// Строка начислений/долгов ученика для админа (обзор задолженности центра).
class CenterChargeRow {
  const CenterChargeRow({
    required this.id,
    required this.childName,
    required this.groupName,
    required this.period,
    required this.amountDirams,
    required this.paid,
  });

  final int id;
  final String childName;
  final String groupName;
  final String period;
  final int amountDirams;
  final bool paid;
}
