import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/account_permissions.dart';
import '../../models/local_account.dart';
import '../../models/onboarding_option.dart';
import '../../widgets/home/landing_option_card.dart';
import '../../widgets/home/landing_sidebar.dart';

class LandingScreen extends StatefulWidget {
  final LocalAccount? account;
  final VoidCallback? onLogout;

  const LandingScreen({
    super.key,
    this.account,
    this.onLogout,
  });

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  static const Color _landingBgColor = Color(0xFFF7F9F6);

  int? _selectedIndex;
  int _activeNavIndex = 0;

  static const List<OnboardingOption> _aspirantOptions = [
    OnboardingOption(
      id: 'aspirant_guides',
      stepNumber: '01',
      category: 'LEARN',
      title: 'Explore cycling basics',
      description:
          'Discover beginner-friendly guides on bike types, comfort, sizing, and riding confidence.',
      actionLabel: 'Start learning',
      icon: Icons.explore_outlined,
      requiredPermission: AppFeaturePermission.exploreLearningGuides,
    ),
    OnboardingOption(
      id: 'aspirant_community',
      stepNumber: '02',
      category: 'CONNECT',
      title: 'Explore riding communities',
      description:
          'Browse welcoming cycling groups near you and see how riders share routes and tips.',
      actionLabel: 'Browse communities',
      icon: Icons.groups_rounded,
      requiredPermission: AppFeaturePermission.browseCommunities,
    ),
    OnboardingOption(
      id: 'aspirant_overview',
      stepNumber: '03',
      category: 'GETTING STARTED',
      title: 'Learn about RideWise roles',
      description:
          'See how Cyclists and Bicycle Fitters use RideWise whenever you feel ready to take the next step.',
      actionLabel: 'Read overview',
      icon: Icons.menu_book_rounded,
      requiredPermission: AppFeaturePermission.exploreLearningGuides,
    ),
  ];

  static const List<OnboardingOption> _cyclistOptions = [
    OnboardingOption(
      id: 'build_bike',
      stepNumber: '01',
      category: 'PERSONALIZE',
      title: 'Create or build a bike',
      description:
          'Start with your body, riding style and preferences to shape a bike that feels made for you.',
      actionLabel: 'Start building',
      icon: Icons.directions_bike_rounded,
      requiredPermission: AppFeaturePermission.buildBikeProfile,
    ),
    OnboardingOption(
      id: 'discover_community',
      stepNumber: '02',
      category: 'CONNECT',
      title: 'Discover communities',
      description:
          'Find riders who share your pace, your routes and the way you like to ride—or create your own.',
      actionLabel: 'Explore communities',
      icon: Icons.groups_rounded,
      requiredPermission: AppFeaturePermission.browseCommunities,
    ),
    OnboardingOption(
      id: 'find_fitter',
      stepNumber: '03',
      category: 'GET EXPERT HELP',
      title: 'Find a professional fitter',
      description:
          'Connect with verified bicycle fitters who can help you ride with more comfort and confidence.',
      actionLabel: 'Browse fitters',
      icon: Icons.tune_rounded,
      requiredPermission: AppFeaturePermission.bookBikeFit,
    ),
  ];

  static const List<OnboardingOption> _fitterOptions = [
    OnboardingOption(
      id: 'fitter_practice',
      stepNumber: '01',
      category: 'PRACTICE',
      title: 'Manage fitting practice',
      description:
          'Review your fitting studio profile, specialization, and availability for local cyclists.',
      actionLabel: 'Open practice',
      icon: Icons.tune_rounded,
      requiredPermission: AppFeaturePermission.manageFittingPractice,
    ),
    OnboardingOption(
      id: 'discover_community',
      stepNumber: '02',
      category: 'CONNECT',
      title: 'Connect with cyclists',
      description:
          'Engage with riding communities and help riders improve bike comfort and ergonomics.',
      actionLabel: 'Explore communities',
      icon: Icons.groups_rounded,
      requiredPermission: AppFeaturePermission.connectWithFitClients,
    ),
    OnboardingOption(
      id: 'fitter_credentials',
      stepNumber: '03',
      category: 'CREDENTIALS',
      title: 'Professional credentials',
      description:
          'Check your submitted bicycle fitting certifications and verification status.',
      actionLabel: 'View credentials',
      icon: Icons.verified_outlined,
      requiredPermission: AppFeaturePermission.submitFitterCredentials,
    ),
  ];

