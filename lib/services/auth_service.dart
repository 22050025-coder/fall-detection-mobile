// -*- coding: utf-8 -*-
// Dịch vụ xác thực tài khoản gia đình (Firebase Authentication + Phân quyền 1 Admin / nhiều Member trên RTDB)

import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class FamilyUserProfile {
  final String uid;
  final String username;
  final String email;
  final String role; // 'admin' hoặc 'member'
  final String phoneSos;

  const FamilyUserProfile({
    required this.uid,
    required this.username,
    required this.email,
    required this.role,
    required this.phoneSos,
  });

  bool get isAdmin => role == 'admin';
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();

  User? get currentUser => _auth.currentUser;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  /// Đăng ký tài khoản mới. Người đăng ký đầu tiên của gia đình tự động là 'admin',
  /// tất cả tài khoản đăng ký sau tự động là 'member'.
  Future<FamilyUserProfile> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final cleanEmail = email.trim();
    final cleanName = displayName.trim().isEmpty
        ? cleanEmail.split('@').first
        : displayName.trim();

    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw Exception('Không thể khởi tạo tài khoản.');
      }

      await user.updateDisplayName(cleanName);

      // Dùng Transaction để đảm bảo chỉ có DUY NHẤT 1 tài khoản Admin cho gia đình
      String assignedRole = 'member';
      try {
        final txResult = await _dbRef
            .child('family_config/admin_uid')
            .runTransaction((Object? currentData) {
          if (currentData == null || currentData.toString().trim().isEmpty) {
            return Transaction.success(user.uid);
          }
          return Transaction.abort();
        });
        if (txResult.committed &&
            txResult.snapshot.value?.toString() == user.uid) {
          assignedRole = 'admin';
        }
      } catch (e) {
        debugPrint('[Auth] Khong the kiem tra admin_uid transaction: $e');
      }

      final profileData = {
        'user_uid': user.uid,
        'username': cleanName,
        'email': cleanEmail,
        'phone_sos': '',
        'role': assignedRole,
        'created_at': DateTime.now().toIso8601String(),
      };

      await _dbRef.child('guardian_users').child(user.uid).set(profileData);
      await _syncDeviceToken(user.uid);

      return FamilyUserProfile(
        uid: user.uid,
        username: cleanName,
        email: cleanEmail,
        role: assignedRole,
        phoneSos: '',
      );
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  /// Đăng nhập bằng Email & Mật khẩu
  Future<FamilyUserProfile> login({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw Exception('Đăng nhập thất bại.');
      }
      await _syncDeviceToken(user.uid);
      return await fetchCurrentProfile();
    } on FirebaseAuthException catch (e) {
      throw Exception(_mapAuthError(e));
    }
  }

  /// Lấy hồ sơ và vai trò (admin / member) của tài khoản đang đăng nhập
  Future<FamilyUserProfile> fetchCurrentProfile() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Chưa đăng nhập.');
    }

    String role = 'member';
    String username = user.displayName ?? user.email?.split('@').first ?? 'Thành viên';
    String phoneSos = '';

    try {
      final snap = await _dbRef
          .child('guardian_users')
          .child(user.uid)
          .get()
          .timeout(const Duration(seconds: 4));

      if (snap.exists && snap.value is Map) {
        final map = Map<String, dynamic>.from(snap.value as Map);
        role = (map['role']?.toString() == 'admin') ? 'admin' : 'member';
        final dbName = map['username']?.toString().trim() ?? '';
        if (dbName.isNotEmpty) username = dbName;
        phoneSos = map['phone_sos']?.toString().trim() ?? '';
      } else {
        // Trường hợp tài khoản tạo trực tiếp trên Firebase Console chưa có nhánh guardian_users
        final adminSnap = await _dbRef
            .child('family_config/admin_uid')
            .get()
            .timeout(const Duration(seconds: 3));
        if (adminSnap.value?.toString() == user.uid) {
          role = 'admin';
        }
        await _dbRef.child('guardian_users').child(user.uid).set({
          'user_uid': user.uid,
          'username': username,
          'email': user.email ?? '',
          'phone_sos': phoneSos,
          'role': role,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (e) {
      debugPrint('[Auth] Loi doc profile tu RTDB: $e');
    }

    return FamilyUserProfile(
      uid: user.uid,
      username: username,
      email: user.email ?? '',
      role: role,
      phoneSos: phoneSos,
    );
  }

  /// Lưu SĐT khẩn cấp cá nhân lên hồ sơ người dùng (đồng bộ thêm cùng SharedPreferences)
  Future<void> updateMyPhoneSos(String phone) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await _dbRef.child('guardian_users').child(user.uid).update({
        'phone_sos': phone.trim(),
      });
    } catch (e) {
      debugPrint('[Auth] Loi luu phone_sos: $e');
    }
  }

  /// Lưu FCM Token vào nhánh /device_tokens/{uid} khớp với sơ đồ ERD
  Future<void> _syncDeviceToken(String uid) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _dbRef.child('device_tokens').child(uid).set({
          'user_uid': uid,
          'device_id': 'flask_home_cam',
          'fcm_token': token,
          'platform': defaultTargetPlatform.name,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
    } catch (e) {
      debugPrint('[Auth] Khong dong bo duoc device_token: $e');
    }
  }

  /// Đăng xuất và hủy nhận cảnh báo FCM trên thiết bị hiện tại
  Future<void> logout() async {
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic('fall_alerts');
    } catch (e) {
      debugPrint('[Auth] Loi huy topic FCM: $e');
    }
    await _auth.signOut();
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Địa chỉ email không hợp lệ.';
      case 'user-disabled':
        return 'Tài khoản này đã bị vô hiệu hóa.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email hoặc mật khẩu không chính xác.';
      case 'email-already-in-use':
        return 'Email này đã được đăng ký tài khoản.';
      case 'weak-password':
        return 'Mật khẩu quá yếu (cần tối thiểu 6 ký tự).';
      case 'network-request-failed':
        return 'Không có kết nối mạng. Vui lòng kiểm tra Internet.';
      case 'operation-not-allowed':
        return 'Chưa bật đăng nhập Email/Password trên Firebase Console.';
      default:
        return e.message ?? 'Lỗi xác thực (${e.code}).';
    }
  }
}
