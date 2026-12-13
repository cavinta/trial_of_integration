import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/local_account.dart';

class LogoutButton extends StatefulWidget {
  final VoidCallback? onPressed;

  const LogoutButton({
    super.key,
    this.onPressed,
  });

  @override
  State<LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends State<LogoutButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Tooltip(
        message: 'Log out',
        child: Material(
          color: _isHovered ? const Color(0xFFFDF2F1) : Colors.white,
          borderRadius: BorderRadius.circular(20.0),
          child: InkWell(
            key: const Key('landing_logout_button'),
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(20.0),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 8.0,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20.0),
                border: Border.all(
                  color: _isHovered
                      ? const Color(0xFFE6B8B3)
                      : const Color(0xFFE4ECE5),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.logout_rounded,
                    size: 15.0,
                    color: _isHovered
                        ? const Color(0xFFC24136)
                        : const Color(0xFF173629),
                  ),
                  const SizedBox(width: 6.0),
                  Text(
                    'Log out',
                    style: GoogleFonts.manrope(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: _isHovered
                          ? const Color(0xFFC24136)
                          : const Color(0xFF173629),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LandingSidebar extends StatelessWidget {
  final int activeNavIndex;
  final ValueChanged<int> onNavSelect;
  final LocalAccount? account;

  const LandingSidebar({
    super.key,
    required this.activeNavIndex,
    required this.onNavSelect,
    this.account,
  });

  bool get _isAspirant => account?.isAspirantOnly ?? false;

  String _roleSummaryText(LocalAccount acc) {
    if (acc.isMultiRole) {
      return 'Cyclist & Bicycle Fitter';
    }
    return acc.defaultRole.shortLabel;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 275,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          right: BorderSide(
            color: Color(0xFFE5EBE6),
            width: 1.0,
          ),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo Header
              const _SidebarLogoHeader(),
              if (account != null) ...[
                const SizedBox(height: 18.0),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12.0,
                    vertical: 10.0,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F9F6),
                    borderRadius: BorderRadius.circular(14.0),
                    border: Border.all(color: const Color(0xFFE5EBE6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account!.fullName,
                        style: GoogleFonts.manrope(
                          fontSize: 13.0,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF152C22),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2.0),
                      Text(
                        '@${account!.username} · ${_roleSummaryText(account!)}',
                        style: GoogleFonts.inter(
                          fontSize: 11.0,
                          color: const Color(0xFF5E7065),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20.0),
              ] else
                const SizedBox(height: 36.0),

              // EXPLORE Section
              Text(
                'EXPLORE',
                style: GoogleFonts.manrope(
                  fontSize: 11.0,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                  color: const Color(0xFF8A998E),
                ),
              ),
              const SizedBox(height: 12.0),
              _SidebarNavItem(
                icon: Icons.groups_outlined,
                selectedIcon: Icons.groups_rounded,
                label: 'Discover Community',
                isSelected: activeNavIndex == 0,
                onTap: () => onNavSelect(0),
              ),
              if (!_isAspirant) ...[
                const SizedBox(height: 6.0),
                _SidebarNavItem(
                  icon: Icons.add_rounded,
                  selectedIcon: Icons.add_circle_rounded,
                  label: 'Start a Community',
                  isSelected: activeNavIndex == 1,
                  onTap: () => onNavSelect(1),
                ),
              ],
              const SizedBox(height: 6.0),
              _SidebarNavItem(
                icon: Icons.info_outline_rounded,
                selectedIcon: Icons.info_rounded,
                label: 'About',
                isSelected: activeNavIndex == 2,
                onTap: () => onNavSelect(2),
              ),

              const SizedBox(height: 32.0),

              // YOUR COMMUNITIES Section
              Row(
                children: [
                  Text(
                    'YOUR COMMUNITIES',
                    style: GoogleFonts.manrope(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: const Color(0xFF8A998E),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8.0,
                      vertical: 2.0,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF5EF),
                      borderRadius: BorderRadius.circular(10.0),
                    ),
                    child: Text(
                      '0',
                      style: GoogleFonts.inter(
                        fontSize: 11.0,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF5E7065),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12.0),
              // Empty state box
              const _SidebarCommunityBox(),

              const Spacer(),

              // Bottom Green Card
              const _SidebarBottomCard(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarLogoHeader extends StatelessWidget {
  const _SidebarLogoHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFF184938),
            borderRadius: BorderRadius.circular(14.0),
          ),
          padding: const EdgeInsets.all(9.0),
          child: SvgPicture.asset(
            'assets/svg/ridewise_logo_mark.svg',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(width: 14.0),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'RideWise',
              style: GoogleFonts.manrope(
                fontSize: 22.0,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF152C22),
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2.0),
            Text(
              'MADE FOR YOUR RIDE',
              style: GoogleFonts.manrope(
                fontSize: 10.0,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: const Color(0xFF75877C),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final bool isSelected = widget.isSelected;

    final Color bgColor = isSelected
        ? const Color(0xFFEEF5EF)
        : (_isHovered ? const Color(0xFFEEF5EF) : Colors.transparent);

    final Color iconColor = (isSelected || _isHovered)
        ? const Color(0xFF184938)
        : const Color(0xFF5E7065);

    final Color textColor = (isSelected || _isHovered)
        ? const Color(0xFF184938)
        : const Color(0xFF3B4D42);

    final FontWeight fontWeight =
        (isSelected || _isHovered) ? FontWeight.w700 : FontWeight.w500;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14.0),
          ),
          child: Row(
            children: [
              Icon(
                isSelected ? widget.selectedIcon : widget.icon,
                size: 20,
                color: iconColor,
              ),
              const SizedBox(width: 12.0),
              Text(
                widget.label,
                style: GoogleFonts.inter(
                  fontSize: 13.0,
                  fontWeight: fontWeight,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarCommunityBox extends StatefulWidget {
  const _SidebarCommunityBox();

  @override
  State<_SidebarCommunityBox> createState() => _SidebarCommunityBoxState();
}

class _SidebarCommunityBoxState extends State<_SidebarCommunityBox> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color:
              _isHovered ? const Color(0xFFEEF5EF) : const Color(0xFFFAFCFA),
          borderRadius: BorderRadius.circular(16.0),
          border: Border.all(
            color:
                _isHovered ? const Color(0xFF86CE90) : const Color(0xFFE5EBE6),
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: Color(0xFFEEF5EF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.groups_outlined,
                size: 18,
                color: Color(0xFF152C22),
              ),
            ),
            const SizedBox(height: 10.0),
            Text(
              'Your circles will live here',
              textAlign: TextAlign.center,
              style: GoogleFonts.manrope(
                fontSize: 13.0,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF152C22),
              ),
            ),
            const SizedBox(height: 4.0),
            Text(
              'Join a community to see it in your list.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 11.0,
                color: const Color(0xFF75877C),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarBottomCard extends StatelessWidget {
  const _SidebarBottomCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: const Color(0xFF184938),
        borderRadius: BorderRadius.circular(16.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RIDE TOGETHER',
            style: GoogleFonts.manrope(
              fontSize: 11.0,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: const Color(0xFF86CE90),
            ),
          ),
          const SizedBox(height: 6.0),
          Text(
            'Good rides are even better with the right people.',
            style: GoogleFonts.inter(
              fontSize: 12.0,
              color: Colors.white,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
