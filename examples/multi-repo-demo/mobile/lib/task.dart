// lib/task.dart
//
// The Task model, derived from
// ../../orchestrator/.openspec/shared/openapi.yaml. In a real
// project you'd codegen this from the OpenAPI file (e.g. with
// `openapi-generator`); for the demo we hand-write it.

enum TaskStatus { proposed, inProgress, reviewed, merged }

extension TaskStatusX on TaskStatus {
  String get label {
    switch (this) {
      case TaskStatus.proposed:
        return 'PROPOSED';
      case TaskStatus.inProgress:
        return 'IN_PROGRESS';
      case TaskStatus.reviewed:
        return 'REVIEWED';
      case TaskStatus.merged:
        return 'MERGED';
    }
  }

  static TaskStatus parse(String s) {
    switch (s) {
      case 'PROPOSED':
        return TaskStatus.proposed;
      case 'IN_PROGRESS':
        return TaskStatus.inProgress;
      case 'REVIEWED':
        return TaskStatus.reviewed;
      case 'MERGED':
        return TaskStatus.merged;
      default:
        throw ArgumentError('unknown status: $s');
    }
  }
}

class Task {
  final String id;
  final String title;
  final TaskStatus status;
  final DateTime createdAt;

  const Task({
    required this.id,
    required this.title,
    required this.status,
    required this.createdAt,
  });

  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['id'] as String,
        title: json['title'] as String,
        status: TaskStatusX.parse(json['status'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
