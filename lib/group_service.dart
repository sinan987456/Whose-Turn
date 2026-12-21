import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'availability.dart';
import 'group_category.dart';

const List<String> peerReviewTags = [
  'Temiz',
  'Hızlı',
  'Özenli',
  'Eksik',
  'Gecikti',
];

String pickNextMemberUid({
  required List<String> memberUids,
  required int turn,
  Map<String, int> completedEffortByUid = const <String, int>{},
  Set<String>? availableUids,
}) {
  if (memberUids.isEmpty) return '';

  final pool = (availableUids == null || availableUids.isEmpty)
      ? memberUids
      : memberUids.where((uid) => availableUids.contains(uid)).toList();
  final candidates = pool.isNotEmpty ? pool : memberUids;

  if (completedEffortByUid.isEmpty) {
    return candidates[turn % candidates.length];
  }

  final indexed = <({String uid, int index, int effort})>[
    for (int i = 0; i < candidates.length; i++)
      (
        uid: candidates[i],
        index: i,
        effort: completedEffortByUid[candidates[i]] ?? 0,
      ),
  ];

  indexed.sort((a, b) {
    final effortCmp = a.effort.compareTo(b.effort);
    if (effortCmp != 0) return effortCmp;
    final rotatedA = (a.index - (turn % candidates.length) + candidates.length) %
        candidates.length;
    final rotatedB = (b.index - (turn % candidates.length) + candidates.length) %
        candidates.length;
    return rotatedA.compareTo(rotatedB);
  });

  return indexed.first.uid;
}

Set<String> availableMemberUidsForSlot({
  required Map<String, Map<String, dynamic>> memberProfiles,
  String? preferredSlot,
  DateTime? now,
}) {
  final targetTime = now ?? DateTime.now();
  final dayKey = WeeklyAvailability.dayKeyForDateTime(targetTime);
  final slotKey = (preferredSlot != null &&
          WeeklyAvailability.timeSlots.contains(preferredSlot))
      ? preferredSlot
      : WeeklyAvailability.slotForDateTime(targetTime);

  final exactMatch = <String>{};
  final sameDayMatch = <String>{};

  for (final entry in memberProfiles.entries) {
    final availability = WeeklyAvailability.fromFirestoreData(
      entry.value['availability'],
    );
    if (availability.hasSlot(dayKey, slotKey)) {
      exactMatch.add(entry.key);
    }
    if (availability.isAvailable(dayKey)) {
      sameDayMatch.add(entry.key);
    }
  }

  return exactMatch.isNotEmpty ? exactMatch : sameDayMatch;
}

class GroupServiceError implements Exception {
  GroupServiceError(this.message);

  final String message;

  @override
  String toString() => message;
}

class UploadedProof {
  const UploadedProof({required this.url, required this.storagePath});

  final String url;
  final String storagePath;
}

class UserDirectoryEntry {
  const UserDirectoryEntry({
    required this.uid,
    required this.userCode,
    required this.displayName,
    this.email = '',
  });

  final String uid;
  final String userCode;
  final String displayName;
  final String email;
}

class GroupInvitePreview {
  const GroupInvitePreview({
    required this.groupId,
    required this.groupName,
    required this.memberCount,
    required this.members,
    this.category = GroupCategory.general,
    this.description = '',
    this.lookingFor = const <String>[],
    this.isPublic = false,
  });

  final String groupId;
  final String groupName;
  final int memberCount;
  final List<Map<String, dynamic>> members;
  final GroupCategory category;
  final String description;
  final List<String> lookingFor;
  final bool isPublic;
}

class GroupService {
  GroupService({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  })  : _firestoreOverride = firestore,
        _storageOverride = storage;

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseStorage? _storageOverride;
  final Random _rng = Random.secure();

  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  CollectionReference get _groups => _firestore.collection('groups');
  CollectionReference get _users => _firestore.collection('users');

