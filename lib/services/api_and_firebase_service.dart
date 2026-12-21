// -*- coding: utf-8 -*-
// Dịch vụ kết nối Firebase Realtime Database, FCM, Flask REST API & Gửi tin nhắn SMS/Gọi khẩn cấp

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/fall_event.dart';

class ApiAndFirebaseService {
  static const String _prefServerUrlKey = 'flask_server_url';
  static const String _prefEmergencyPhoneKey = 'emergency_phone';

  static String serverBaseUrl = 'http://192.168.1.15:5000';
  static String emergencyPhone = '';

  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  /// Đọc địa chỉ IP Server & Số điện thoại khẩn cấp (ưu tiên tự lấy IP Wi-Fi mới nhất từ Firebase)
  static Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_prefServerUrlKey) ?? 'http://192.168.1.37:5000';
    serverBaseUrl = savedUrl;
    final savedPhone = prefs.getString(_prefEmergencyPhoneKey) ?? '';
    emergencyPhone = (savedPhone == '115') ? '' : savedPhone;

    // Tự động lấy địa chỉ IP Wi-Fi mới nhất do Laptop đẩy lên Firebase
    try {
      final snap = await FirebaseDatabase.instance
          .ref('system_status/server_url')
          .get()
          .timeout(const Duration(seconds: 3));
      final cloudUrl = snap.value?.toString().trim() ?? '';
      if (cloudUrl.startsWith('http://') || cloudUrl.startsWith('https://')) {
        serverBaseUrl = cloudUrl.endsWith('/') ? cloudUrl.substring(0, cloudUrl.length - 1) : cloudUrl;
        await prefs.setString(_prefServerUrlKey, serverBaseUrl);
      }
    } catch (e) {
      debugPrint('[AutoIP] Su dung IP luu cuc bo: $serverBaseUrl');
    }
  }

  /// Lưu địa chỉ IP Server & Số điện thoại mới mà không cần tạo lại file APK
  static Future<void> saveSettings(String newUrl, String newPhone) async {
    String cleaned = newUrl.trim();
    if (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    serverBaseUrl = cleaned;
    emergencyPhone = newPhone.trim();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefServerUrlKey, serverBaseUrl);
    await prefs.setString(_prefEmergencyPhoneKey, emergencyPhone);
  }

  /// Gửi tin nhắn SMS khẩn cấp từ điện thoại tới người thân
  Future<bool> sendEmergencySMS({String? customMessage}) async {
    if (emergencyPhone.trim().isEmpty) return false;
    final body = customMessage ??
        'CANH BAO KHAN CAP! He thong AI phat hien nguoi nha bi TE NGA. Vui long kiem tra va ho tro ngay!';
    final Uri smsUri = Uri(
      scheme: 'sms',
      path: emergencyPhone,
      queryParameters: <String, String>{'body': body},
    );
    try {
      return await launchUrl(smsUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[SMS] Lỗi mở ứng dụng tin nhắn: $e');
      return false;
    }
  }

  /// Gọi điện thoại khẩn cấp tới số người thân
  Future<bool> makeEmergencyCall() async {
    if (emergencyPhone.trim().isEmpty) return false;
    final Uri telUri = Uri(scheme: 'tel', path: emergencyPhone);
    try {
      return await launchUrl(telUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[CALL] Lỗi mở ứng dụng gọi điện: $e');
      return false;
    }
  }

  /// Đăng ký nhận thông báo đẩy (Push Notification) từ topic 'fall_alerts'
  Future<void> initFCMNotifications({
    required Function(RemoteMessage) onForegroundMessage,
  }) async {
    NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      criticalAlert: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      await _messaging.subscribeToTopic('fall_alerts');
      debugPrint('[FCM] Đã đăng ký nhận cảnh báo từ topic: fall_alerts');
    }

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      onForegroundMessage(message);
    });
  }

  /// Lắng nghe trạng thái cảnh báo thời gian thực từ nhánh /system_status trên Firebase
  Stream<DatabaseEvent> watchSystemStatus() {
    return _dbRef.child('system_status').onValue;
  }

  /// Lắng nghe danh sách lịch sử sự kiện té ngã từ nhánh /fall_events trên Firebase
  Stream<List<FallEvent>> watchFallEvents() {
    return _dbRef.child('fall_events').onValue.map((event) {
      final List<FallEvent> list = [];
      final data = event.snapshot.value;
      if (data is Map) {
        data.forEach((key, value) {
          if (value is Map) {
            list.add(FallEvent.fromJson(Map<String, dynamic>.from(value)));
          }
        });
      }
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  /// Tạo Header xác thực chứa Firebase ID Token (JWT) khi gọi REST API trên Flask Server
  Future<Map<String, String>> _buildAuthHeaders({bool jsonBody = false}) async {
    final headers = <String, String>{};
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    } catch (e) {
      debugPrint('[AuthHeader] Không lấy được Firebase ID Token: $e');
    }
    return headers;
  }

  /// Xác nhận an toàn và tắt còi báo động (đồng bộ cả Flask Server & Firebase)
  Future<bool> acknowledgeAlarm() async {
    try {
      await _dbRef.child('system_status').update({
        'is_fall': false,
        'acknowledged_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('[Firebase] Lỗi cập nhật trạng thái an toàn: $e');
    }

    try {
      final headers = await _buildAuthHeaders();
      final res = await http
          .post(Uri.parse('$serverBaseUrl/api/ack_alarm'), headers: headers)
          .timeout(const Duration(seconds: 4));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[API] Không kết nối được Flask LAN, đã tắt trên Firebase: $e');
      return true;
    }
  }

  /// Ghép đường dẫn ảnh chụp hiện trường đầy đủ từ Flask Server
  static String resolveSnapshotUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return '$serverBaseUrl$path';
  }

  // =============================================================
  // CÁC HÀM QUẢN TRỊ CHỈ DÀNH CHO TÀI KHOẢN ADMIN CỦA GIA ĐÌNH
  // =============================================================

  /// [Admin] Cập nhật địa chỉ IP Flask Server lên Firebase để cả gia đình tự đồng bộ
  Future<bool> updateServerUrlOnCloud(String newUrl) async {
    String cleaned = newUrl.trim();
    if (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
      return false;
    }
    try {
      await _dbRef.child('system_status').update({
        'server_url': cleaned,
        'server_online_at': DateTime.now().toIso8601String(),
      });
      await saveSettings(cleaned, emergencyPhone);
      return true;
    } catch (e) {
      debugPrint('[Admin] Loi cap nhat server_url len Firebase: $e');
      return false;
    }
  }

  /// [Admin] Đổi nguồn Camera (0: Laptop, 1: Webcam USB) trực tiếp trên Flask Server
  Future<bool> switchCamera(int camIndex) async {
    try {
      final headers = await _buildAuthHeaders(jsonBody: true);
      final res = await http
          .post(
            Uri.parse('$serverBaseUrl/api/set_source'),
            headers: headers,
            body: jsonEncode({'type': 'webcam', 'cam_index': camIndex}),
          )
          .timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[Admin] Loi doi Camera qua Flask API: $e');
      return false;
    }
  }

  /// [Admin] Xóa 1 sự kiện té ngã khỏi lịch sử Firebase Realtime Database
  Future<bool> deleteFallEvent(String eventId) async {
    if (eventId.trim().isEmpty) return false;
    try {
      await _dbRef.child('fall_events').child(eventId).remove();
      return true;
    } catch (e) {
      debugPrint('[Admin] Loi xoa su kien $eventId: $e');
      return false;
    }
  }

  /// [Admin] Xóa toàn bộ lịch sử sự kiện té ngã trên Firebase Realtime Database
  Future<bool> clearAllFallEvents() async {
    try {
      await _dbRef.child('fall_events').remove();
      return true;
    } catch (e) {
      debugPrint('[Admin] Loi xoa toan bo lich su: $e');
      return false;
    }
  }
}
