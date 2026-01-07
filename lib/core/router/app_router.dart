import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/profile_setup_screen.dart';
import '../../features/classroom/presentation/screens/classroom_choice_screen.dart';
import '../../features/classroom/presentation/screens/create_classroom_screen.dart';
import '../../features/classroom/presentation/screens/join_classroom_screen.dart';
import '../../features/home/presentation/screens/home_shell.dart';
import '../../features/home/presentation/screens/today_screen.dart';
import '../../features/timetable/presentation/screens/timetable_screen.dart';
import '../../features/attendance/presentation/screens/attendance_screen.dart';
import '../../features/assignments/presentation/screens/assignments_screen.dart';
import '../../features/resources/presentation/screens/resources_screen.dart';
import '../../features/announcements/presentation/screens/announcements_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/members/presentation/screens/members_screen.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/splash',
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/profile-setup',
        builder: (context, state) => const ProfileSetupScreen(),
      ),
      GoRoute(
        path: '/classroom-choice',
        builder: (context, state) => const ClassroomChoiceScreen(),
      ),
      GoRoute(
        path: '/create-classroom',
        builder: (context, state) => const CreateClassroomScreen(),
      ),
      GoRoute(
        path: '/join-classroom',
        builder: (context, state) => const JoinClassroomScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/today',
            builder: (context, state) => const TodayScreen(),
          ),
          GoRoute(
            path: '/timetable',
            builder: (context, state) => const TimetableScreen(),
          ),
          GoRoute(
            path: '/attendance',
            builder: (context, state) => const AttendanceScreen(),
          ),
          GoRoute(
            path: '/assignments',
            builder: (context, state) => const AssignmentsScreen(),
          ),
          GoRoute(
            path: '/resources',
            builder: (context, state) => const ResourcesScreen(),
          ),
          GoRoute(
            path: '/announcements',
            builder: (context, state) => const AnnouncementsScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: '/members',
            builder: (context, state) => const MembersScreen(),
          ),
        ],
      ),
    ],
    redirect: (context, state) {
      final session = Supabase.instance.client.auth.currentSession;
      final isLoggedIn = session != null;
      final location = state.matchedLocation;

      // Allow splash to handle initial routing
      if (location == '/splash') return null;

      // Allow these routes without redirect
      final publicRoutes = ['/login', '/profile-setup', '/classroom-choice', '/create-classroom', '/join-classroom'];
      
      // If not logged in, redirect to login (unless already on login)
      if (!isLoggedIn) {
        return location == '/login' ? null : '/login';
      }

      // If logged in but on login page, redirect to today
      if (isLoggedIn && location == '/login') {
        return '/today';
      }

      return null;
    },
  );
});
