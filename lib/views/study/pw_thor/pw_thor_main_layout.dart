import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/study_course_provider.dart';
import 'pw_thor_sidebar.dart';
import 'pw_thor_theme.dart';
import 'pw_thor_top_bar.dart';
import 'views/pw_thor_batches_view.dart';
import 'views/pw_thor_key_screen.dart';
import 'views/pw_thor_my_batches_view.dart';
import 'views/pw_thor_study_view.dart';

class PWThorMainLayout extends StatefulWidget {
  final PWThorTab initialTab;

  const PWThorMainLayout({
    super.key,
    this.initialTab = PWThorTab.batches,
  });

  @override
  State<PWThorMainLayout> createState() => _PWThorMainLayoutState();
}

class _PWThorMainLayoutState extends State<PWThorMainLayout> {
  late PWThorTab _selectedTab;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
  }

  void _onTabSelected(PWThorTab tab) {
    if (tab == PWThorTab.telegram ||
        tab == PWThorTab.donateBatch ||
        tab == PWThorTab.testSeries ||
        tab == PWThorTab.contactUs) {
      return;
    }

    setState(() {
      _selectedTab = tab;
    });

    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
  }

  Widget _buildBody() {
    switch (_selectedTab) {
      case PWThorTab.batches:
        return const PWThorBatchesView();
      case PWThorTab.myBatches:
        return PWThorMyBatchesView(
          onExploreBatches: () => setState(() => _selectedTab = PWThorTab.batches),
        );
      case PWThorTab.keyPass:
        return const PWThorKeyScreen(showAppBar: false);

      case PWThorTab.study:
        return PWThorStudyView(
          onNavigateToBatches: () => setState(() => _selectedTab = PWThorTab.batches),
        );
      default:
        return const PWThorBatchesView();
    }
  }

  String _getTabTitle() {
    switch (_selectedTab) {
      case PWThorTab.batches:
        return "PW Batches";
      case PWThorTab.myBatches:
        return "My Enrolled Batches";
      case PWThorTab.keyPass:
        return "24h Pass Key";
      case PWThorTab.study:
        return "Weekly Schedule";
      default:
        return "PW Thor";
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 800;
    final studyProvider = context.watch<StudyCourseProvider>();
    final enrolledCount = studyProvider.enrolledBatches.length;

    int navIndex = 0;
    if (_selectedTab == PWThorTab.myBatches) navIndex = 1;
    if (_selectedTab == PWThorTab.keyPass) navIndex = 2;
    if (_selectedTab == PWThorTab.study) navIndex = 3;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: PWThorColors.background,
      drawer: isWideScreen
          ? null
          : Drawer(
              backgroundColor: PWThorColors.sidebarBackground,
              child: SafeArea(
                child: PWThorSidebar(
                  selectedTab: _selectedTab,
                  onTabSelected: _onTabSelected,
                ),
              ),
            ),
      body: Row(
        children: [
          // Sidebar on desktop / tablet
          if (isWideScreen)
            PWThorSidebar(
              selectedTab: _selectedTab,
              onTabSelected: _onTabSelected,
            ),

          // Main View Content
          Expanded(
            child: Column(
              children: [
                PWThorTopBar(
                  title: _getTabTitle(),
                  showMenuButton: !isWideScreen,
                  onMenuToggle: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () => Navigator.maybePop(context),
                ),
                Expanded(
                  child: _buildBody(),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isWideScreen
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Color(0xFF0F141F),
                border: Border(
                  top: BorderSide(color: PWThorColors.divider, width: 1),
                ),
              ),
              child: SafeArea(
                child: NavigationBar(
                  height: 60,
                  backgroundColor: Colors.transparent,
                  indicatorColor: const Color(0xFF10B981).withValues(alpha: 0.2),
                  selectedIndex: navIndex,
                  onDestinationSelected: (index) {
                    setState(() {
                      if (index == 0) _selectedTab = PWThorTab.batches;
                      if (index == 1) _selectedTab = PWThorTab.myBatches;
                      if (index == 2) _selectedTab = PWThorTab.keyPass;
                      if (index == 3) _selectedTab = PWThorTab.study;
                    });
                  },
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.explore_outlined, color: PWThorColors.textSecondary),
                      selectedIcon: Icon(Icons.explore_rounded, color: Color(0xFF10B981)),
                      label: "Explore",
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: enrolledCount > 0,
                        label: Text("$enrolledCount"),
                        backgroundColor: const Color(0xFF10B981),
                        child: const Icon(Icons.bookmark_border_rounded, color: PWThorColors.textSecondary),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: enrolledCount > 0,
                        label: Text("$enrolledCount"),
                        backgroundColor: const Color(0xFF10B981),
                        child: const Icon(Icons.bookmark_added_rounded, color: Color(0xFF10B981)),
                      ),
                      label: "My Batches",
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.key_outlined, color: PWThorColors.textSecondary),
                      selectedIcon: Icon(Icons.key_rounded, color: Color(0xFF10B981)),
                      label: "24h Pass",
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.calendar_today_outlined, color: PWThorColors.textSecondary),
                      selectedIcon: Icon(Icons.calendar_month_rounded, color: Color(0xFF10B981)),
                      label: "Schedule",
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
