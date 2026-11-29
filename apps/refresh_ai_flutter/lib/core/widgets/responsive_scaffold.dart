import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/core/widgets/connection_banner.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_brand_mark.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class ResponsiveShellScaffold extends ConsumerWidget {
  const ResponsiveShellScaffold({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  int _mobileTabIndex() {
    if (location.startsWith('/history')) return 1;
    if (location.startsWith('/memory')) return 2;
    if (location.startsWith('/tools')) return 3;
    if (location.startsWith('/profile') ||
        location.startsWith('/settings') ||
        location.startsWith('/usage') ||
        location.startsWith('/devices')) {
      return 4;
    }
    return 0;
  }

  void _onMobileTabTap(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/chat');
        break;
      case 1:
        context.go('/history');
        break;
      case 2:
        context.go('/memory');
        break;
      case 3:
        context.go('/tools');
        break;
      case 4:
        context.go('/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = RefreshAiPalette.of(context);
    final health = ref.watch(backendHealthControllerProvider);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppSpacing.desktopBreakpoint;

    return PopScope(
      canPop: location == '/chat',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && location != '/chat') {
          if (location.startsWith('/settings') ||
              location.startsWith('/usage') ||
              location.startsWith('/devices')) {
            context.go('/profile');
          } else {
            context.go('/chat');
          }
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: isDesktop,
          child: Column(
            children: <Widget>[
              ConnectionBanner(
                status: health,
                onRetry: () =>
                    ref.read(backendHealthControllerProvider.notifier).checkHealth(),
                onConfigureEndpoint: AppConfig.allowCustomEndpointEditing
                    ? () => context.go('/settings')
                    : null,
              ),
              Expanded(
                child: isDesktop
                    ? Row(
                        children: <Widget>[
                          _DesktopSidebar(location: location),
                          VerticalDivider(width: 1, color: palette.borderHairline),
                          Expanded(child: child),
                        ],
                      )
                    : child,
              ),
            ],
          ),
        ),
        bottomNavigationBar: isDesktop
            ? null
            : NavigationBar(
                selectedIndex: _mobileTabIndex(),
                backgroundColor: palette.bgSecondary,
                indicatorColor: palette.accentTint,
                onDestinationSelected: (idx) => _onMobileTabTap(context, idx),
                destinations: const <NavigationDestination>[
                  NavigationDestination(
                    icon: Icon(Icons.chat_bubble_outline_rounded),
                    selectedIcon: Icon(Icons.chat_bubble_rounded),
                    label: 'Chat',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.history_rounded),
                    label: 'History',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.psychology_outlined),
                    selectedIcon: Icon(Icons.psychology_rounded),
                    label: 'Memory',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.build_outlined),
                    selectedIcon: Icon(Icons.build_rounded),
                    label: 'Tools',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline_rounded),
                    selectedIcon: Icon(Icons.person_rounded),
                    label: 'Profile',
                  ),
                ],
              ),
      ),
    );
  }
}

