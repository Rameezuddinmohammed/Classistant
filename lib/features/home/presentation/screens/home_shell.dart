import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';

class HomeShell extends StatelessWidget {
  final Widget child;

  const HomeShell({super.key, required this.child});

  int _getSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    switch (location) {
      case '/today':
        return 0;
      case '/timetable':
        return 1;
      case '/attendance':
        return 2;
      case '/assignments':
        return 3;
      case '/resources':
        return 4;
      default:
        return 0;
    }
  }

  void _onItemTapped(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/today');
        break;
      case 1:
        context.go('/timetable');
        break;
      case 2:
        context.go('/attendance');
        break;
      case 3:
        context.go('/assignments');
        break;
      case 4:
        context.go('/resources');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedIndex = _getSelectedIndex(context);

    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.backgroundSecondaryDark
              : AppColors.backgroundSecondaryLight,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? AppColors.borderSubtleDark
                  : AppColors.borderSubtleLight,
              width: 0.5,
            ),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(
                  child: _NavItem(
                    icon: Icons.today_rounded,
                    label: 'Today',
                    isSelected: selectedIndex == 0,
                    onTap: () => _onItemTapped(context, 0),
                    isDark: isDark,
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.calendar_month_rounded,
                    label: 'Schedule',
                    isSelected: selectedIndex == 1,
                    onTap: () => _onItemTapped(context, 1),
                    isDark: isDark,
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.fact_check_rounded,
                    label: 'Attend',
                    isSelected: selectedIndex == 2,
                    onTap: () => _onItemTapped(context, 2),
                    isDark: isDark,
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.assignment_rounded,
                    label: 'Tasks',
                    isSelected: selectedIndex == 3,
                    onTap: () => _onItemTapped(context, 3),
                    isDark: isDark,
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.folder_rounded,
                    label: 'Files',
                    isSelected: selectedIndex == 4,
                    onTap: () => _onItemTapped(context, 4),
                    isDark: isDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isDark;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final selectedColor =
        isDark ? AppColors.accentPrimaryDark : AppColors.accentPrimary;
    final unselectedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? selectedColor.withOpacity(0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 24,
              color: isSelected ? selectedColor : unselectedColor,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? selectedColor : unselectedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
