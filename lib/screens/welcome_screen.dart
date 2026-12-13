import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../widgets/primary_button.dart';

class _WelcomeSlideData {
  final String imagePath;
  final String headline;
  final String description;
  final List<String> highlights;

  const _WelcomeSlideData({
    required this.imagePath,
    required this.headline,
    required this.description,
    required this.highlights,
  });
}

class WelcomeScreen extends StatefulWidget {
  final VoidCallback? onGetStarted;
  final VoidCallback? onSignIn;
  final Duration autoAdvanceDuration;

  const WelcomeScreen({
    super.key,
    this.onGetStarted,
    this.onSignIn,
    this.autoAdvanceDuration = const Duration(seconds: 5),
  });

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const List<_WelcomeSlideData> _slides = [
    _WelcomeSlideData(
      imagePath: 'assets/images/landing_page_illustrations/discover_bikes.png',
      headline: 'Find the Right Bike.\nRide with Comfort.',
      description:
          'Discover and compare bicycles based on your body measurements, riding style, and preferences to find the right fit for your needs.',
      highlights: ['BODY FIT', 'FRAME MATCH', 'RIDE COMFORT'],
    ),
    _WelcomeSlideData(
      imagePath: 'assets/images/landing_page_illustrations/fitting.png',
      headline: 'Connect with Verified Fitters',
      description:
          'Work with trusted bicycle fitters to improve posture, saddle height, and reach for a more comfortable riding experience.',
      highlights: ['POSTURE', 'SADDLE FIT', 'COCKPIT'],
    ),
    _WelcomeSlideData(
      imagePath: 'assets/images/landing_page_illustrations/community.png',
      headline: 'A Cycling Community You Can Trust',
      description:
          'Discover a welcoming cycling community where verified riders and professional fitters make every connection more reliable.',
      highlights: ['VERIFIED RIDERS', 'TRUSTED FITTERS', 'SAFE CONNECTIONS'],
    ),
  ];

  late final PageController _pageController;
  Timer? _autoAdvanceTimer;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startAutoAdvanceTimer();
  }

  @override
  void dispose() {
    _autoAdvanceTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _startAutoAdvanceTimer() {
    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = Timer.periodic(widget.autoAdvanceDuration, (_) {
      if (!mounted || !_pageController.hasClients) return;
      final nextPage = (_currentPage + 1) % _slides.length;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  void _goToPage(int index) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
    _startAutoAdvanceTimer();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.screenBg,
      body: SafeArea(
        child: Column(
          children: [
            // Navigation / Brand Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
              child: SizedBox(
                height: 44,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.brandDarkGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(5),
                      child: SvgPicture.asset(
                        'assets/svg/ridewise_logo_mark.svg',
                        width: 26,
                        height: 26,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'RideWise',
                      style: AppTypography.wordmark,
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.badgeBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'MADE FOR YOU',
                        style: AppTypography.badgeText,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Carousel Body
            Expanded(
              child: PageView.builder(
                key: const Key('welcome_carousel_page_view'),
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                  _startAutoAdvanceTimer();
                },
                itemBuilder: (context, index) {
                  return _WelcomeSlideContent(slide: _slides[index]);
                },
              ),
            ),

            // Page Indicator Dots
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_slides.length, (index) {
                  final isActive = index == _currentPage;
                  return GestureDetector(
                    key: Key('welcome_indicator_$index'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _goToPage(index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                        width: isActive ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isActive
                              ? AppColors.brandDarkGreen
                              : AppColors.stepInactiveBg,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

            // Action Dock (Bottom pinned)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    label: 'Get Started',
                    onPressed: widget.onGetStarted,
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: widget.onSignIn,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        'Already Have an Account? Sign In',
                        style: AppTypography.linkText,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeSlideContent extends StatelessWidget {
  final _WelcomeSlideData slide;

  const _WelcomeSlideContent({required this.slide});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Center(
            child: _SlideIllustration(imagePath: slide.imagePath),
          ),
          const SizedBox(height: 24),
          Text(
            slide.headline,
            style: AppTypography.screenHeadline,
          ),
          const SizedBox(height: 12),
          Text(
            slide.description,
            style: AppTypography.bodyLarge,
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: slide.highlights
                .map(
                  (highlight) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.badgeBg,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: AppColors.cardBorder,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      highlight,
                      style: AppTypography.stepTracker,
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SlideIllustration extends StatelessWidget {
  final String imagePath;

  const _SlideIllustration({required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 3 / 2,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final effectiveRadius =
              BorderRadius.circular(constraints.maxWidth * 0.08);

          return Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: effectiveRadius,
              border: Border.all(
                color: AppColors.cardBorder,
                width: 1.5,
              ),
            ),
            child: ClipRRect(
              borderRadius: effectiveRadius,
              child: Image.asset(
                imagePath,
                fit: BoxFit.cover,
                width: constraints.maxWidth,
                height: constraints.maxHeight,
              ),
            ),
          );
        },
      ),
    );
  }
}
