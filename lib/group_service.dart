import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'task_effort.dart';

const sampleTaskTitles = [
  'Bulaşıkları yıka',
  'Çöpleri çıkar',
  'Ortak alanı temizle',
];

class GroupServiceError implements Exception {
  const GroupServiceError(this.message);

  final String message;

  @override
  String toString() => message;
}

class JoinedGroup {
  const JoinedGroup({required this.id, required this.name});

  final String id;
  final String name;
}

class GroupPreview {
  const GroupPreview({
    required this.id,
    required this.name,
    required this.inviteCode,
  });

  final String id;
  final String name;
  final String inviteCode;
}

String firestoreErrorMessage(FirebaseException error) {
  switch (error.code) {
    case 'permission-denied':
      return 'Firestore izni reddetti. Cloud Firestore’u etkinleştirip '
          '`firebase deploy --only firestore:rules` komutuyla kuralları dağıtın.';
    case 'unavailable':
      return 'Firestore’a ulaşılamıyor. İnternet bağlantınızı kontrol edin.';
    case 'failed-precondition':
      return 'Cloud Firestore etkin değil veya yapılandırma tamamlanmamış.';
    default:
      return 'Firestore işlemi başarısız: ${error.message ?? error.code}';
  }
}

String createSecureInviteCode([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => source.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

class GroupService {
  GroupService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _groups =>
      _firestore.collection('groups');

  CollectionReference<Map<String, dynamic>> _memberships(String groupId) =>
      _groups.doc(groupId).collection('members');

  CollectionReference<Map<String, dynamic>> _profiles(String groupId) =>
      _groups.doc(groupId).collection('profiles');

  CollectionReference<Map<String, dynamic>> _userGroups(String uid) =>
      _firestore.collection('users').doc(uid).collection('groups');

  Stream<QuerySnapshot<Map<String, dynamic>>> watchUserGroups(String uid) =>
      _userGroups(uid).orderBy('joinedAt').snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchGroup(String groupId) =>
      _groups.doc(groupId).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMembers(String groupId) =>
      _profiles(groupId).orderBy('joinedAt').snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchMember(
    String groupId,
    String memberUid,
  ) => _profiles(groupId).doc(memberUid).snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchMemberRating({
    required String groupId,
    required String memberUid,
    required String raterUid,
  }) =>
      _profiles(groupId)
          .doc(memberUid)
          .collection('ratings')
          .doc(raterUid)
          .snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchTasks(String groupId) =>
      _groups.doc(groupId).collection('tasks').orderBy('createdAt').snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchHistory(String groupId) =>
      _groups
          .doc(groupId)
          .collection('history')
          .orderBy('createdAt', descending: true)
          .snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchInvites(
    String groupId,
    String ownerUid,
  ) => _firestore
      .collection('invites')
      .where('groupId', isEqualTo: groupId)
      .where('createdBy', isEqualTo: ownerUid)
      .snapshots();

  Future<String> createGroup({required User user, required String name}) async {
    final groupName = name.trim();
    final displayName = user.displayName?.trim() ?? '';
    if (groupName.isEmpty || groupName.length > 50) {
      throw const GroupServiceError('Grup adı 1-50 karakter olmalı.');
    }
    if (displayName.isEmpty) {
      throw const GroupServiceError('Önce profil adınızı tamamlayın.');
    }

    final groupRef = _groups.doc();
    final batch = _firestore.batch();
    batch.set(groupRef, {
      'name': groupName,
      'ownerUid': user.uid,
      'memberUids': [user.uid],
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(groupRef.collection('members').doc(user.uid), {
      'displayName': displayName,
      'role': 'owner',
      'joinedAt': FieldValue.serverTimestamp(),
    });
    batch.set(groupRef.collection('profiles').doc(user.uid), {
      'displayName': displayName,
      'role': 'owner',
      'joinedAt': FieldValue.serverTimestamp(),
      'ratingTotal': 0,
      'ratingCount': 0,
    });
    batch.set(_userGroups(user.uid).doc(groupRef.id), {
      'groupId': groupRef.id,
      'name': groupName,
      'role': 'owner',
      'joinedAt': FieldValue.serverTimestamp(),
    });

    for (final title in sampleTaskTitles) {
      batch.set(groupRef.collection('tasks').doc(), {
        'title': title,
        'turn': 0,
        'completedCount': 0,
        'effortPoints': suggestTaskEffort(title),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    return groupRef.id;
  }

  Future<JoinedGroup> joinGroup({
    required User user,
    required String code,
  }) async {
    final normalizedCode = code.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(normalizedCode)) {
      throw const GroupServiceError('Davet kodu geçerli görünmüyor.');
    }
    final displayName = user.displayName?.trim() ?? '';
    if (displayName.isEmpty) {
      throw const GroupServiceError('Önce profil adınızı tamamlayın.');
    }

    final inviteSnapshot = await _firestore
        .collection('invites')
        .doc(normalizedCode)
        .get();
    final invite = inviteSnapshot.data();
    if (inviteSnapshot.exists != true ||
        invite == null ||
        invite['active'] != true ||
        invite['groupId'] is! String ||
        invite['groupName'] is! String) {
      throw const GroupServiceError('Davet kodu geçersiz veya iptal edilmiş.');
    }

    final groupId = invite['groupId'] as String;
    final groupRef = _groups.doc(groupId);
    final userGroupRef = _userGroups(user.uid).doc(groupId);
    final existingMembership = await userGroupRef.get();
    if (existingMembership.exists) {
      return JoinedGroup(
        id: groupId,
        name:
            existingMembership.data()?['name'] as String? ??
            invite['groupName'] as String,
      );
    }

    final batch = _firestore.batch();
    batch.update(groupRef, {
      'memberUids': FieldValue.arrayUnion([user.uid]),
    });
    batch.set(groupRef.collection('members').doc(user.uid), {
      'displayName': displayName,
      'role': 'member',
      'joinedAt': FieldValue.serverTimestamp(),
      'inviteCode': normalizedCode,
    });
    batch.set(groupRef.collection('profiles').doc(user.uid), {
      'displayName': displayName,
      'role': 'member',
      'joinedAt': FieldValue.serverTimestamp(),
      'ratingTotal': 0,
      'ratingCount': 0,
    });
    batch.set(userGroupRef, {
      'groupId': groupId,
      'name': invite['groupName'],
      'role': 'member',
      'joinedAt': FieldValue.serverTimestamp(),
    });
    batch.delete(groupRef.collection('previews').doc(user.uid));
    await batch.commit();
    return JoinedGroup(id: groupId, name: invite['groupName'] as String);
  }

  Future<GroupPreview> previewGroup({
    required User user,
    required String code,
  }) async {
    final normalizedCode = code.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(normalizedCode)) {
      throw const GroupServiceError('Davet kodu geçerli görünmüyor.');
    }

    final inviteSnapshot = await _firestore
        .collection('invites')
        .doc(normalizedCode)
        .get();
    final invite = inviteSnapshot.data();
    if (inviteSnapshot.exists != true ||
        invite == null ||
        invite['active'] != true ||
        invite['groupId'] is! String ||
        invite['groupName'] is! String) {
      throw const GroupServiceError('Davet kodu geçersiz veya iptal edilmiş.');
    }
    if (invite['previewEnabled'] != true) {
      throw const GroupServiceError(
        'Bu eski davet kodu ekip önizlemesini desteklemiyor. '
        'Grup sahibinden yeni bir kod isteyin.',
      );
    }

    final groupId = invite['groupId'] as String;
    await _groups.doc(groupId).collection('previews').doc(user.uid).set({
      'inviteCode': normalizedCode,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return GroupPreview(
      id: groupId,
      name: invite['groupName'] as String,
      inviteCode: normalizedCode,
    );
  }

  Future<void> clearGroupPreview({
    required User user,
    required String groupId,
  }) => _groups.doc(groupId).collection('previews').doc(user.uid).delete();

  Future<void> ensureMemberProfiles(String groupId) async {
    final membershipSnapshot = await _memberships(groupId).get();
    final profileSnapshot = await _profiles(groupId).get();
    final existingProfileIds = profileSnapshot.docs
        .map((profile) => profile.id)
        .toSet();
    final missingProfiles = membershipSnapshot.docs
        .where((member) => !existingProfileIds.contains(member.id))
        .toList();

    for (var start = 0; start < missingProfiles.length; start += 450) {
      final batch = _firestore.batch();
      final end = min(start + 450, missingProfiles.length);
      for (final member in missingProfiles.sublist(start, end)) {
        final data = member.data();
        batch.set(_profiles(groupId).doc(member.id), {
          'displayName': data['displayName'],
          'role': data['role'],
          'joinedAt': data['joinedAt'],
          'ratingTotal': 0,
          'ratingCount': 0,
        });
      }
      await batch.commit();
    }
  }

  Future<void> addTask({
    required String groupId,
    required String title,
    required int effortPoints,
  }) async {
    final taskTitle = title.trim();
    if (taskTitle.isEmpty || taskTitle.length > 100) {
      throw const GroupServiceError('Görev adı 1-100 karakter olmalı.');
    }
    if (effortPoints < 1 || effortPoints > 5) {
      throw const GroupServiceError('Efor puanı 1-5 arasında olmalı.');
    }
    await _groups.doc(groupId).collection('tasks').add({
      'title': taskTitle,
      'turn': 0,
      'completedCount': 0,
      'effortPoints': effortPoints,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteTask({required String groupId, required String taskId}) =>
      _groups.doc(groupId).collection('tasks').doc(taskId).delete();

  Future<void> updateTaskEffort({
    required String groupId,
    required String taskId,
    required int effortPoints,
  }) async {
    if (effortPoints < 1 || effortPoints > 5) {
      throw const GroupServiceError('Efor puanı 1-5 arasında olmalı.');
    }
    await _groups.doc(groupId).collection('tasks').doc(taskId).update({
      'effortPoints': effortPoints,
    });
  }

  Future<void> rateMember({
    required User user,
    required String groupId,
    required String memberUid,
    required int rating,
  }) async {
    if (rating < 1 || rating > 5) {
      throw const GroupServiceError('Puan 1-5 yıldız arasında olmalı.');
    }
    if (memberUid == user.uid) {
      throw const GroupServiceError('Kendinize puan veremezsiniz.');
    }

    final profileRef = _profiles(groupId).doc(memberUid);
    final ratingRef = profileRef.collection('ratings').doc(user.uid);
    await _firestore.runTransaction((transaction) async {
      final profileSnapshot = await transaction.get(profileRef);
      final ratingSnapshot = await transaction.get(ratingRef);
      if (!profileSnapshot.exists) {
        throw const GroupServiceError('Bu grup üyesi artık bulunamıyor.');
      }

      final profile = profileSnapshot.data()!;
      final ratingTotal = profile['ratingTotal'];
      final ratingCount = profile['ratingCount'];
      if (ratingTotal is! int || ratingCount is! int) {
        throw const GroupServiceError('Üye puan verileri okunamadı.');
      }

      final previousRating = ratingSnapshot.data()?['value'];
      if (ratingSnapshot.exists && previousRating is! int) {
        throw const GroupServiceError('Önceki üye puanı geçersiz.');
      }
      final previousValue = previousRating as int? ?? 0;
      transaction.update(profileRef, {
        'ratingTotal': ratingTotal + rating - previousValue,
        'ratingCount': ratingCount + (ratingSnapshot.exists ? 0 : 1),
      });

      if (ratingSnapshot.exists) {
        transaction.update(ratingRef, {
          'value': rating,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        transaction.set(ratingRef, {
          'value': rating,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Future<String> completeTask({
    required User user,
    required String groupId,
    required String taskId,
  }) async {
    final groupRef = _groups.doc(groupId);
    final taskRef = groupRef.collection('tasks').doc(taskId);
    final historyRef = groupRef.collection('history').doc();

    return _firestore.runTransaction((transaction) async {
      final groupSnapshot = await transaction.get(groupRef);
      final taskSnapshot = await transaction.get(taskRef);
      if (!groupSnapshot.exists || !taskSnapshot.exists) {
        throw const GroupServiceError('Grup veya görev artık bulunamıyor.');
      }

      final group = groupSnapshot.data()!;
      final task = taskSnapshot.data()!;
      final memberUids = List<String>.from(group['memberUids'] as List);
      if (memberUids.isEmpty || !memberUids.contains(user.uid)) {
        throw const GroupServiceError('Bu gruba erişiminiz yok.');
      }
      final currentTurn = task['turn'] as int;
      final completedMemberUid = memberUids[currentTurn % memberUids.length];
      final nextTurn = (currentTurn + 1) % memberUids.length;

      transaction.update(taskRef, {
        'turn': nextTurn,
        'completedCount': (task['completedCount'] as int) + 1,
      });
      transaction.set(historyRef, {
        'taskId': taskId,
        'taskTitle': task['title'],
        'memberUid': completedMemberUid,
        'completedByUid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return completedMemberUid;
    });
  }

  Future<String> createInvite({
    required User user,
    required String groupId,
  }) async {
    final groupRef = _groups.doc(groupId);
    final groupSnapshot = await groupRef.get();
    final group = groupSnapshot.data();
    if (!groupSnapshot.exists ||
        group == null ||
        group['ownerUid'] != user.uid) {
      throw const GroupServiceError(
        'Yalnızca grup sahibi davet oluşturabilir.',
      );
    }

    await ensureMemberProfiles(groupId);
    final code = createSecureInviteCode();
    await _firestore.collection('invites').doc(code).set({
      'groupId': groupId,
      'groupName': group['name'],
      'createdBy': user.uid,
      'active': true,
      'previewEnabled': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return code;
  }

  Future<void> revokeInvite({
    required User user,
    required String groupId,
    required String code,
  }) async {
    final groupSnapshot = await _groups.doc(groupId).get();
    if (groupSnapshot.data()?['ownerUid'] != user.uid) {
      throw const GroupServiceError(
        'Yalnızca grup sahibi davetleri iptal edebilir.',
      );
    }
    await _firestore.collection('invites').doc(code).update({
      'active': false,
      'revokedAt': FieldValue.serverTimestamp(),
    });
  }
}
