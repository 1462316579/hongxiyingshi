import 'json_utils.dart';

/// 登录用户。
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    this.nickname = '',
    this.avatar = '',
    this.qq = '',
    this.email = '',
    this.phone = '',
    this.gender = '',
    this.birthday = '',
    this.points = 0,
    this.groupId = 0,
    this.endTime = 0,
  });

  final int id;
  final String username;
  final String nickname;
  final String avatar;
  final String qq;
  final String email;
  final String phone;
  final String gender;
  final String birthday;
  final int points;
  final int groupId;
  final int endTime;

  String get displayName {
    if (nickname.trim().isNotEmpty) return nickname.trim();
    if (username.trim().isNotEmpty) return username.trim();
    return '用户$id';
  }

  bool get isVip =>
      groupId > 1 || endTime > DateTime.now().millisecondsSinceEpoch ~/ 1000;

  String get groupLabel {
    if (isVip) return 'VIP 会员';
    return '普通用户';
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: asInt(json['user_id'] ?? json['userId'] ?? json['id']),
      username: asString(json['username'] ?? json['user_name']),
      nickname: asString(json['nickname'] ?? json['user_nick_name']),
      avatar: asString(
        json['avatar'] ?? json['user_portrait'] ?? json['portrait'],
      ),
      qq: asString(json['qq'] ?? json['user_qq']),
      email: asString(json['email'] ?? json['user_email']),
      phone: asString(json['phone'] ?? json['user_phone']),
      gender: asString(
        json['gender'] ?? json['user_gender'] ?? json['user_sex'],
      ),
      birthday: asString(json['birthday'] ?? json['user_birthday']),
      points: asInt(json['user_points'] ?? json['points']),
      groupId: asInt(json['group_id'] ?? json['groupId']),
      endTime: asInt(json['user_end_time'] ?? json['endTime']),
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': id,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
    'qq': qq,
    'email': email,
    'phone': phone,
    'gender': gender,
    'birthday': birthday,
    'user_points': points,
    'group_id': groupId,
    'user_end_time': endTime,
  };

  AppUser copyWith({
    String? nickname,
    String? avatar,
    String? qq,
    String? email,
    String? phone,
    String? gender,
    String? birthday,
    int? points,
    int? groupId,
    int? endTime,
  }) {
    return AppUser(
      id: id,
      username: username,
      nickname: nickname ?? this.nickname,
      avatar: avatar ?? this.avatar,
      qq: qq ?? this.qq,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      gender: gender ?? this.gender,
      birthday: birthday ?? this.birthday,
      points: points ?? this.points,
      groupId: groupId ?? this.groupId,
      endTime: endTime ?? this.endTime,
    );
  }
}
