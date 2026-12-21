import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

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

  CollectionReference<Map<String, dynamic>> _userGroups(String uid) =>
      _firestore.collection('users').doc(uid).collection('groups');

  Stream<QuerySnapshot<Map<String, dynamic>>> watchUserGroups(String uid) =>
      _userGroups(uid).orderBy('joinedAt').snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchGroup(String groupId) =>
      _groups.doc(groupId).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMembers(String groupId) =>
      _groups
          .doc(groupId)
          .collection('members')
          .orderBy('joinedAt')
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
    batch.set(userGroupRef, {
      'groupId': groupId,
      'name': invite['groupName'],
      'role': 'member',
      'joinedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    return JoinedGroup(id: groupId, name: invite['groupName'] as String);
  }

  Future<void> addTask({required String groupId, required String title}) async {
    final taskTitle = title.trim();
    if (taskTitle.isEmpty || taskTitle.length > 100) {
      throw const GroupServiceError('Görev adı 1-100 karakter olmalı.');
    }
    await _groups.doc(groupId).collection('tasks').add({
      'title': taskTitle,
      'turn': 0,
      'completedCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteTask({required String groupId, required String taskId}) =>
      _groups.doc(groupId).collection('tasks').doc(taskId).delete();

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

    final code = createSecureInviteCode();
    await _firestore.collection('invites').doc(code).set({
      'groupId': groupId,
      'groupName': group['name'],
      'createdBy': user.uid,
      'active': true,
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
