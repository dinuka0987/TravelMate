class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    this.mobileNumber = '',
    this.googlePhotoUrl = '',
    this.photoPath = '',
  });
  final String name;
  final String email;
  final String mobileNumber;
  final String googlePhotoUrl;
  final String photoPath;

  factory UserProfile.fromMap(Map<String, dynamic> data) => UserProfile(
    name: data['displayName'] as String? ?? '',
    email: data['email'] as String? ?? '',
    mobileNumber: data['mobileNumber'] as String? ?? '',
    googlePhotoUrl: data['googlePhotoUrl'] as String? ?? '',
    photoPath: data['photoPath'] as String? ?? '',
  );
}
