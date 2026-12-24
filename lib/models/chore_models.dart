import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../group_service.dart';

const List<Color> profileColors = [
  Color(0xFF5146A8),
  Color(0xFF236B62),
  Color(0xFFB74E4E),
  Color(0xFFB7814E),
  Color(0xFF4E8DB7),
  Color(0xFF8B7CFF),
  Color(0xFF70D6B0),
];

const List<String> performanceRatingTags = <String>[
  'Güvenilir',
  'Hızlı',
  'Temiz İş',
  'İletişimi İyi',
  'Takım Oyuncusu',
];

class MemberPerformanceRating {
  MemberPerformanceRating({
    required this.raterName,
    required this.stars,
    this.tags = const <String>[],
    this.comment = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String raterName;
  final int stars;
  final List<String> tags;
  final String comment;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'raterName': raterName,
    'stars': stars,
    'tags': tags,
    'comment': comment,
    'createdAt': Timestamp.fromDate(createdAt),
  };

  factory MemberPerformanceRating.fromMap(Map<String, dynamic> map) {
    final ts = map['createdAt'];
    final rawTags = (map['tags'] as List<dynamic>? ?? const []);
    return MemberPerformanceRating(
      raterName: (map['raterName'] as String?) ?? 'Üye',
      stars: ((map['stars'] as num?)?.toInt() ?? 5).clamp(1, 5),
      tags: rawTags.map((e) => e.toString()).toList(),
      comment: (map['comment'] as String?) ?? '',
      createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }
}

class MemberProfile {
  MemberProfile({
    required this.name,
    required this.color,
    this.uid,
    String? memberId,
    this.role = 'Üye',
    this.bio = 'Ev işlerinde düzenli ve sorumluluk sahibiyim.',
    List<String>? skills,
    List<MemberPerformanceRating>? performanceRatings,
    this.isOnLeave = false,
    this.leaveReason = '',
    this.isAdmin = false,
    this.photoBase64,
    DateTime? joinedAt,
  }) : memberId = (memberId != null && memberId.trim().isNotEmpty)
           ? memberId.trim().toUpperCase()
           : GroupService.generateUserCode(uid ?? name),
       skills = skills ?? const <String>[],
       performanceRatings = performanceRatings ?? <MemberPerformanceRating>[],
       joinedAt = joinedAt ?? DateTime.now();

  final String? uid;
  String name;
  String memberId;
  Color color;
  String role;
  String bio;
  List<String> skills;
  List<MemberPerformanceRating> performanceRatings;
  bool isOnLeave;
  String leaveReason;
  bool isAdmin;
  String? photoBase64;
  DateTime joinedAt;

  String get avatarText => name.isNotEmpty ? name[0].toUpperCase() : '?';

  int get performanceRatingCount => performanceRatings.length;

  double? get averagePerformanceRating {
    if (performanceRatings.isEmpty) return null;
    final total = performanceRatings.fold<int>(0, (acc, r) => acc + r.stars);
    return total / performanceRatings.length;
  }

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'name': name,
    'memberId': memberId,
    'colorValue': color.toARGB32(),
    'role': role,
    'bio': bio,
    'skills': skills,
    'performanceRatings': performanceRatings.map((r) => r.toMap()).toList(),
    'isOnLeave': isOnLeave,
    'leaveReason': leaveReason,
    'isAdmin': isAdmin,
    'photoBase64': photoBase64,
    'joinedAt': Timestamp.fromDate(joinedAt),
  };

  factory MemberProfile.fromMap(Map<String, dynamic> map) {
    final ts = map['joinedAt'];
    final rawSkills = (map['skills'] as List<dynamic>? ?? const []);
    final rawRatings =
        (map['performanceRatings'] as List<dynamic>? ?? const []);
    return MemberProfile(
      uid: map['uid'] as String?,
      name: (map['name'] as String?) ?? 'Üye',
      memberId: map['memberId'] as String?,
      color: Color((map['colorValue'] as int?) ?? 0xFF8B7CFF),
      role: (map['role'] as String?) ?? 'Üye',
      bio: (map['bio'] as String?) ?? '',
      skills: rawSkills.map((e) => e.toString()).toList(),
      performanceRatings: rawRatings
          .whereType<Map<String, dynamic>>()
          .map(MemberPerformanceRating.fromMap)
          .toList(),
      isOnLeave: map['isOnLeave'] == true,
      leaveReason: (map['leaveReason'] as String?) ?? '',
      isAdmin: map['isAdmin'] == true,
      photoBase64: map['photoBase64'] as String?,
      joinedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }
}

class TaskComment {
  TaskComment({
    required this.author,
    required this.text,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String author;
  final String text;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'author': author,
    'text': text,
    'createdAt': Timestamp.fromDate(createdAt),
  };

  factory TaskComment.fromMap(Map<String, dynamic> map) {
    final ts = map['createdAt'];
    return TaskComment(
      author: (map['author'] as String?) ?? 'Üye',
      text: (map['text'] as String?) ?? '',
      createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }
}

class TaskSubtask {
  TaskSubtask({required this.title, this.done = false});

  String title;
  bool done;

  Map<String, dynamic> toMap() => {'title': title, 'done': done};

  factory TaskSubtask.fromMap(Map<String, dynamic> map) => TaskSubtask(
    title: (map['title'] as String?) ?? '',
    done: map['done'] == true,
  );
}

class Task {
  Task({
    required this.title,
    required this.members,
    this.id,
    this.turn = 0,
    this.completedCount = 0,
    this.effortPoints = 1,
    this.category = 'Genel',
    this.note = '',
    this.dueDate,
    this.recurrence = 'none',
    List<TaskSubtask>? subtasks,
    List<TaskComment>? comments,
  }) : subtasks = subtasks ?? <TaskSubtask>[],
       comments = comments ?? <TaskComment>[];

  final String? id;
  final String title;
  final List<String> members;
  int turn;
  int completedCount;
  int effortPoints;
  String category;
  String note;
  DateTime? dueDate;
  String recurrence; // 'none' | 'daily' | 'weekly'
  List<TaskSubtask> subtasks;
  List<TaskComment> comments;

  int get completedSubtasksCount => subtasks.where((s) => s.done).length;

  String get currentMember =>
      members.isEmpty ? '' : members[turn % members.length];

  bool get isOverdue =>
      dueDate != null && dueDate!.isBefore(DateTime.now());

  Map<String, dynamic> toMap() => {
    'title': title,
    'members': members,
    'turn': turn,
    'completedCount': completedCount,
    'effortPoints': effortPoints,
    'category': category,
    'note': note,
    'dueDate': dueDate != null ? Timestamp.fromDate(dueDate!) : null,
    'recurrence': recurrence,
    'subtasks': subtasks.map((s) => s.toMap()).toList(),
    'comments': comments.map((c) => c.toMap()).toList(),
  };

  factory Task.fromMap(String id, Map<String, dynamic> map) {
    final rawMembers = (map['members'] as List<dynamic>? ?? const []);
    final rawSubtasks = (map['subtasks'] as List<dynamic>? ?? const []);
    final rawComments = (map['comments'] as List<dynamic>? ?? const []);
    final rawDue = map['dueDate'];
    return Task(
      id: id,
      title: (map['title'] as String?) ?? '',
      members: rawMembers.map((e) => e.toString()).toList(),
      turn: (map['turn'] as int?) ?? 0,
      completedCount: (map['completedCount'] as int?) ?? 0,
      effortPoints: (map['effortPoints'] as int?) ?? 1,
      category: (map['category'] as String?) ?? 'Genel',
      note: (map['note'] as String?) ?? '',
      dueDate: rawDue is Timestamp ? rawDue.toDate() : null,
      recurrence: (map['recurrence'] as String?) ?? 'none',
      subtasks: rawSubtasks
          .whereType<Map>()
          .map((s) => TaskSubtask.fromMap(Map<String, dynamic>.from(s)))
          .toList(),
      comments: rawComments
          .whereType<Map>()
          .map((c) => TaskComment.fromMap(Map<String, dynamic>.from(c)))
          .toList(),
    );
  }
}

class HistoryEntry {
  HistoryEntry(
    this.task,
    this.member,
    this.time, {
    this.effortPoints = 1,
    this.rating,
    this.note = '',
    this.tags = const <String>[],
  });

  final String task;
  final String member;
  final DateTime time;
  final int effortPoints;
  final int? rating;
  final String note;
  final List<String> tags;

  Map<String, dynamic> toMap() => {
    'task': task,
    'member': member,
    'time': Timestamp.fromDate(time),
    'effortPoints': effortPoints,
    'rating': rating,
    'note': note,
    'tags': tags,
  };

  factory HistoryEntry.fromMap(Map<String, dynamic> map) {
    final rawTime = map['time'];
    final rawTags = (map['tags'] as List<dynamic>? ?? const []);
    return HistoryEntry(
      (map['task'] as String?) ?? '',
      (map['member'] as String?) ?? '',
      rawTime is Timestamp ? rawTime.toDate() : DateTime.now(),
      effortPoints: (map['effortPoints'] as int?) ?? 1,
      rating: map['rating'] as int?,
      note: (map['note'] as String?) ?? '',
      tags: rawTags.map((e) => e.toString()).toList(),
    );
  }
}
