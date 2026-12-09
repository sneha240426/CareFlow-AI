import 'package:material_ui/material_ui.dart';

import 'api_config.dart';

class WelcomePage extends StatefulWidget {
  final VoidCallback onPatientPressed;
  final VoidCallback onAdminPressed;

  const WelcomePage({
    super.key,
    required this.onPatientPressed,
    required this.onAdminPressed,
  });

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    ApiConfig.warmUp();
  }
  final Map<String, GlobalKey> _sectionKeys = {
    'home': GlobalKey(),
    'about': GlobalKey(),
    'features': GlobalKey(),
    'help': GlobalKey(),
  };

  void scrollToSection(String name) {
    final context = _sectionKeys[name]?.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < 900;

    return Scaffold(
      backgroundColor: const Color(0xFFF4FAF9),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: _HeaderDelegate(
              isMobile: isMobile,
              onNavigate: scrollToSection,
              onPatient: widget.onPatientPressed,
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              key: _sectionKeys['home'],
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 20 : 64,
                vertical: isMobile ? 44 : 76,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF083D4D), Color(0xFF087F8C)],
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: isMobile
                      ? Column(
                          children: [
                            _heroCopy(context),
                            const SizedBox(height: 32),
                            const _HealthcareIllustration(),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: _heroCopy(context)),
                            const SizedBox(width: 48),
                            const Expanded(child: _HealthcareIllustration()),
                          ],
                        ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              key: _sectionKeys['about'],
              padding: EdgeInsets.all(isMobile ? 20 : 64),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    children: [
                      const Text(
                        'Choose Your Portal',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF163344),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 20,
                        runSpacing: 20,
                        alignment: WrapAlignment.center,
                        children: [
                          _portalCard(
                            icon: Icons.person_outline,
                            title: 'Patient Portal',
                            subtitle:
                                'Find nearby hospitals, select departments and doctors, book digital tokens, track queue status, and view estimated waiting times.',
                            buttonText: 'Get Started',
                            onPressed: widget.onPatientPressed,
                          ),
                          _portalCard(
                            icon: Icons.admin_panel_settings_outlined,
                            title: 'Hospital Admin Portal',
                            subtitle:
                                'Manage hospitals, departments and doctors, control queues, and view analytics and reports.',
                            buttonText: 'Admin Login',
                            onPressed: widget.onAdminPressed,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              key: _sectionKeys['features'],
              color: Colors.white,
              padding: EdgeInsets.all(isMobile ? 20 : 64),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    children: [
                      const Text(
                        'Features',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF163344),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        alignment: WrapAlignment.center,
                        children: const [
                          _FeatureCard(Icons.my_location, 'Automatic GPS Hospital Discovery'),
                          _FeatureCard(Icons.confirmation_number_outlined, 'Digital Queue Booking'),
                          _FeatureCard(Icons.schedule, 'AI Waiting-Time Prediction'),
                          _FeatureCard(Icons.monitor_heart_outlined, 'Live Queue Tracking'),
                          _FeatureCard(Icons.medical_services_outlined, 'Department Recommendation'),
                          _FeatureCard(Icons.analytics_outlined, 'Hospital Analytics'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              key: _sectionKeys['help'],
              padding: EdgeInsets.all(isMobile ? 20 : 64),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    children: [
                      const Text(
                        'How It Works',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF163344),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        alignment: WrapAlignment.center,
                        children: const [
                          _StepCard('1', 'Find a Hospital'),
                          _StepCard('2', 'Select Department and Doctor'),
                          _StepCard('3', 'Book a Digital Token'),
                          _StepCard('4', 'Track Your Queue'),
                        ],
                      ),
                      const SizedBox(height: 48),
                      const Text(
                        'CareFlow AI',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF087F8C),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Smart Healthcare. Less Waiting.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'College project demonstration. Map data © OpenStreetMap contributors.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroCopy(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Find Care. Skip the Queue. Save Time.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 46,
            height: 1.08,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Discover nearby hospitals, book digital queue tokens, and track estimated waiting times with CareFlow AI.',
          style: TextStyle(
            color: Color(0xFFE7F5F3),
            fontSize: 18,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: widget.onPatientPressed,
              icon: const Icon(Icons.person_outline),
              label: const Text('Get Started'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFBFEDE4),
                foregroundColor: const Color(0xFF083D4D),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              ),
            ),
            OutlinedButton.icon(
              onPressed: widget.onAdminPressed,
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: const Text('Admin Login'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white70),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _portalCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonText,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: 430,
      constraints: const BoxConstraints(minHeight: 260),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A163344),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 54, color: const Color(0xFF087F8C)),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Color(0xFF163344),
            ),
          ),
          const SizedBox(height: 12),
          Text(subtitle, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF087F8C),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(buttonText),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  final bool isMobile;
  final void Function(String) onNavigate;
  final VoidCallback onPatient;

  _HeaderDelegate({
    required this.isMobile,
    required this.onNavigate,
    required this.onPatient,
  });

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      height: maxExtent,
      color: const Color(0xFF083D4D),
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 16 : 64),
      child: Row(
        children: [
          const Icon(Icons.health_and_safety, color: Color(0xFFBFEDE4)),
          const SizedBox(width: 10),
          const Text(
            'CareFlow AI',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          if (!isMobile) ...[
            for (final item in const ['Home', 'About', 'Features', 'Help'])
              TextButton(
                onPressed: () => onNavigate(item.toLowerCase()),
                child: Text(
                  item,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
          ],
          IconButton(
            tooltip: 'Get started',
            onPressed: onPatient,
            icon: const Icon(Icons.login, color: Colors.white),
          ),
        ],
      ),
    );
  }

  @override
  double get maxExtent => 72;
  @override
  double get minExtent => 72;
  @override
  bool shouldRebuild(covariant _HeaderDelegate oldDelegate) => true;
}

class _HealthcareIllustration extends StatelessWidget {
  const _HealthcareIllustration();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 300,
      decoration: BoxDecoration(
        color: const Color(0xFFBFEDE4).withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white24),
      ),
      child: const Center(
        child: Icon(
          Icons.health_and_safety,
          size: 180,
          color: Color(0xFFE8FFFB),
        ),
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;

  const _FeatureCard(this.icon, this.title);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 340,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF4FAF9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD9ECE8)),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF087F8C), size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final String number;
  final String title;

  const _StepCard(this.number, this.title);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14087F8C),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFF087F8C),
            foregroundColor: Colors.white,
            child: Text(number),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
