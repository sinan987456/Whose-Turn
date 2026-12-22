import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'availability.dart';
import 'fairness_service.dart';
import 'group_category.dart';
import 'group_service.dart';

class GroupSyncState {
  const GroupSyncState({
    required this.groupName,
    required this.category,
    required this.description,
    required this.lookingFor,
    required this.isPublic,
    required this.ownerUid,
    required this.inviteCode,
    required this.memberUids,
    required this.memberNames,
    required this.memberProfiles,
    required this.completedEffortByUid,
  });

  final String groupName;
  final GroupCategory category;
  final String description;
  final List<String> lookingFor;
  final bool isPublic;
  final String ownerUid;
  final String inviteCode;
  final List<String> memberUids;
  final Map<String, String> memberNames;
  final Map<String, Map<String, dynamic>> memberProfiles;
  final Map<String, int> completedEffortByUid;

  WeeklyAvailability availabilityFor(String uid) {
    return WeeklyAvailability.fromFirestoreData(
      memberProfiles[uid]?['availability'],
    );
  }

  Set<String> availableUidsFor({String? preferredSlot, DateTime? now}) {
    final slot = preferredSlot == null || preferredSlot == 'Herhangi'
        ? null
        : preferredSlot;
    return availableMemberUidsForSlot(
      memberProfiles: memberProfiles,
      preferredSlot: slot,
      now: now,
    );
  }
}

class GroupSyncService {
  GroupSyncService._();

  static const String _geminiApiKeyPref = 'whose_turn_gemini_api_key';

  static final ValueNotifier<String> geminiApiKey = ValueNotifier<String>(
    FairnessService.envGeminiApiKey,
  );

  static Future<void> loadSavedGeminiApiKey() async {
    if (FairnessService.envGeminiApiKey.trim().isNotEmpty) {
      geminiApiKey.value = FairnessService.envGeminiApiKey.trim();
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_geminiApiKeyPref)?.trim() ?? '';
      if (saved.isNotEmpty) {
        geminiApiKey.value = saved;
      }
    } catch (_) {}
  }

  static Future<void> saveGeminiApiKey(String rawKey) async {
    final clean = rawKey.trim();
    geminiApiKey.value = clean;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (clean.isEmpty) {
        await prefs.remove(_geminiApiKeyPref);
      } else {
        await prefs.setString(_geminiApiKeyPref, clean);
      }
    } catch (_) {}
  }

  static GroupSyncState buildState({
    required Map<String, dynamic> groupData,
    required List<QueryDocumentSnapshot> memberDocs,
    required List<QueryDocumentSnapshot> historyDocs,
  }) {
    final groupName = (groupData['name'] as String?)?.trim().isNotEmpty == true
        ? (groupData['name'] as String).trim()
        : 'Grup';
    final category = GroupCategory.fromId(groupData['category']?.toString());
    final description = (groupData['description'] as String?)?.trim() ?? '';
    final lookingFor = ((groupData['lookingFor'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final isPublic = groupData['isPublic'] == true;
    final ownerUid = groupData['ownerUid']?.toString() ?? '';
    final inviteCode = groupData['inviteCode']?.toString() ?? '';

    final memberUids = ((groupData['memberUids'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();

    final memberNames = <String, String>{
      for (final uid in memberUids) uid: uid,
    };
    final memberProfiles = <String, Map<String, dynamic>>{};

    // Fallback support for legacy group docs that stored a `members` array.
    final rawLegacyMembers = groupData['members'];
    if (rawLegacyMembers is List) {
      for (final item in rawLegacyMembers) {
        if (item is Map) {
          final uid = item['uid']?.toString() ?? '';
          if (uid.isEmpty) continue;
          if (!memberUids.contains(uid)) {
            memberUids.add(uid);
          }
          final name = item['name']?.toString() ?? '';
          if (name.isNotEmpty) {
            memberNames[uid] = name;
          }
          memberProfiles[uid] = {
            'uid': uid,
            'displayName': name.isNotEmpty ? name : uid,
            'role': item['role']?.toString() ?? 'member',
            'ratingTotal': 0,
            'ratingCount': 0,
          };
        }
      }
    }

    for (final doc in memberDocs) {
      final data = doc.data() as Map<String, dynamic>?;
      if (data == null) continue;
      if (!memberUids.contains(doc.id)) {
        memberUids.add(doc.id);
      }
      memberProfiles[doc.id] = data;
      final name = data['displayName']?.toString().trim() ?? '';
      if (name.isNotEmpty) {
        memberNames[doc.id] = name;
      }
    }

    final completedEffortByUid = <String, int>{
      for (final uid in memberUids) uid: 0,
    };
    for (final doc in historyDocs) {
      final data = doc.data() as Map<String, dynamic>?;
      if (data == null) continue;
      final uid = data['memberUid']?.toString() ?? '';
      if (uid.isEmpty) continue;
      final effort = ((data['effortPoints'] as num?)?.toInt() ?? 1).clamp(1, 5);
      completedEffortByUid[uid] = (completedEffortByUid[uid] ?? 0) + effort;
    }

    return GroupSyncState(
      groupName: groupName,
      category: category,
      description: description,
      lookingFor: lookingFor,
      isPublic: isPublic,
      ownerUid: ownerUid,
      inviteCode: inviteCode,
      memberUids: memberUids,
      memberNames: memberNames,
      memberProfiles: memberProfiles,
      completedEffortByUid: completedEffortByUid,
    );
  }
}
