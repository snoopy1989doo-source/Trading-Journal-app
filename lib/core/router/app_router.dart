import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_providers.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/shell/app_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final user = ref.watch(currentUserProvider);

  return GoRouter(
    initialLocation: '/dashboard',
    redirect: (context, state) {
      final isLoggingIn = state.matchedLocation == '/auth';
      if (user == null && !isLoggingIn) {
        return '/auth';
      }
      if (user != null && isLoggingIn) {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const MilestonePlaceholderScreen(
                  icon: Icons.dashboard_rounded,
                  title: 'ภาพรวมพอร์ต (พร้อมต่อยอด M6)',
                  subtitle:
                      'M1 ติดตั้งฐาน Flutter + Supabase Auth + RLS + Design System เสร็จแล้ว ขั้นถัดไปคือ M2 โมดูลสถิติและ Unit Test',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/trades',
                builder: (context, state) => const MilestonePlaceholderScreen(
                  icon: Icons.receipt_long_rounded,
                  title: 'รายการไม้เทรด (M4)',
                  subtitle: 'เปิดไม้ ขยับ SL/BE แบ่งปิด TP1–TP3 และบันทึกแท็กความผิดพลาด',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/calendar',
                builder: (context, state) => const MilestonePlaceholderScreen(
                  icon: Icons.calendar_month_rounded,
                  title: 'ปฏิทินกำไรขาดทุน (M6)',
                  subtitle: 'สรุป P&L รายวัน รายสัปดาห์ และรายเดือนตามเวลาไทย',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                builder: (context, state) => const MilestonePlaceholderScreen(
                  icon: Icons.tune_rounded,
                  title: 'บัญชีและตั้งค่า (M3 / M5 / M7)',
                  subtitle: 'จัดการบัญชี เงินเข้า-ออก กฎหยุดเทรด แท็ก สินทรัพย์ และส่งออก CSV/JSON',
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