  static String generateUserCode(String uid) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    var hash = 2166136261;
    for (final unit in uid.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }
    final buffer = StringBuffer('WT-');
    var value = hash;
    for (int i = 0; i < 6; i++) {
      buffer.write(alphabet[value % alphabet.length]);
      value = ((value >> 5) ^ ((i + 1) * 1315423911)) & 0xFFFFFFFF;
    }
    return buffer.toString();
  }

  Future<String> ensureUserDirectoryProfile(User user) async {
    final userCode = generateUserCode(user.uid);
    final displayName = _userDisplayName(user);
    final email = (user.email ?? '').trim();
    await _users.doc(user.uid).set({
      'uid': user.uid,
      'userCode': userCode,
      'displayName': displayName,
      'email': email,
      'emailLower': email.toLowerCase(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return userCode;
  }

  Future<UserDirectoryEntry?> findUserByIdOrEmail(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return null;

    // 1) Direct Firebase UID lookup
    if (!clean.contains('/') && !clean.contains('@')) {
      final byUid = await _users.doc(clean).get();
      if (byUid.exists && byUid.data() is Map<String, dynamic>) {
        final data = byUid.data()! as Map<String, dynamic>;
        return UserDirectoryEntry(
          uid: byUid.id,
          userCode: (data['userCode'] as String?) ?? generateUserCode(byUid.id),
          displayName: (data['displayName'] as String?) ?? 'Üye',
          email: (data['email'] as String?) ?? '',
        );
      }
    }

    // 2) Short WT-XXXXXX userCode lookup
    final upper = clean.toUpperCase();
    final normalizedCode = upper.startsWith('WT-') ? upper : 'WT-$upper';
    final byCode = await _users
        .where('userCode', isEqualTo: normalizedCode)
        .limit(1)
        .get();
    if (byCode.docs.isNotEmpty) {
      final doc = byCode.docs.first;
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      return UserDirectoryEntry(
        uid: doc.id,
        userCode: (data['userCode'] as String?) ?? generateUserCode(doc.id),
        displayName: (data['displayName'] as String?) ?? 'Üye',
        email: (data['email'] as String?) ?? '',
      );
    }

    // 3) Email lookup fallback
    if (clean.contains('@')) {
      final byEmail = await _users
          .where('emailLower', isEqualTo: clean.toLowerCase())
          .limit(1)
          .get();
      if (byEmail.docs.isNotEmpty) {
        final doc = byEmail.docs.first;
        final data = (doc.data() as Map<String, dynamic>?) ?? const {};
        return UserDirectoryEntry(
          uid: doc.id,
          userCode: (data['userCode'] as String?) ?? generateUserCode(doc.id),
          displayName: (data['displayName'] as String?) ?? 'Üye',
          email: (data['email'] as String?) ?? '',
        );
      }
    }

    return null;
  }

  Future<UserDirectoryEntry> addMemberByUserId({
    required String groupId,
    required String idOrEmail,
    String role = 'Üye',
  }) async {
    final entry = await findUserByIdOrEmail(idOrEmail);
    if (entry == null) {
      throw GroupServiceError(
        'Bu Kullanıcı ID veya e-postaya ait hesap bulunamadı. Ekleyeceğin kişinin uygulamaya giriş yapmış olması gerekir.',
      );
    }

    final cleanRole = role.trim().isEmpty ? 'Üye' : role.trim();
    final groupRef = _groups.doc(groupId);
    final memberRef = groupRef.collection('members').doc(entry.uid);
    final existingMember = await memberRef.get();

    if (existingMember.exists) {
      await groupRef.update({
        'memberUids': FieldValue.arrayUnion([entry.uid]),
      });
      return entry;
    }

    await groupRef.update({
      'memberUids': FieldValue.arrayUnion([entry.uid]),
      'memberPreviews.${entry.uid}': {
        'displayName': entry.displayName,
        'userCode': entry.userCode,
        'role': cleanRole,
        'ratingTotal': 0,
        'ratingCount': 0,
      },
    });

    await memberRef.set({
      'uid': entry.uid,
      'userCode': entry.userCode,
      'displayName': entry.displayName,
      'role': cleanRole,
      'skills': <String>[],
      'ratingTotal': 0,
      'ratingCount': 0,
      'availability': WeeklyAvailability().toFirestoreMap(),
      'joinedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return entry;
  }

  String _userDisplayName(User user) {
    final trimmed = user.displayName?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    final email = user.email?.trim() ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'Üye';
  }

  String _generateInviteCode({int length = 6}) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(
      length,
      (_) => chars[_rng.nextInt(chars.length)],
    ).join();
  }

  Stream watchUserGroups(String uid) {
    return _groups.where('memberUids', arrayContains: uid).snapshots();
  }

  Stream watchPublicGroups() {
    return _groups.where('isPublic', isEqualTo: true).snapshots();
  }

  Stream watchGroup(String groupId) {
    return _groups.doc(groupId).snapshots();
  }

  Stream watchMembers(String groupId) {
    return _groups.doc(groupId).collection('members').snapshots();
  }

  Stream watchTasks(String groupId) {
    return _groups
        .doc(groupId)
        .collection('tasks')
        .orderBy('createdAt', descending: false)
        .snapshots();
  }

  Stream watchHistory(String groupId) {
    return _groups
        .doc(groupId)
        .collection('history')
        .orderBy('completedAt', descending: true)
        .snapshots();
  }

  Stream watchTaskReviews(String groupId, String historyId) {
    return _groups
        .doc(groupId)
        .collection('history')
        .doc(historyId)
        .collection('reviews')
        .snapshots();
  }

  Future<String> createGroup({
    required User user,
    required String name,
    GroupCategory category = GroupCategory.project,
    String description = '',
    List<String> lookingFor = const <String>[],
    bool isPublic = false,
    bool seedStarterTasks = true,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw GroupServiceError('Grup adı boş olamaz.');
    }

    final inviteCode = _generateInviteCode();
    final groupRef = _groups.doc();
    final displayName = _userDisplayName(user);
    final ownerRole = category.rolePresets.first;
    final cleanLookingFor = lookingFor
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();

    await groupRef.set({
      'name': cleanName,
      'category': category.id,
      'description': description.trim(),
      'lookingFor': cleanLookingFor,
      'isPublic': isPublic,
      'ownerUid': user.uid,
      'memberUids': [user.uid],
      'inviteCode': inviteCode,
      'role': 'owner',
      'memberPreviews': {
        user.uid: {
          'displayName': displayName,
          'role': ownerRole,
          'ratingTotal': 0,
          'ratingCount': 0,
        },
      },
      'createdAt': FieldValue.serverTimestamp(),
    });

    await groupRef.collection('members').doc(user.uid).set({
      'uid': user.uid,
      'userCode': generateUserCode(user.uid),
      'displayName': displayName,
      'role': ownerRole,
      'skills': <String>[],
      'ratingTotal': 0,
      'ratingCount': 0,
      'availability': WeeklyAvailability().toFirestoreMap(),
      'joinedAt': FieldValue.serverTimestamp(),
    });

    if (seedStarterTasks) {
      final batch = _firestore.batch();
      for (final starter in category.starterTasks) {
        final taskRef = groupRef.collection('tasks').doc();
        batch.set(taskRef, {
          'title': starter.title,
          'effortPoints': starter.effort,
          'mode': starter.mode,
          'preferredSlot': 'Herhangi',
          'recurrence': 'none',
          'claimedByUid': null,
          'claimedAt': null,
          'turn': 0,
          'completedCount': 0,
          'createdBy': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }

    return groupRef.id;
  }

  Future<void> updateGroupSettings({
    required String groupId,
    required String name,
    GroupCategory? category,
    String? description,
    List<String>? lookingFor,
    bool? isPublic,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw GroupServiceError('Grup adı boş olamaz.');
    }
    final updates = <String, dynamic>{'name': cleanName};
    if (category != null) updates['category'] = category.id;
    if (description != null) updates['description'] = description.trim();
    if (lookingFor != null) {
      updates['lookingFor'] = lookingFor
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
    }
    if (isPublic != null) updates['isPublic'] = isPublic;
    await _groups.doc(groupId).update(updates);
  }

  Future<void> renameGroup({
    required String groupId,
    required String name,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw GroupServiceError('Grup adı boş olamaz.');
    }
    await _groups.doc(groupId).update({'name': cleanName});
  }

  Future<String> createInvite({
    required User user,
    required String groupId,
    bool forceRegenerate = false,
  }) async {
    final groupRef = _groups.doc(groupId);
    final snap = await groupRef.get();
    if (!snap.exists) {
      throw GroupServiceError('Grup bulunamadı.');
    }
    final data = (snap.data() as Map<String, dynamic>?) ?? const {};
    final existing = (data['inviteCode'] as String?)?.trim() ?? '';
    if (!forceRegenerate && existing.isNotEmpty) return existing;

    final code = _generateInviteCode();
    await groupRef.update({
      'inviteCode': code,
      'inviteCreatedBy': user.uid,
    });
    return code;
  }

  GroupInvitePreview _previewFromDoc(DocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    final groupName = (data['name'] as String?)?.trim().isNotEmpty == true
        ? (data['name'] as String).trim()
        : 'Grup';
    final category = GroupCategory.fromId(data['category']?.toString());
    final description = (data['description'] as String?)?.trim() ?? '';
    final lookingFor = ((data['lookingFor'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final isPublic = data['isPublic'] == true;
    final memberUids = ((data['memberUids'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();

    final members = <Map<String, dynamic>>[];
    final rawPreviews = data['memberPreviews'];
    if (rawPreviews is Map) {
      for (final entry in rawPreviews.entries) {
        if (entry.value is Map) {
          final m = Map<String, dynamic>.from(entry.value as Map);
          m['uid'] = entry.key.toString();
          members.add(m);
        }
      }
    }

    if (members.isEmpty && data['members'] is List) {
      for (final item in (data['members'] as List)) {
        if (item is Map) {
          members.add({
            'uid': item['uid']?.toString() ?? '',
            'displayName': item['name']?.toString() ?? 'Üye',
            'role': item['role']?.toString() ?? 'Üye',
            'ratingTotal': 0,
            'ratingCount': 0,
          });
        }
      }
    }

    return GroupInvitePreview(
      groupId: doc.id,
      groupName: groupName,
      memberCount: memberUids.isNotEmpty ? memberUids.length : members.length,
      members: members,
      category: category,
      description: description,
      lookingFor: lookingFor,
      isPublic: isPublic,
    );
  }

  Future<GroupInvitePreview> previewGroupByCode({required String code}) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      throw GroupServiceError('Davet kodu boş olamaz.');
    }

    final query = await _groups
        .where('inviteCode', isEqualTo: cleanCode)
        .limit(1)
        .get();
    if (query.docs.isEmpty) {
      throw GroupServiceError('Geçersiz davet kodu.');
    }

    return _previewFromDoc(query.docs.first);
  }

  Future<GroupInvitePreview> previewPublicGroup({required String groupId}) async {
    final doc = await _groups.doc(groupId).get();
    if (!doc.exists) {
      throw GroupServiceError('Grup bulunamadı.');
    }
    return _previewFromDoc(doc);
  }

  Future<String> joinPublicGroup({
    required User user,
    required String groupId,
  }) async {
    final groupRef = _groups.doc(groupId);
    final snap = await groupRef.get();
    if (!snap.exists) {
      throw GroupServiceError('Grup bulunamadı.');
    }
    final data = (snap.data() as Map<String, dynamic>?) ?? const {};
    if (data['isPublic'] != true) {
      throw GroupServiceError('Bu grup açık keşfe kapalı; davet kodu gerekir.');
    }
    await _joinGroupDoc(user: user, groupRef: groupRef);
    return groupRef.id;
  }

  Future<String> joinGroupByCode({
    required User user,
    required String code,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      throw GroupServiceError('Davet kodu boş olamaz.');
    }

    final query = await _groups
        .where('inviteCode', isEqualTo: cleanCode)
        .limit(1)
        .get();
    if (query.docs.isEmpty) {
      throw GroupServiceError('Geçersiz davet kodu.');
    }

    final groupRef = query.docs.first.reference;
    await _joinGroupDoc(user: user, groupRef: groupRef);
    return groupRef.id;
  }

  Future<void> _joinGroupDoc({
    required User user,
    required DocumentReference groupRef,
  }) async {
    final displayName = _userDisplayName(user);

    await groupRef.update({
      'memberUids': FieldValue.arrayUnion([user.uid]),
      'memberPreviews.${user.uid}': {
        'displayName': displayName,
        'role': 'Üye',
        'ratingTotal': 0,
        'ratingCount': 0,
      },
    });

    await groupRef.collection('members').doc(user.uid).set({
      'uid': user.uid,
      'userCode': generateUserCode(user.uid),
      'displayName': displayName,
      'role': 'Üye',
      'skills': <String>[],
      'ratingTotal': 0,
      'ratingCount': 0,
      'availability': WeeklyAvailability().toFirestoreMap(),
      'joinedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> ensureGroupMember({
    required User user,
    required String groupId,
    bool isOwner = false,
  }) async {
    final memberRef = _groups.doc(groupId).collection('members').doc(user.uid);
    final snap = await memberRef.get();
    final userCode = generateUserCode(user.uid);
    if (snap.exists) {
      final data = snap.data() ?? const {};
      if ((data['userCode'] as String?)?.isNotEmpty == true) return;
      await memberRef.set({'userCode': userCode}, SetOptions(merge: true));
      return;
    }

    await memberRef.set({
      'uid': user.uid,
      'userCode': userCode,
      'displayName': _userDisplayName(user),
      'role': isOwner ? 'owner' : 'member',
      'ratingTotal': 0,
      'ratingCount': 0,
      'availability': WeeklyAvailability().toFirestoreMap(),
      'joinedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> updateMemberProfile({
    required String groupId,
    required String uid,
    required String displayName,
    required String role,
    required String bio,
    List<String> skills = const <String>[],
  }) async {
    final cleanName = displayName.trim();
    if (cleanName.isEmpty) {
      throw GroupServiceError('İsim boş olamaz.');
    }
    final cleanRole = role.trim().isEmpty ? 'Üye' : role.trim();
    final cleanSkills = skills
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    await _groups.doc(groupId).collection('members').doc(uid).set({
      'uid': uid,
      'displayName': cleanName,
      'role': cleanRole,
      'bio': bio.trim(),
      'skills': cleanSkills,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _groups.doc(groupId).update({
      'memberPreviews.$uid.displayName': cleanName,
      'memberPreviews.$uid.role': cleanRole,
    });
  }

  Future<void> addManagedMember({
    required String groupId,
    required String displayName,
    String role = 'Üye',
    String bio = '',
  }) async {
    final cleanName = displayName.trim();
    if (cleanName.isEmpty) {
      throw GroupServiceError('Kişi adı boş olamaz.');
    }
    final cleanRole = role.trim().isEmpty ? 'Üye' : role.trim();
    final guestUid =
        'guest_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(900) + 100}';

    await _groups.doc(groupId).collection('members').doc(guestUid).set({
      'uid': guestUid,
      'displayName': cleanName,
      'role': cleanRole,
      'bio': bio.trim(),
      'skills': const <String>[],
      'isGuest': true,
      'availability': WeeklyAvailability().toFirestoreMap(),
      'ratingTotal': 0,
      'ratingCount': 0,
      'joinedAt': FieldValue.serverTimestamp(),
    });

    await _groups.doc(groupId).update({
      'memberUids': FieldValue.arrayUnion([guestUid]),
      'memberPreviews.$guestUid': {
        'displayName': cleanName,
        'role': cleanRole,
        'isGuest': true,
      },
    });
  }

  Future<void> removeManagedMember({
    required String groupId,
    required String memberUid,
  }) async {
    if (!memberUid.startsWith('guest_')) {
      throw GroupServiceError('Sadece davet kodsuz eklenen üyeler çıkarılabilir.');
    }
    await _groups.doc(groupId).collection('members').doc(memberUid).delete();
    await _groups.doc(groupId).update({
      'memberUids': FieldValue.arrayRemove([memberUid]),
      'memberPreviews.$memberUid': FieldValue.delete(),
    });
  }

  Future<void> updateMemberAvailability({
    required String groupId,
    required String uid,
    required WeeklyAvailability availability,
  }) async {
    await _groups.doc(groupId).collection('members').doc(uid).set({
      'availability': availability.toFirestoreMap(),
      'availabilityUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> addTask({
    required User user,
    required String groupId,
    required String title,
    required int effortPoints,
    String mode = 'turn',
    String preferredSlot = 'Herhangi',
    String recurrence = 'none',
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw GroupServiceError('Görev adı boş olamaz.');
    }
    final clampedEffort = effortPoints.clamp(1, 5);
    final normalizedMode = mode == 'open' ? 'open' : 'turn';
    final normalizedRecurrence =
        (recurrence == 'daily' || recurrence == 'weekly') ? recurrence : 'none';

    await _groups.doc(groupId).collection('tasks').add({
      'title': cleanTitle,
      'effortPoints': clampedEffort,
      'mode': normalizedMode,
      'preferredSlot': preferredSlot,
      'recurrence': normalizedRecurrence,
      'claimedByUid': null,
      'claimedAt': null,
      'turn': 0,
      'completedCount': 0,
      'createdBy': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateTask({
    required String groupId,
    required String taskId,
    required String title,
    required int effortPoints,
    String? mode,
    String? preferredSlot,
    String? recurrence,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw GroupServiceError('Görev adı boş olamaz.');
    }
    final clampedEffort = effortPoints.clamp(1, 5);

    final updates = <String, dynamic>{
      'title': cleanTitle,
      'effortPoints': clampedEffort,
    };
    if (mode != null) {
      updates['mode'] = mode == 'open' ? 'open' : 'turn';
      if (updates['mode'] == 'turn') {
        updates['claimedByUid'] = null;
        updates['claimedAt'] = null;
      }
    }
    if (preferredSlot != null) {
      updates['preferredSlot'] = preferredSlot;
    }
    if (recurrence != null) {
      updates['recurrence'] =
          (recurrence == 'daily' || recurrence == 'weekly')
              ? recurrence
              : 'none';
    }

    await _groups.doc(groupId).collection('tasks').doc(taskId).update(updates);
  }

  Future<void> claimTask({
    required User user,
    required String groupId,
    required String taskId,
  }) async {
    final taskRef = _groups.doc(groupId).collection('tasks').doc(taskId);
    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(taskRef);
      if (!snap.exists) {
        throw GroupServiceError('Görev bulunamadı.');
      }
      final data = snap.data() ?? const <String, dynamic>{};
      final mode = (data['mode'] as String?) ?? 'turn';
      if (mode != 'open') {
        throw GroupServiceError('Sadece açık görevler sahiplenilebilir.');
      }
      final currentClaimer = (data['claimedByUid'] as String?) ?? '';
      if (currentClaimer.isNotEmpty && currentClaimer != user.uid) {
        throw GroupServiceError('Bu görev başka bir üye tarafından sahiplenilmiş.');
      }
      tx.update(taskRef, {
        'claimedByUid': user.uid,
        'claimedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> unclaimTask({
    required User user,
    required String groupId,
    required String taskId,
  }) async {
    final taskRef = _groups.doc(groupId).collection('tasks').doc(taskId);
    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(taskRef);
      if (!snap.exists) {
        throw GroupServiceError('Görev bulunamadı.');
      }
      final data = snap.data() ?? const <String, dynamic>{};
      final currentClaimer = (data['claimedByUid'] as String?) ?? '';
      if (currentClaimer != user.uid) {
        throw GroupServiceError('Bu görevi sadece sahiplenen üye bırakabilir.');
      }
      tx.update(taskRef, {
        'claimedByUid': null,
        'claimedAt': null,
      });
    });
  }

  Future<void> skipTaskTurn({
    required String groupId,
    required String taskId,
  }) async {
    final taskRef = _groups.doc(groupId).collection('tasks').doc(taskId);
    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(taskRef);
      if (!snap.exists) {
        throw GroupServiceError('Görev bulunamadı.');
      }
      final data = snap.data() ?? const <String, dynamic>{};
      final turn = (data['turn'] as int?) ?? 0;
      tx.update(taskRef, {'turn': turn + 1});
    });
  }

  Future<UploadedProof> uploadTaskProof({
    required String groupId,
    required String taskId,
    required Uint8List bytes,
    String extension = 'jpg',
  }) async {
    final cleanExt = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final ext = cleanExt.isEmpty ? 'jpg' : cleanExt.toLowerCase();
    final path =
        'groups/$groupId/proofs/${taskId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final contentType = ext == 'png' ? 'image/png' : 'image/jpeg';
    try {
      final ref = _storage.ref(path);
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      final url = await ref.getDownloadURL();
      return UploadedProof(url: url, storagePath: path);
    } catch (_) {
      // Firebase Storage henuz aktif degilse (veya ag/yetki engeli varsa)
      // kucuk gorseli guvenli sekilde inline data URI olarak sakla.
      if (bytes.length > 520 * 1024) {
        throw GroupServiceError(
          'Fotoğraf yüklenemedi (500 KB sınırını aşıyor ve Storage aktif değil).',
        );
      }
      final mime = ext == 'png' ? 'png' : 'jpeg';
      final dataUrl = 'data:image/$mime;base64,${base64Encode(bytes)}';
      return UploadedProof(url: dataUrl, storagePath: '');
    }
  }

  Future<int> cleanupExpiredProofs({required String groupId}) async {
    final snap = await _groups.doc(groupId).collection('history').get();
    final now = DateTime.now();
    var cleaned = 0;

    for (final doc in snap.docs) {
      final data = doc.data() as Map<String, dynamic>? ?? const {};
      final proofUrl = (data['proofImageUrl'] as String?) ?? '';
      if (proofUrl.isEmpty) continue;

      final expiresRaw = data['proofExpiresAt'];
      final completedRaw = data['completedAt'];
      DateTime? expiresAt;
      if (expiresRaw is Timestamp) {
        expiresAt = expiresRaw.toDate();
      } else if (completedRaw is Timestamp) {
        expiresAt = completedRaw.toDate().add(const Duration(days: 7));
      }
      if (expiresAt == null || now.isBefore(expiresAt)) continue;

      final storagePath = (data['proofStoragePath'] as String?) ?? '';
      if (storagePath.isNotEmpty) {
        try {
          await _storage.ref(storagePath).delete();
        } catch (_) {
          // Ignore if already deleted from Storage.
        }
      }

      await doc.reference.update({
        'proofImageUrl': null,
        'proofStoragePath': null,
        'proofExpiredClearedAt': FieldValue.serverTimestamp(),
      });
      cleaned++;
    }
    return cleaned;
  }

  Future<void> completeTaskTurn({
    required User user,
    required String groupId,
    required String taskId,
    required String note,
    String? proofImageUrl,
    String? proofStoragePath,
    int? effortPointsOverride,
    Map<String, int> completedEffortByUid = const <String, int>{},
    Set<String>? availableUids,
  }) async {
    final groupRef = _groups.doc(groupId);
    final taskRef = groupRef.collection('tasks').doc(taskId);
    final historyRef = groupRef.collection('history').doc();
    final proofExpiresAt = proofImageUrl != null
        ? Timestamp.fromDate(DateTime.now().add(const Duration(days: 7)))
        : null;

    await _firestore.runTransaction((tx) async {
      final groupSnap = await tx.get(groupRef);
      final taskSnap = await tx.get(taskRef);
      if (!groupSnap.exists || !taskSnap.exists) {
        throw GroupServiceError('Görev veya grup bulunamadı.');
      }

      final groupData = (groupSnap.data() as Map<String, dynamic>?) ?? const {};
      final taskData = taskSnap.data() ?? const <String, dynamic>{};
      final memberUids = ((groupData['memberUids'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final turn = (taskData['turn'] as int?) ?? 0;
      final completedCount = (taskData['completedCount'] as int?) ?? 0;
      final baseEffort = (taskData['effortPoints'] as int?) ?? 1;
      final effort = (effortPointsOverride ?? baseEffort).clamp(1, 5);
      final taskTitle = (taskData['title'] as String?) ?? 'Görev';
      final mode = (taskData['mode'] as String?) ?? 'turn';
      final claimedBy = (taskData['claimedByUid'] as String?) ?? '';

      final String activeUid;
      if (mode == 'open') {
        activeUid = claimedBy.isNotEmpty ? claimedBy : user.uid;
      } else {
        activeUid = pickNextMemberUid(
          memberUids: memberUids,
          turn: turn,
          completedEffortByUid: completedEffortByUid,
          availableUids: availableUids,
        );
      }

      tx.update(taskRef, {
        'turn': mode == 'open' ? turn : turn + 1,
        'completedCount': completedCount + 1,
        'claimedByUid': null,
        'claimedAt': null,
        'lastCompletedByUid': user.uid,
        'lastCompletedNote': note.trim(),
        'lastProofImageUrl': proofImageUrl,
        'lastCompletedAt': FieldValue.serverTimestamp(),
      });

      tx.set(historyRef, {
        'taskId': taskId,
        'taskTitle': taskTitle,
        'memberUid': activeUid.isNotEmpty ? activeUid : user.uid,
        'completedBy': user.uid,
        'effortPoints': effort,
        'mode': mode,
        'note': note.trim(),
        'proofImageUrl': proofImageUrl,
        'proofStoragePath': proofStoragePath,
        'proofExpiresAt': proofExpiresAt,
        'reviewTotal': 0,
        'reviewCount': 0,
        'reviewTagCounts': <String, int>{},
        'reviewerRatings': <String, int>{},
        'completedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> submitTaskReview({
    required User user,
    required String groupId,
    required String historyId,
    required int rating,
    required List<String> tags,
    required String comment,
  }) async {
    if (rating < 1 || rating > 5) {
      throw GroupServiceError('Puan 1 ile 5 arasında olmalıdır.');
    }

    final cleanTags = tags
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty && peerReviewTags.contains(t))
        .toSet()
        .toList();
    final cleanComment = comment.trim();

    final historyRef = _groups
        .doc(groupId)
        .collection('history')
        .doc(historyId);
    final reviewRef = historyRef.collection('reviews').doc(user.uid);

    await _firestore.runTransaction((tx) async {
      final historySnap = await tx.get(historyRef);
      if (!historySnap.exists) {
        throw GroupServiceError('Tamamlanan görev kaydı bulunamadı.');
      }
      final historyData = historySnap.data() ?? const <String, dynamic>{};
      final memberUid = historyData['memberUid']?.toString() ?? '';
      final completedBy = historyData['completedBy']?.toString() ?? '';
      if (memberUid == user.uid || completedBy == user.uid) {
        throw GroupServiceError('Kendi tamamladığın görevi puanlayamazsın.');
      }

      final reviewSnap = await tx.get(reviewRef);
      final oldData = reviewSnap.data();
      final hadPrevious = reviewSnap.exists && oldData != null;
      final oldRating = hadPrevious
          ? ((oldData['rating'] as num?)?.toInt() ?? 0)
          : 0;
      final oldTags = hadPrevious
          ? ((oldData['tags'] as List?) ?? const [])
              .map((e) => e.toString())
              .toSet()
          : const <String>{};

      final prevTotal = (historyData['reviewTotal'] as num?)?.toInt() ?? 0;
      final prevCount = (historyData['reviewCount'] as num?)?.toInt() ?? 0;
      final prevReviewerRatings = <String, int>{};
      final rawReviewerRatings = historyData['reviewerRatings'];
      if (rawReviewerRatings is Map) {
        for (final entry in rawReviewerRatings.entries) {
          if (entry.value is num) {
            prevReviewerRatings[entry.key.toString()] =
                (entry.value as num).toInt();
          }
        }
      }
      prevReviewerRatings[user.uid] = rating;
      final prevTagCounts = <String, int>{};
      final rawTagCounts = historyData['reviewTagCounts'];
      if (rawTagCounts is Map) {
        for (final entry in rawTagCounts.entries) {
          if (entry.value is num) {
            prevTagCounts[entry.key.toString()] = (entry.value as num).toInt();
          }
        }
      }

      for (final oldTag in oldTags) {
        final next = (prevTagCounts[oldTag] ?? 0) - 1;
        if (next <= 0) {
          prevTagCounts.remove(oldTag);
        } else {
          prevTagCounts[oldTag] = next;
        }
      }
      for (final tag in cleanTags) {
        prevTagCounts[tag] = (prevTagCounts[tag] ?? 0) + 1;
      }

      final newTotal = prevTotal + rating - oldRating;
      final newCount = prevCount + (hadPrevious ? 0 : 1);

      tx.set(reviewRef, {
        'reviewerUid': user.uid,
        'targetUid': memberUid,
        'rating': rating,
        'tags': cleanTags,
        'comment': cleanComment,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.update(historyRef, {
        'reviewTotal': newTotal,
        'reviewCount': newCount,
        'reviewTagCounts': prevTagCounts,
        'reviewerRatings': prevReviewerRatings,
      });
    });
  }

  Future<void> deleteTask({
    required String groupId,
    required String taskId,
  }) async {
    await _groups.doc(groupId).collection('tasks').doc(taskId).delete();
  }

  Future<void> clearHistory({required String groupId}) async {
    final snap = await _groups.doc(groupId).collection('history').get();
    final batch = _firestore.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  Future<void> rateMember({
    required User user,
    required String groupId,
    required String memberUid,
    required int rating,
  }) async {
    if (memberUid == user.uid) {
      throw GroupServiceError('Kendi profiline puan veremezsin.');
    }
    if (rating < 1 || rating > 5) {
      throw GroupServiceError('Puan 1 ile 5 arasında olmalıdır.');
    }

    final memberRef = _groups
        .doc(groupId)
        .collection('members')
        .doc(memberUid);
    final ratingRef = memberRef.collection('ratings').doc(user.uid);

    await _firestore.runTransaction((tx) async {
      final memberSnap = await tx.get(memberRef);
      final ratingSnap = await tx.get(ratingRef);

      final memberData = memberSnap.data() ?? const <String, dynamic>{};
      final prevTotal = (memberData['ratingTotal'] as num?)?.toInt() ?? 0;
      final prevCount = (memberData['ratingCount'] as num?)?.toInt() ?? 0;

      final hadPrevious = ratingSnap.exists && ratingSnap.data() != null;
      final oldRating = hadPrevious
          ? ((ratingSnap.data()?['rating'] as num?)?.toInt() ?? 0)
          : 0;

      final newTotal = prevTotal + rating - oldRating;
      final newCount = prevCount + (hadPrevious ? 0 : 1);

      tx.set(ratingRef, {
        'raterUid': user.uid,
        'rating': rating,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.set(memberRef, {
        'ratingTotal': newTotal,
        'ratingCount': newCount,
      }, SetOptions(merge: true));

      tx.update(_groups.doc(groupId), {
        'memberPreviews.$memberUid.ratingTotal': newTotal,
        'memberPreviews.$memberUid.ratingCount': newCount,
      });
    });
  }

  Future<void> deleteGroup({
    required User user,
    required String groupId,
  }) async {
    final groupRef = _groups.doc(groupId);
    final groupSnapshot = await groupRef.get();
    if (!groupSnapshot.exists) {
      throw GroupServiceError('Grup bulunamadı.');
    }

    final groupData = groupSnapshot.data() as Map<String, dynamic>? ?? const {};
    final ownerUid = groupData['ownerUid'] as String?;
    if (ownerUid != null && ownerUid != user.uid) {
      throw GroupServiceError('Sadece grup sahibi grubu silebilir.');
    }

    final history = await groupRef.collection('history').get();
    final hasStorageProofs = history.docs.any((entry) {
      final data = entry.data();
      final path = data['proofStoragePath']?.toString().trim() ?? '';
      return path.isNotEmpty;
    });
    if (hasStorageProofs) {
      await _deleteStorageContents(_storage.ref('groups/$groupId/proofs'));
    }

    final members = await groupRef.collection('members').get();
    for (final member in members.docs) {
      await _deleteCollectionContents(member.reference.collection('ratings'));
    }

    for (final entry in history.docs) {
      await _deleteCollectionContents(entry.reference.collection('reviews'));
    }

    await _deleteCollectionContents(groupRef.collection('members'));
    await _deleteCollectionContents(groupRef.collection('tasks'));
    await _deleteCollectionContents(groupRef.collection('history'));
    await groupRef.delete();
  }

  Future<void> _deleteCollectionContents(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    while (true) {
      final page = await collection.limit(400).get();
      if (page.docs.isEmpty) return;

      final batch = _firestore.batch();
      for (final doc in page.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteStorageContents(Reference directory) async {
    final ListResult result;
    try {
      result = await directory.listAll();
    } on FirebaseException catch (error) {
      if (error.code == 'object-not-found' ||
          error.code == 'bucket-not-found' ||
          error.code == 'unknown') {
        return;
      }
      rethrow;
    }

    for (final item in result.items) {
      await item.delete();
    }
    for (final prefix in result.prefixes) {
      await _deleteStorageContents(prefix);
    }
  }

  Future<void> leaveGroup({
    required User user,
    required String groupId,
  }) async {
    final groupRef = _groups.doc(groupId);
    await groupRef.update({
      'memberUids': FieldValue.arrayRemove([user.uid]),
    });
    await groupRef.collection('members').doc(user.uid).delete();
  }
}
