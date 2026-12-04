/// Членство пользователя в центре с конкретной ролью (BR-035, BR-040).
/// Соответствует MembershipDTO в backend/internal/modules/identity/dto.go.
class Membership {
  const Membership({
    required this.tenantId,
    required this.tenantName,
    required this.role,
    this.branchId,
  });

  final int tenantId;
  final String tenantName;
  final String role;
  final int? branchId;

  factory Membership.fromJson(Map<String, dynamic> json) {
    return Membership(
      tenantId: (json['tenantId'] as num).toInt(),
      tenantName: (json['tenantName'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      branchId: (json['branchId'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'tenantId': tenantId,
        'tenantName': tenantName,
        'role': role,
        if (branchId != null) 'branchId': branchId,
      };
}

/// Активный сеанс устройства для управления безопасностью аккаунта (SYS-ACC-030).
class UserDeviceSession {
  const UserDeviceSession({
    required this.id,
    required this.deviceName,
    required this.platform,
    required this.locationLabel,
    required this.lastActiveLabel,
    this.isCurrent = false,
  });

  final String id;
  final String deviceName;
  final String platform;
  final String locationLabel;
  final String lastActiveLabel;
  final bool isCurrent;
}

/// Рабочая сессия мобильного контура (MobileSession в identity/dto.go).
class MobileSession {
  const MobileSession({
    required this.accountId,
    required this.phone,
    required this.name,
    required this.tenantId,
    required this.tenantName,
    required this.role,
    this.studentId,
    this.teacherId,
    required this.token,
    required this.refreshToken,
    this.memberships = const [],
    this.mustChangePassword = false,
  });

  final int accountId;
  final String phone;
  final String name;
  final int tenantId;
  final String tenantName;
  final String role;
  final int? studentId;
  final int? teacherId;
  final String token;
  final String refreshToken;
  final List<Membership> memberships;
  final bool mustChangePassword;

  MobileSession copyWith({
    List<Membership>? memberships,
    int? teacherId,
    bool? mustChangePassword,
  }) {
    return MobileSession(
      accountId: accountId,
      phone: phone,
      name: name,
      tenantId: tenantId,
      tenantName: tenantName,
      role: role,
      studentId: studentId,
      teacherId: teacherId ?? this.teacherId,
      token: token,
      refreshToken: refreshToken,
      memberships: memberships ?? this.memberships,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
    );
  }

  factory MobileSession.fromJson(Map<String, dynamic> json) {
    return MobileSession(
      accountId: (json['accountId'] as num).toInt(),
      phone: (json['phone'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      tenantId: (json['tenantId'] as num).toInt(),
      tenantName: (json['tenantName'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      studentId: (json['studentId'] as num?)?.toInt(),
      teacherId: (json['teacherId'] as num?)?.toInt(),
      token: (json['token'] ?? '').toString(),
      refreshToken: (json['refreshToken'] ?? '').toString(),
      memberships: (json['memberships'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Membership.fromJson)
          .toList(),
      mustChangePassword: json['mustChangePassword'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'accountId': accountId,
        'phone': phone,
        'name': name,
        'tenantId': tenantId,
        'tenantName': tenantName,
        'role': role,
        if (studentId != null) 'studentId': studentId,
        if (teacherId != null) 'teacherId': teacherId,
        'token': token,
        'refreshToken': refreshToken,
        'memberships': memberships.map((m) => m.toJson()).toList(),
        'mustChangePassword': mustChangePassword,
      };
}

/// Результат проверки SMS-кода: либо сразу сессия (одно членство), либо selectToken и список членств.
class OtpVerifyResult {
  const OtpVerifyResult({
    this.session,
    this.selectToken,
    this.memberships = const [],
  });

  final MobileSession? session;
  final String? selectToken;
  final List<Membership> memberships;

  factory OtpVerifyResult.fromJson(Map<String, dynamic> json) {
    final rawSession = json['session'];
    final rawMemberships = json['memberships'];
    return OtpVerifyResult(
      session: rawSession is Map<String, dynamic>
          ? MobileSession.fromJson(rawSession)
          : null,
      selectToken: json['selectToken']?.toString(),
      memberships: rawMemberships is List
          ? rawMemberships
              .whereType<Map<String, dynamic>>()
              .map(Membership.fromJson)
              .toList()
          : const [],
    );
  }
}
