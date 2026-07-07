/// The instructor teaching a [CourseModel], as embedded in course responses.
class TeacherModel {
  const TeacherModel({required this.id, required this.name});

  final String id;
  final String name;

  factory TeacherModel.fromJson(Map<String, dynamic> json) {
    return TeacherModel(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
    );
  }
}
