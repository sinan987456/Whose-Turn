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

class MemberProfile {
  MemberProfile({
    required this.name,
    required this.color,
    this.uid,
    String? memberId,
    this.role = 'Üye',
    this.bio = 'Ev işlerinde düzenli ve sorumluluk sahibiyim.',
    DateTime? joinedAt,
  }) : memberId = (memberId != null && memberId.trim().isNotEmpty)
           ? memberId.trim().toUpperCase()
           : GroupService.generateUserCode(uid ?? name),
       joinedAt = joinedAt ?? DateTime.now();

  final String? uid;
  String name;
  String memberId;
  Color color;
  String role;
  String bio;
  DateTime joinedAt;

  String get avatarText => name.isNotEmpty ? name[0].toUpperCase() : '?';

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'name': name,
    'memberId': memberId,
    'colorValue': color.toARGB32(),
    'role': role,
    'bio': bio,
    'joinedAt': Timestamp.fromDate(joinedAt),
  };

  factory MemberProfile.fromMap(Map<String, dynamic> map) {
    final ts = map['joinedAt'];
    return MemberProfile(
      uid: map['uid'] as String?,
      name: (map['name'] as String?) ?? 'Üye',
      memberId: map['memberId'] as String?,
      color: Color((map['colorValue'] as int?) ?? 0xFF8B7CFF),
      role: (map['role'] as String?) ?? 'Üye',
      bio: (map['bio'] as String?) ?? '',
      joinedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }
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
  });

  final String? id;
  final String title;
  final List<String> members;
  int turn;
  int completedCount;
  int effortPoints;
  String category;
  String note;

  String get currentMember =>
      members.isEmpty ? '' : members[turn % members.length];

  Map<String, dynamic> toMap() => {
    'title': title,
    'members': members,
    'turn': turn,
    'completedCount': completedCount,
    'effortPoints': effortPoints,
    'category': category,
    'note': note,
  };

  factory Task.fromMap(String id, Map<String, dynamic> map) {
    final rawMembers = (map['members'] as List<dynamic>? ?? const []);
    return Task(
      id: id,
      title: (map['title'] as String?) ?? '',
      members: rawMembers.map((e) => e.toString()).toList(),
      turn: (map['turn'] as int?) ?? 0,
      completedCount: (map['completedCount'] as int?) ?? 0,
      effortPoints: (map['effortPoints'] as int?) ?? 1,
      category: (map['category'] as String?) ?? 'Genel',
      note: (map['note'] as String?) ?? '',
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
