// -*- coding: utf-8 -*-
// 3. MÀN HÌNH LỊCH SỬ SỰ KIỆN (Có phân quyền Admin được xóa lịch sử, Member chỉ xem)

import 'package:flutter/material.dart';
import '../models/fall_event.dart';
import '../services/api_and_firebase_service.dart';
import 'event_detail_screen.dart';

class HistoryScreen extends StatelessWidget {
  final bool isAdmin;

  const HistoryScreen({super.key, this.isAdmin = false});

  Future<void> _confirmDeleteAll(
    BuildContext context,
    ApiAndFirebaseService service,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151C2C),
        title: const Text(
          'Xóa toàn bộ lịch sử?',
          style: TextStyle(color: Colors.white, fontSize: 16.5),
        ),
        content: const Text(
          'Hành động này sẽ xóa toàn bộ sự kiện té ngã trên Firebase Realtime Database và không thể hoàn tác.',
          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ok = await service.clearAllFallEvents();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Đã xóa toàn bộ lịch sử sự cố'
                  : 'Không thể xóa (kiểm tra quyền Admin trên Firebase)',
            ),
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteOne(
    BuildContext context,
    ApiAndFirebaseService service,
    FallEvent ev,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151C2C),
        title: const Text(
          'Xóa sự kiện này?',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Text(
          'Xóa bản ghi lúc ${ev.timestamp} (${ev.cameraSource})?',
          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ok = await service.deleteFallEvent(ev.eventId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok ? 'Đã xóa sự kiện' : 'Không thể xóa sự kiện này',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ApiAndFirebaseService service = ApiAndFirebaseService();

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F19),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Lịch sử sự kiện',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: 'Xóa toàn bộ lịch sử (Admin)',
              icon: const Icon(
                Icons.delete_sweep_outlined,
                color: Color(0xFFF87171),
                size: 23,
              ),
              onPressed: () => _confirmDeleteAll(context, service),
            ),
        ],
      ),
      body: StreamBuilder<List<FallEvent>>(
        stream: service.watchFallEvents(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }
          final events = snapshot.data ?? [];
          if (events.isEmpty) {
            return const Center(
              child: Text(
                'Chưa có lịch sử sự cố',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            itemCount: events.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final ev = events[index];
              final imgUrl =
                  ApiAndFirebaseService.resolveSnapshotUrl(ev.snapshotUrl);
              final memBytes = ev.decodedImageBytes;

              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EventDetailScreen(event: ev),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF151C2C),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 72,
                          height: 54,
                          color: const Color(0xFF0B0F19),
                          child: memBytes != null
                              ? Image.memory(memBytes, fit: BoxFit.cover)
                              : (imgUrl.isNotEmpty
                                  ? Image.network(
                                      imgUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.image_outlined,
                                        color: Color(0xFF475569),
                                        size: 22,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.videocam_outlined,
                                      color: Color(0xFF475569),
                                      size: 22,
                                    )),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEF4444)
                                        .withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Té ngã • ${ev.confidencePercent}',
                                    style: const TextStyle(
                                      color: Color(0xFFF87171),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              ev.cameraSource,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ev.timestamp,
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isAdmin)
                        IconButton(
                          tooltip: 'Xóa sự kiện',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Color(0xFFF87171),
                            size: 20,
                          ),
                          onPressed: () =>
                              _confirmDeleteOne(context, service, ev),
                        )
                      else
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF475569),
                          size: 20,
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