  static final List<OnboardingOption> _multiRoleOptions = [
    ..._cyclistOptions,
    OnboardingOption(
      id: _fitterOptions[0].id,
      stepNumber: '04',
      category: _fitterOptions[0].category,
      title: _fitterOptions[0].title,
      description: _fitterOptions[0].description,
      actionLabel: _fitterOptions[0].actionLabel,
      icon: _fitterOptions[0].icon,
      requiredPermission: _fitterOptions[0].requiredPermission,
    ),
    OnboardingOption(
      id: _fitterOptions[1].id,
      stepNumber: '05',
      category: _fitterOptions[1].category,
      title: _fitterOptions[1].title,
      description: _fitterOptions[1].description,
      actionLabel: _fitterOptions[1].actionLabel,
      icon: _fitterOptions[1].icon,
      requiredPermission: _fitterOptions[1].requiredPermission,
    ),
    OnboardingOption(
      id: _fitterOptions[2].id,
      stepNumber: '06',
      category: _fitterOptions[2].category,
      title: _fitterOptions[2].title,
      description: _fitterOptions[2].description,
      actionLabel: _fitterOptions[2].actionLabel,
      icon: _fitterOptions[2].icon,
      requiredPermission: _fitterOptions[2].requiredPermission,
    ),
  ];

  bool get _isMultiRole => widget.account?.isMultiRole ?? false;
  bool get _isAspirantOnly => widget.account?.isAspirantOnly ?? false;
  bool get _isFitterOnly => widget.account?.isFitterOnly ?? false;

  List<OnboardingOption> get _options {
    if (_isMultiRole) return _multiRoleOptions;
    if (_isAspirantOnly) return _aspirantOptions;
    if (_isFitterOnly) return _fitterOptions;
    return _cyclistOptions;
  }

