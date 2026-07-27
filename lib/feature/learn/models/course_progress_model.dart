/// Course-wide completion summary — `GET /courses/:id/progress`.
class CourseProgressModel {
  const CourseProgressModel({
    this.courseId,
    this.totalModules = 0,
    this.completedModules = 0,
    this.progressPercent = 0,
  });

  final int? courseId;
  final int totalModules;
  final int completedModules;
  final num progressPercent;

  /// 0–1, for a progress bar.
  double get fraction => (progressPercent / 100).clamp(0.0, 1.0);

  factory CourseProgressModel.fromJson(Map<String, dynamic> json) {
    return CourseProgressModel(
      courseId: json['courseId'] as int?,
      totalModules: json['totalModules'] as int? ?? 0,
      completedModules: json['completedModules'] as int? ?? 0,
      progressPercent: json['progressPercent'] as num? ?? 0,
    );
  }
}
