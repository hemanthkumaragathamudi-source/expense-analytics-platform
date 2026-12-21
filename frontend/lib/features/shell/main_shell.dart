import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/sync/app_data_sync.dart';

class _NavDestination {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

class MainShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  final AppDataSync? dataSync;

  const MainShell({
    super.key,
    required this.navigationShell,
    this.dataSync,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const List<_NavDestination> _destinations = [
    _NavDestination(
      icon: Icons.home_outlined,
      activeIcon: Icons.home,
      label: 'Home',
    ),
    _NavDestination(
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long,
      label: 'Transactions',
    ),
    _NavDestination(
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet,
      label: 'Budgets',
    ),
    _NavDestination(
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart,
      label: 'Analytics',
    ),
    _NavDestination(
      icon: Icons.person_outline,
      activeIcon: Icons.person,
      label: 'Profile',
    ),
  ];

  AppDataSync get _sync => widget.dataSync ?? AppDataSync.instance;

  @override
  void initState() {
    super.initState();
    _sync.initActiveTab(widget.navigationShell.currentIndex);
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newIndex = widget.navigationShell.currentIndex;
    if (oldWidget.navigationShell.currentIndex != newIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _sync.setActiveTab(newIndex);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navTheme = theme.bottomNavigationBarTheme;
    final backgroundColor = navTheme.backgroundColor ?? theme.colorScheme.surface;
    final selectedColor = navTheme.selectedItemColor ?? theme.colorScheme.primary;
    final unselectedColor =
        navTheme.unselectedItemColor ?? theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: Material(
        color: backgroundColor,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: theme.colorScheme.outlineVariant, width: 1),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 64,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: List.generate(_destinations.length, (index) {
                  final dest = _destinations[index];
                  final isSelected = index == widget.navigationShell.currentIndex;
                  final color = isSelected ? selectedColor : unselectedColor;

                  return Expanded(
                    child: Semantics(
                      selected: isSelected,
                      button: true,
                      label: '${dest.label}, Tab ${index + 1} of ${_destinations.length}',
                      child: InkWell(
                        onTap: () {
                          widget.navigationShell.goBranch(
                            index,
                            initialLocation: index == widget.navigationShell.currentIndex,
                          );
                          _sync.setActiveTab(index);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSelected ? dest.activeIcon : dest.icon,
                                color: color,
                                size: 22,
                              ),
                              const SizedBox(height: 4),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    dest.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                      color: color,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
