class Profile {
  const Profile({
    required this.id,
    this.username,
    this.displayName,
    this.ageRange,
    this.gender,
    this.cityId,
    this.areaId,
    required this.hunterLevel,
    required this.overallRank,
    required this.signupNumber,
    this.awakened = false,
  });

  final String id;
  final String? username;
  final String? displayName;
  final String? ageRange;
  final String? gender;
  final int? cityId;
  final int? areaId;
  final int hunterLevel;
  final String overallRank;
  final int signupNumber;
  final bool awakened;

  /// Profile setup is done once these are filled in.
  bool get isComplete =>
      username != null && displayName != null && ageRange != null && gender != null && areaId != null;

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        username: j['username'] as String?,
        displayName: j['display_name'] as String?,
        ageRange: j['age_range'] as String?,
        gender: j['gender'] as String?,
        cityId: j['city_id'] as int?,
        areaId: j['area_id'] as int?,
        hunterLevel: j['hunter_level'] as int,
        overallRank: j['overall_rank'] as String,
        signupNumber: j['signup_number'] as int,
        awakened: j['awakened_at'] != null,
      );
}

class Area {
  const Area({required this.id, required this.cityId, required this.name});
  final int id;
  final int cityId;
  final String name;

  factory Area.fromJson(Map<String, dynamic> j) =>
      Area(id: j['id'] as int, cityId: j['city_id'] as int, name: j['name'] as String);
}

const ageRanges = ['13-17', '18-24', '25-34', '35-44', '45+'];
const genders = {'male': 'Male', 'female': 'Female', 'prefer_not_to_say': 'Prefer not to say'};
