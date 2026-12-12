enum SessionType { user, guest }

/// Sesi aktif di perangkat: login sebagai pengguna, atau lanjut sebagai tamu.
class UserSession {
  /// Kunci penyimpanan untuk data milik tamu.
  static const String guestKey = 'guest';

  final SessionType type;
  final String? username; // null untuk tamu
  final DateTime startedAt;

  const UserSession._(this.type, this.username, this.startedAt);

  factory UserSession.user(String username) =>
      UserSession._(SessionType.user, username, DateTime.now());

  factory UserSession.guest() =>
      UserSession._(SessionType.guest, null, DateTime.now());

  bool get isGuest => type == SessionType.guest;

  /// Pemilik data (preferensi) untuk sesi ini.
  String get ownerKey => username ?? guestKey;

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'username': username,
    'startedAt': startedAt.toIso8601String(),
  };

  static UserSession? fromJson(Map<String, dynamic> json) {
    final startedAt =
        DateTime.tryParse(json['startedAt']?.toString() ?? '') ??
        DateTime.now();
    if (json['type'] == SessionType.guest.name) {
      return UserSession._(SessionType.guest, null, startedAt);
    }
    final username = json['username']?.toString();
    if (username == null || username.isEmpty) return null;
    return UserSession._(SessionType.user, username, startedAt);
  }
}
