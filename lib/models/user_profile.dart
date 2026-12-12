/// Profil publik seorang pengguna. Kredensial (salt + hash password)
/// disimpan terpisah di AuthService dan tidak pernah masuk ke model ini.
class UserProfile {
  final String username;
  final String displayName;
  final DateTime createdAt;

  const UserProfile({
    required this.username,
    required this.displayName,
    required this.createdAt,
  });

  /// Huruf pertama nama untuk avatar.
  String get initial =>
      displayName.trim().isEmpty ? '?' : displayName.trim()[0].toUpperCase();

  Map<String, dynamic> toJson() => {
    'username': username,
    'displayName': displayName,
    'createdAt': createdAt.toIso8601String(),
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      username: json['username']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