  void _handleOptionSelect(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _handleNavSelect(int index) {
    setState(() {
      _activeNavIndex = index;
    });
  }

  void _handleContinue() {
    if (_selectedIndex == null) return;
    final selectedOption = _options[_selectedIndex!];
    final account = widget.account;
    final requiredPermission = selectedOption.requiredPermission;
    if (account != null &&
        requiredPermission != null &&
        !account.hasPermission(requiredPermission)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'This feature is not available for your account role.',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFFC24136),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF86CE90)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Proceeding to: ${selectedOption.title}',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF184938),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _handleSkip() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Skipped onboarding preferences',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        backgroundColor: const Color(0xFF5E7065),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _handleLogout() {
    if (widget.onLogout != null) {
      widget.onLogout!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isDesktop = constraints.maxWidth >= 900;

        if (isDesktop) {
          return Scaffold(
            backgroundColor: _landingBgColor,
            body: Row(
              children: [
                // Desktop Sidebar
                LandingSidebar(
                  activeNavIndex: _activeNavIndex,
                  onNavSelect: _handleNavSelect,
                  account: account,
                ),
                // Main Content Area
                Expanded(
                  child: Column(
                    children: [
                      // Top Header Bar with Logout button
                      _DesktopHeader(
                        onLogout: _handleLogout,
                      ),
                      // Main Content Scrollable Area
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 56.0,
                            vertical: 24.0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeadingSection(),
                              const SizedBox(height: 36.0),
                              _buildOptionsGrid(isDesktop: true),
                            ],
                          ),
                        ),
                      ),
                      // Bottom Footer Bar
                      _buildBottomFooter(
                        onSkip: _handleSkip,
                        onContinue: _handleContinue,
                        selectedIndex: _selectedIndex,
                        options: _options,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        } else {
          // Mobile Portrait Layout
          return Scaffold(
            backgroundColor: _landingBgColor,
            drawer: Drawer(
              shape: const RoundedRectangleBorder(),
              child: LandingSidebar(
                activeNavIndex: _activeNavIndex,
                onNavSelect: _handleNavSelect,
                account: account,
              ),
            ),
            appBar: AppBar(
              backgroundColor: _landingBgColor,
              elevation: 0,
              scrolledUnderElevation: 0,
              leading: Builder(
                builder: (context) => Container(
                  margin: const EdgeInsets.all(8.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12.0),
                    border: Border.all(color: const Color(0xFFE4ECE5)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A000000),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: IconButton(
                    icon: const Icon(
                      Icons.menu_rounded,
                      color: Color(0xFF173629),
                    ),
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    tooltip: 'Open Menu',
                  ),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 16.0),
                  child: Center(
                    child: LogoutButton(onPressed: _handleLogout),
                  ),
                ),
              ],
            ),
            body: SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20.0,
                        vertical: 16.0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeadingSection(),
                          const SizedBox(height: 28.0),
                          _buildOptionsGrid(isDesktop: false),
                          const SizedBox(height: 20.0),
                        ],
                      ),
                    ),
                  ),
                  _buildBottomFooter(
                    onSkip: _handleSkip,
                    onContinue: _handleContinue,
                    selectedIndex: _selectedIndex,
                    options: _options,
                    isMobile: true,
                  ),
                ],
              ),
            ),
          );
        }
      },
    );
  }

  Widget _buildHeadingSection() {
    final account = widget.account;
    final String? proName = account?.professionalDisplayName;
    final bool hasProName = proName != null && proName.trim().isNotEmpty;

    final String greetingPrefix =
        account != null && account.isReturningUser ? 'Welcome back' : 'Welcome';

    final String headingTitle;
    if (account == null) {
      headingTitle = 'Where would you like to\nbegin?';
    } else if (_isFitterOnly && hasProName) {
      headingTitle = '$greetingPrefix,\n${proName.trim()}';
    } else {
      headingTitle = '$greetingPrefix,\n${account.fullName}';
    }

    final String subtitle;
    if (_isMultiRole) {
      subtitle = account?.shopOrBusinessName?.isNotEmpty == true
          ? '${account!.shopOrBusinessName} · Build your ideal bike, connect with riders, and manage your bicycle fitting practice.'
          : 'Build your ideal bike, meet your cycling community, and manage your bicycle fitting practice all in one place.';
    } else if (_isAspirantOnly) {
      subtitle =
          'Learn cycling essentials at your own pace, explore welcoming communities, and get familiar with RideWise before riding in.';
    } else if (_isFitterOnly) {
      subtitle = account?.shopOrBusinessName?.isNotEmpty == true
          ? '${account!.shopOrBusinessName} · Manage your bicycle fitting practice and connect with riders.'
          : 'Manage your bicycle fitting workspace, credentials, and cyclist connections.';
    } else {
      subtitle =
          'Build your ideal bike, meet your cycling community, or find an expert who can\nhelp make every ride feel right.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR NEXT CHAPTER',
          style: GoogleFonts.manrope(
            fontSize: 12.0,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: const Color(0xFF637368),
          ),
        ),
        const SizedBox(height: 12.0),
        Text(
          headingTitle,
          style: GoogleFonts.manrope(
            fontSize: 36.0,
            fontWeight: FontWeight.w800,
            height: 1.15,
            color: const Color(0xFF152C22),
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 16.0),
        Text(
          subtitle,
          style: GoogleFonts.inter(
            fontSize: 15.0,
            height: 1.5,
            color: const Color(0xFF5B6E63),
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }

  Widget _buildOptionsGrid({required bool isDesktop}) {
    if (isDesktop) {
      final rows = <Widget>[];
      for (var start = 0; start < _options.length; start += 3) {
        final end =
            (start + 3 <= _options.length) ? start + 3 : _options.length;
        final rowChildren = <Widget>[];
        for (var index = start; index < end; index++) {
          final option = _options[index];
          final isSelected = _selectedIndex == index;
          rowChildren.add(
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index < end - 1 ? 20.0 : 0.0,
                ),
                child: LandingOptionCard(
                  option: option,
                  isSelected: isSelected,
                  onTap: () => _handleOptionSelect(index),
                ),
              ),
            ),
          );
        }
        // Keep 3-column alignment if row has fewer than 3 cards
        for (var pad = end - start; pad < 3; pad++) {
          rowChildren.add(const Expanded(child: SizedBox.shrink()));
        }
        rows.add(
          Padding(
            padding: EdgeInsets.only(
              bottom: end < _options.length ? 20.0 : 0.0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowChildren,
            ),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      );
    } else {
      return Column(
        children: List.generate(_options.length, (index) {
          final option = _options[index];
          final isSelected = _selectedIndex == index;

          return Padding(
            padding: EdgeInsets.only(
              bottom: index < _options.length - 1 ? 16.0 : 0.0,
            ),
            child: LandingOptionCard(
              option: option,
              isSelected: isSelected,
              onTap: () => _handleOptionSelect(index),
            ),
          );
        }),
      );
    }
  }

  Widget _buildBottomFooter({
    required VoidCallback onSkip,
    required VoidCallback onContinue,
    required int? selectedIndex,
    required List<OnboardingOption> options,
    bool isMobile = false,
  }) {
    final bool hasSelection = selectedIndex != null;
    final selectedOption = hasSelection ? options[selectedIndex] : null;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 20.0 : 40.0,
        vertical: 18.0,
      ),
      decoration: const BoxDecoration(
        color: _landingBgColor,
        border: Border(
          top: BorderSide(
            color: Color(0xFFE5EBE6),
            width: 1.0,
          ),
        ),
      ),
      child: isMobile
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: onSkip,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14.0),
                        ),
                        child: Text(
                          'Skip for now',
                          style: GoogleFonts.inter(
                            color: const Color(0xFF5B6E63),
                            fontWeight: FontWeight.w600,
                            fontSize: 14.0,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12.0),
                    Expanded(
                      flex: 2,
                      child: _ActionButton(
                        hasSelection: hasSelection,
                        label: hasSelection
                            ? '${selectedOption!.actionLabel} →'
                            : 'Choose an option →',
                        onTap: onContinue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10.0),
                Text(
                  'You can come back and update your preferences anytime.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 12.0,
                    color: const Color(0xFF75877C),
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: Text(
                    'You can come back and update your preferences anytime.',
                    style: GoogleFonts.inter(
                      fontSize: 13.0,
                      color: const Color(0xFF75877C),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 16.0),
                TextButton(
                  onPressed: onSkip,
                  child: Text(
                    'Skip for now',
                    style: GoogleFonts.inter(
                      color: const Color(0xFF5B6E63),
                      fontWeight: FontWeight.w600,
                      fontSize: 14.0,
                    ),
                  ),
                ),
                const SizedBox(width: 16.0),
                _ActionButton(
                  hasSelection: hasSelection,
                  label: hasSelection
                      ? '${selectedOption!.actionLabel} →'
                      : 'Choose an option →',
                  onTap: onContinue,
                ),
              ],
            ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  final bool hasSelection;
  final String label;
  final VoidCallback onTap;

  const _ActionButton({
    required this.hasSelection,
    required this.label,
    required this.onTap,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedScale(
        scale: (widget.hasSelection && _isHovered) ? 1.03 : 1.0,
        duration: const Duration(milliseconds: 150),
        child: ElevatedButton(
          onPressed: widget.hasSelection ? widget.onTap : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.hasSelection
                ? (_isHovered
                    ? const Color(0xFF103628)
                    : const Color(0xFF184938))
                : const Color(0xFFE2E7E3),
            foregroundColor:
                widget.hasSelection ? Colors.white : const Color(0xFF94A198),
            disabledBackgroundColor: const Color(0xFFE2E7E3),
            disabledForegroundColor: const Color(0xFF94A198),
            elevation: widget.hasSelection ? (_isHovered ? 4 : 2) : 0,
            shadowColor: const Color(0x40184938),
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 16.0,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.0),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.label,
              maxLines: 1,
              style: GoogleFonts.manrope(
                fontSize: 14.0,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopHeader extends StatelessWidget {
  final VoidCallback? onLogout;

  const _DesktopHeader({
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24.0, right: 56.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          LogoutButton(onPressed: onLogout),
        ],
      ),
    );
  }
}