class _DesktopSidebar extends ConsumerWidget {
  const _DesktopSidebar({required this.location});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = RefreshAiPalette.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final collapsed = settings.sidebarCollapsed;
    final convState = ref.watch(conversationsControllerProvider);
    final auth = ref.watch(authControllerProvider);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: collapsed ? 76 : AppSpacing.sidebarWidth,
      child: Material(
        color: palette.bgSecondary,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showExpanded = !collapsed && constraints.maxWidth >= 200;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.s12),
                  child: showExpanded
                      ? Row(
                          children: <Widget>[
                            const RefreshAiBrandMark(size: 30),
                            const SizedBox(width: AppSpacing.s8),
                            Expanded(
                              child: Text(
                                AppConfig.appName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.sectionHeading.copyWith(
                                  letterSpacing: 1.0,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Collapse sidebar',
                              icon: const Icon(Icons.chevron_left_rounded, size: 20),
                              onPressed: () => ref
                                  .read(settingsControllerProvider.notifier)
                                  .toggleSidebarCollapsed(),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const RefreshAiBrandMark(size: 28),
                            const SizedBox(height: AppSpacing.s4),
                            IconButton(
                              tooltip: 'Expand sidebar',
                              icon: const Icon(Icons.chevron_right_rounded, size: 20),
                              onPressed: () => ref
                                  .read(settingsControllerProvider.notifier)
                                  .toggleSidebarCollapsed(),
                            ),
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
                  child: !showExpanded
                      ? IconButton.filled(
                          tooltip: 'New Chat',
                          onPressed: () {
                            ref
                                .read(chatControllerProvider.notifier)
                                .startNewConversation();
                            context.go('/chat');
                          },
                          icon: const Icon(Icons.add_rounded),
                        )
                      : FilledButton.icon(
                          onPressed: () {
                            ref
                                .read(chatControllerProvider.notifier)
                                .startNewConversation();
                            context.go('/chat');
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('New Chat'),
                        ),
                ),
                const SizedBox(height: AppSpacing.s12),
                _SidebarNavTile(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Chat',
                  selected: location == '/chat' || location.startsWith('/chat/'),
                  collapsed: !showExpanded,
                  onTap: () => context.go('/chat'),
                ),
                _SidebarNavTile(
                  icon: Icons.history_rounded,
                  label: 'History',
                  selected: location.startsWith('/history'),
                  collapsed: !showExpanded,
                  onTap: () => context.go('/history'),
                ),
                _SidebarNavTile(
                  icon: Icons.psychology_outlined,
                  label: 'Memory',
                  selected: location.startsWith('/memory'),
                  collapsed: !showExpanded,
                  onTap: () => context.go('/memory'),
                ),
                _SidebarNavTile(
                  icon: Icons.build_outlined,
                  label: 'Tools',
                  selected: location.startsWith('/tools'),
                  collapsed: !showExpanded,
                  onTap: () => context.go('/tools'),
                ),
                _SidebarNavTile(
                  icon: Icons.bar_chart_rounded,
                  label: 'Usage',
                  selected: location.startsWith('/usage'),
                  collapsed: !showExpanded,
                  onTap: () => context.go('/usage'),
                ),
                _SidebarNavTile(
                  icon: Icons.tune_rounded,
                  label: 'Settings',
                  selected: location.startsWith('/settings'),
                  collapsed: !showExpanded,
                  onTap: () => context.go('/settings'),
                ),
                if (showExpanded) ...<Widget>[
                  const Divider(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                    child: Text(
                      'RECENT CHATS',
                      style: AppTypography.caption.copyWith(
                        color: palette.textMuted,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                      itemCount: convState.items.length,
                      itemBuilder: (context, idx) {
                        final conv = convState.items[idx];
                        final active = location == '/chat/${conv.id}';
                        return ListTile(
                          dense: true,
                          selected: active,
                          selectedTileColor: palette.accentTint,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          title: Text(
                            conv.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.label.copyWith(
                              color: active
                                  ? palette.textPrimary
                                  : palette.textSecondary,
                            ),
                          ),
                          onTap: () {
                            ref
                                .read(chatControllerProvider.notifier)
                                .loadConversation(conv.id);
                            context.go('/chat/${conv.id}');
                          },
                        );
                      },
                    ),
                  ),
                ] else
                  const Spacer(),
                Divider(height: 1, color: palette.borderHairline),
                if (showExpanded)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: palette.accentTint,
                      child: Text(
                        _avatarInitial(auth.user?.displayName, auth.user?.email),
                        style: AppTypography.caption.copyWith(color: palette.accent),
                      ),
                    ),
                    title: Text(
                      (auth.user?.displayName?.trim().isNotEmpty ?? false)
                          ? auth.user!.displayName!
                          : ((auth.user?.email.trim().isNotEmpty ?? false)
                              ? auth.user!.email
                              : 'Profile'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.label.copyWith(color: palette.textPrimary),
                    ),
                    onTap: () => context.go('/profile'),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
                    child: IconButton(
                      tooltip: 'Profile',
                      onPressed: () => context.go('/profile'),
                      icon: CircleAvatar(
                        radius: 14,
                        backgroundColor: palette.accentTint,
                        child: Text(
                          _avatarInitial(auth.user?.displayName, auth.user?.email),
                          style: AppTypography.caption.copyWith(color: palette.accent),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SidebarNavTile extends StatelessWidget {
  const _SidebarNavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: 2),
      child: Material(
        color: selected ? palette.accentTint : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: collapsed ? 0 : 12,
              vertical: 10,
            ),
            child: Row(
              mainAxisAlignment:
                  collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: <Widget>[
                Icon(
                  icon,
                  size: 20,
                  color: selected ? palette.accent : palette.textSecondary,
                ),
                if (!collapsed) ...<Widget>[
                  const SizedBox(width: AppSpacing.s12),
                  Text(
                    label,
                    style: AppTypography.label.copyWith(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? palette.textPrimary : palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _avatarInitial(String? displayName, String? email) {
  final name = displayName?.trim() ?? '';
  if (name.isNotEmpty) return name.characters.first.toUpperCase();
  final addr = email?.trim() ?? '';
  if (addr.isNotEmpty) return addr.characters.first.toUpperCase();
  return 'R';
}
