# TASK_DEMO-003: Add task list screen to mobile app

> **Feature**: TASK_DEMO
> **Owner**: mobile-coder
> **Repo**: mobile
> **Branch**: `feat/task-demo-003-list-screen`
> **Depends on**: TASK_DEMO-001

---

## Goal

The mobile app's main screen fetches the task list from the
backend and renders it.

## Allowed files

- `pubspec.yaml` (no new dependencies; HTTP is in `dart:io` /
  `package:http` is not needed for a one-screen demo)
- `lib/main.dart` (the entry point + screen)
- `lib/task.dart` (the `Task` model)
- `test/widget_test.dart` (a smoke test)

## What to build

### File: `lib/task.dart`

```dart
enum TaskStatus { proposed, inProgress, reviewed, merged }

class Task {
  final String id;
  final String title;
  final TaskStatus status;
  final DateTime createdAt;

  Task({
    required this.id,
    required this.title,
    required this.status,
    required this.createdAt,
  });

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as String,
    title: json['title'] as String,
    status: _parseStatus(json['status'] as String),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

TaskStatus _parseStatus(String s) {
  switch (s) {
    case 'PROPOSED': return TaskStatus.proposed;
    case 'IN_PROGRESS': return TaskStatus.inProgress;
    case 'REVIEWED': return TaskStatus.reviewed;
    case 'MERGED': return TaskStatus.merged;
    default: throw ArgumentError('unknown status: $s');
  }
}
```

### File: `lib/main.dart`

A `StatelessWidget` that fetches the list and renders a
`ListView.builder`. Empty state: "No tasks yet".

## Shared contract reference

- **Reads**: `shared/openapi.yaml` — the `Task` schema
- **Writes**: none

## How to verify

```bash
cd ../mobile
flutter pub get
flutter analyze
flutter test
```

**Expected output**: `flutter analyze` clean, `flutter test`
passes. (Manual `flutter run` to see the screen requires a
device or simulator.)

## Definition of done

- [ ] Code is in the allowed files only.
- [ ] `flutter analyze` is clean.
- [ ] `flutter test` passes.
- [ ] Handoff written.
- [ ] Branch pushed.
