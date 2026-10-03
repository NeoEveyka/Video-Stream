import 'package:flutter/material.dart';
import 'pw_thor_sidebar.dart';
import 'pw_thor_theme.dart';
import 'pw_thor_top_bar.dart';
import 'views/pw_thor_batches_view.dart';
import 'views/pw_thor_my_batches_view.dart';
import 'views/pw_thor_study_view.dart';

class PWThorMainLayout extends StatefulWidget {
  final PWThorTab initialTab;

  const PWThorMainLayout({
    super.key,
    this.initialTab = PWThorTab.study,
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
      // These actions are handled directly by the sidebar buttons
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
      case PWThorTab.study:
        return PWThorStudyView(
          onNavigateToBatches: () => setState(() => _selectedTab = PWThorTab.batches),
        );
      case PWThorTab.batches:
        return const PWThorBatchesView();
      case PWThorTab.myBatches:
        return PWThorMyBatchesView(
          onExploreBatches: () => setState(() => _selectedTab = PWThorTab.batches),
        );
      default:
        return PWThorStudyView(
          onNavigateToBatches: () => setState(() => _selectedTab = PWThorTab.batches),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 800;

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
          // Sidebar on wide screen / desktop / tablet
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
    );
  }
}
