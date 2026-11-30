// Unused code removed from lib/ui/presentation/my_projects/presentation/screens/my_project.dart
// (MarqueeText, buildProjectCard, _ProjectManagersScreen, _ClientsScreen, _CitiesScreen).
// Kept for reference only; not compiled into the app and excluded from analysis.

class MarqueeText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final ShaderCallback? shaderCallback;

  const MarqueeText({
    super.key,
    required this.text,
    this.style,
    this.textAlign,
    this.shaderCallback,
  });

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText>
    with SingleTickerProviderStateMixin {
  late ScrollController _scrollController;
  bool _needsScrolling = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkIfScrollNeeded();
    });
  }

  void _checkIfScrollNeeded() {
    if (!mounted) return;
    if (_scrollController.hasClients &&
        _scrollController.position.maxScrollExtent > 0) {
      setState(() {
        _needsScrolling = true;
      });
      _startScrolling();
    }
  }

  void _startScrolling() async {
    if (!mounted || !_needsScrolling) return;

    await Future.delayed(const Duration(milliseconds: 1000));
    if (!mounted) return;

    while (mounted && _needsScrolling) {
      // Scroll to end slowly
      await _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: Duration(
            milliseconds: (widget.text.length * 120).clamp(4000, 15000)),
        curve: Curves.linear,
      );

      if (!mounted) break;
      await Future.delayed(const Duration(milliseconds: 1500));
      if (!mounted) break;

      // Jump back to start instantly (no animation)
      _scrollController.jumpTo(0);

      await Future.delayed(const Duration(milliseconds: 1500));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textWidget = Text(
      widget.text,
      style: widget.style,
      textAlign: widget.textAlign,
    );

    final scrollableText = SingleChildScrollView(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      child: textWidget,
    );

    if (widget.shaderCallback != null) {
      return ShaderMask(
        shaderCallback: widget.shaderCallback!,
        child: scrollableText,
      );
    }

    return scrollableText;
  }
}

//
// ------------- CARD — EXACT MATCH TO REFERENCE ----------------
//

Widget buildProjectCard({
  required String id,
  required String name,
  required String photoUrl,
  required int projectsCount,
  required double amountAed,
  String location = '',
  String cityId = '',
}) {
  String? normalizedPhotoUrl = photoUrl.trim();
  if (normalizedPhotoUrl.isEmpty) normalizedPhotoUrl = null;
  if (normalizedPhotoUrl != null &&
      normalizedPhotoUrl.contains('erp.elrace.compublic')) {
    normalizedPhotoUrl = normalizedPhotoUrl.replaceAll(
        'erp.elrace.compublic', 'erp.elrace.com/public');
  }

  final formattedAmount = NumberFormat('#,##0.##', 'en').format(amountAed);
  const cardDataGray = Color(0xB8484848);

  return Container(
    margin: EdgeInsets.symmetric(horizontal: 16.tw, vertical: 7.th),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22.tr),
      border: Border.all(color: const Color(0xFF2C2F36), width: 1),
      gradient: const LinearGradient(
        colors: [Color(0xFFD6D6D6), Color(0xFFADB2BD)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.10),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(22.tr),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.08,
                child: Image.asset(
                  'assets/newapp/for_attachments.png',
                  width: 150.tw,
                  fit: BoxFit.fitHeight,
                  alignment: Alignment.centerRight,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(18.tw, 14.th, 18.tw, 12.th),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 18.th,
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topRight,
                        child: Text(
                          DateFormat('MM/dd/yyyy').format(DateTime.now()),
                          style: GoogleFonts.inter(
                            fontSize: 10.tsp,
                            fontWeight: FontWeight.w600,
                            color: cardDataGray,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 10.th),
                Text(
                  id.isNotEmpty ? id : '-',
                  style: GoogleFonts.inter(
                    fontSize: 13.tsp,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 10.th),
                Text(
                  name.trim().isNotEmpty ? name.trim() : '-',
                  style: GoogleFonts.inter(
                    fontSize: 13.tsp,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 14.th),
                Row(
                  children: [
                    Expanded(
                      child: RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          style: GoogleFonts.inter(
                            fontSize: 12.tsp,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                          children: [
                            const TextSpan(text: 'Work Order# '),
                            TextSpan(
                              text: '$projectsCount',
                              style: GoogleFonts.inter(
                                fontSize: 12.tsp,
                                fontWeight: FontWeight.w600,
                                color: cardDataGray,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: 10.tw),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: RichText(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: GoogleFonts.inter(
                              fontSize: 12.tsp,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                            children: [
                              const TextSpan(text: 'Amount# '),
                              TextSpan(
                                text: formattedAmount,
                                style: GoogleFonts.inter(
                                  fontSize: 12.tsp,
                                  fontWeight: FontWeight.w600,
                                  color: cardDataGray,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10.th),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.location_on, size: 16.tw, color: red),
                    SizedBox(width: 4.tw),
                    Flexible(
                      child: Text(
                        cityId.trim().isNotEmpty
                            ? cityId.trim()
                            : location.trim().isNotEmpty
                                ? location.trim()
                                : '-',
                        style: GoogleFonts.inter(
                          fontSize: 11.5.tsp,
                          fontWeight: FontWeight.w700,
                          color: cardDataGray,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          PositionedDirectional(
            start: 10.tw,
            top: 10.th,
            child: Container(
              width: 34.tw,
              height: 34.tw,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.10),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: normalizedPhotoUrl != null
                  ? ClipOval(
                      child: Image.network(
                        normalizedPhotoUrl,
                        fit: BoxFit.contain,
                        headers: {
                          'Accept': 'image/*',
                          'Authorization':
                              'Bearer ${SharedPref.getLoginData().result?.token ?? ''}',
                        },
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.business,
                          size: 18.tw,
                          color: appFontColor,
                        ),
                      ),
                    )
                  : Icon(
                      Icons.business,
                      size: 18.tw,
                      color: appFontColor,
                    ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProjectManagersScreen extends StatefulWidget {
  const _ProjectManagersScreen();

  @override
  State<_ProjectManagersScreen> createState() => _ProjectManagersScreenState();
}

class _ProjectManagersScreenState extends State<_ProjectManagersScreen> {
  bool _isLoading = true;
  String? _error;
  List<ProjectManagerFilterItem> _managers = const [];

  @override
  void initState() {
    super.initState();
    _loadManagers();
  }

  Future<void> _loadManagers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = await ProjectsModule.remote.fetchProjectManagersList();
      if (!mounted) return;
      setState(() {
        _managers = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _lastUpdateText(String? rawDate) {
    if (rawDate == null || rawDate.trim().isEmpty) {
      return 'Last updates recently';
    }

    final parsed = DateTime.tryParse(rawDate.trim());
    if (parsed == null) return 'Last updates recently';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    final diff = today.difference(date).inDays;

    if (diff <= 0) return 'Last updates today';
    if (diff == 1) return 'Last updates yesterday';
    return 'Last updates ${DateFormat('dd/MM/yyyy').format(parsed)}';
  }

  ProjectListBloc _buildProjectsBloc() {
    return ProjectsModule.createListBloc();
  }

  void _openManagerProjects(ProjectManagerFilterItem manager) {
    final bloc = _buildProjectsBloc();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: ProjectListScreen(
            bloc: bloc,
            projectManagerId: manager.id,
            partnerName: manager.name,
            partnerPhoto: manager.photoUrl ?? '',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ProjectsGlassShell(
        title: 'Project Manager',
        backgroundColor: const Color(0xFFF2F2F2),
        onLightSurface: true,
        body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: GoogleFonts.poppins(
                            color: const Color(0xFFBA1719),
                            fontSize: 12.tsp,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.only(
                          left: 14.tw,
                          right: 14.tw,
                          top: 6.th,
                          bottom: 20.th,
                        ),
                        itemCount: _managers.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: const Color(0xFFD5D5D5),
                          thickness: 1,
                          indent: 10.tw,
                          endIndent: 10.tw,
                        ),
                        itemBuilder: (context, index) {
                          final manager = _managers[index];
                          final avatarUrl = manager.photoUrl;

                          return InkWell(
                            onTap: () => _openManagerProjects(manager),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4.tw,
                                vertical: 10.th,
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 27.tr,
                                    backgroundColor: Colors.white,
                                    child: CircleAvatar(
                                      radius: 25.tr,
                                      backgroundColor: const Color(0xFFE8E8E8),
                                      backgroundImage: avatarUrl != null &&
                                              avatarUrl.isNotEmpty
                                          ? NetworkImage(avatarUrl)
                                          : null,
                                      child: (avatarUrl == null ||
                                              avatarUrl.isEmpty)
                                          ? Text(
                                              manager.name.isEmpty
                                                  ? 'M'
                                                  : manager.name[0]
                                                      .toUpperCase(),
                                              style: GoogleFonts.poppins(
                                                fontSize: 18.tsp,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF5C5C5C),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                  SizedBox(width: 12.tw),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          manager.name,
                                          maxLines: 5,
                                          style: GoogleFonts.poppins(
                                            fontSize: 21.tsp,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF3A3A3A),
                                          ),
                                        ),
                                        SizedBox(height: 2.th),
                                        Text(
                                          _lastUpdateText(manager.lastUpdate),
                                          style: GoogleFonts.poppins(
                                            fontSize: 15.tsp,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFFA2A2A2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 50.tw,
                                    height: 54.th,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12.tr),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFF3C4C80),
                                          Color(0xFF202F5C),
                                        ],
                                      ),
                                    ),
                                    child: Text(
                                      manager.projectCount.toString(),
                                      style: GoogleFonts.poppins(
                                        fontSize: 20.tsp,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      ),
    );
  }
}

class _ClientsScreen extends StatefulWidget {
  const _ClientsScreen();

  @override
  State<_ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<_ClientsScreen> {
  bool _isLoading = true;
  String? _error;
  List<ProjectManagerFilterItem> _clients = const [];

  @override
  void initState() {
    super.initState();
    _loadClients();
  }

  Future<void> _loadClients() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = await ProjectsModule.remote
          .fetchClientsGroupedList(groupBy: 'client');
      if (!mounted) return;
      setState(() {
        _clients = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _lastUpdateText(String? rawDate) {
    if (rawDate == null || rawDate.trim().isEmpty) {
      return 'Last updates recently';
    }

    final parsed = DateTime.tryParse(rawDate.trim());
    if (parsed == null) return 'Last updates recently';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    final diff = today.difference(date).inDays;

    if (diff <= 0) return 'Last updates today';
    if (diff == 1) return 'Last updates yesterday';
    return 'Last updates ${DateFormat('dd/MM/yyyy').format(parsed)}';
  }

  ProjectListBloc _buildProjectsBloc() {
    return ProjectsModule.createListBloc();
  }

  void _openClientProjects(ProjectManagerFilterItem client) {
    final bloc = _buildProjectsBloc();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: ProjectListScreen(
            bloc: bloc,
            partnerId: client.id,
            partnerName: client.name,
            partnerPhoto: client.photoUrl ?? '',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ProjectsGlassShell(
        title: 'Client',
        backgroundColor: const Color(0xFFF2F2F2),
        onLightSurface: true,
        body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: GoogleFonts.poppins(
                            color: const Color(0xFFBA1719),
                            fontSize: 12.tsp,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.only(
                          left: 14.tw,
                          right: 14.tw,
                          top: 6.th,
                          bottom: 20.th,
                        ),
                        itemCount: _clients.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: const Color(0xFFD5D5D5),
                          thickness: 1,
                          indent: 10.tw,
                          endIndent: 10.tw,
                        ),
                        itemBuilder: (context, index) {
                          final client = _clients[index];
                          final avatarUrl = client.photoUrl;

                          return InkWell(
                            onTap: () => _openClientProjects(client),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4.tw,
                                vertical: 10.th,
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 27.tr,
                                    backgroundColor: Colors.white,
                                    child: CircleAvatar(
                                      radius: 25.tr,
                                      backgroundColor: const Color(0xFFE8E8E8),
                                      backgroundImage: avatarUrl != null &&
                                              avatarUrl.isNotEmpty
                                          ? NetworkImage(avatarUrl)
                                          : null,
                                      child: (avatarUrl == null ||
                                              avatarUrl.isEmpty)
                                          ? Text(
                                              client.name.isEmpty
                                                  ? 'C'
                                                  : client.name[0]
                                                      .toUpperCase(),
                                              style: GoogleFonts.poppins(
                                                fontSize: 18.tsp,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF5C5C5C),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                  SizedBox(width: 12.tw),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          client.name,
                                          maxLines: 5,
                                          style: GoogleFonts.poppins(
                                            fontSize: 21.tsp,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF3A3A3A),
                                          ),
                                        ),
                                        SizedBox(height: 2.th),
                                        Text(
                                          _lastUpdateText(client.lastUpdate),
                                          style: GoogleFonts.poppins(
                                            fontSize: 15.tsp,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFFA2A2A2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 50.tw,
                                    height: 54.th,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12.tr),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFF3C4C80),
                                          Color(0xFF202F5C),
                                        ],
                                      ),
                                    ),
                                    child: Text(
                                      client.projectCount.toString(),
                                      style: GoogleFonts.poppins(
                                        fontSize: 20.tsp,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      ),
    );
  }
}

class _CitiesScreen extends StatefulWidget {
  const _CitiesScreen();

  @override
  State<_CitiesScreen> createState() => _CitiesScreenState();
}

class _CitiesScreenState extends State<_CitiesScreen> {
  bool _isLoading = true;
  String? _error;
  List<ProjectManagerFilterItem> _cities = const [];

  @override
  void initState() {
    super.initState();
    _loadCities();
  }

  Future<void> _loadCities() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = await ProjectsModule.remote
          .fetchClientsGroupedList(groupBy: 'city');
      if (!mounted) return;
      setState(() {
        _cities = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _lastUpdateText(String? rawDate) {
    if (rawDate == null || rawDate.trim().isEmpty) {
      return 'Last updates recently';
    }

    final parsed = DateTime.tryParse(rawDate.trim());
    if (parsed == null) return 'Last updates recently';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    final diff = today.difference(date).inDays;

    if (diff <= 0) return 'Last updates today';
    if (diff == 1) return 'Last updates yesterday';
    return 'Last updates ${DateFormat('dd/MM/yyyy').format(parsed)}';
  }

  ProjectListBloc _buildProjectsBloc() {
    return ProjectsModule.createListBloc();
  }

  void _openCityProjects(ProjectManagerFilterItem city) {
    final bloc = _buildProjectsBloc();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: ProjectListScreen(
            bloc: bloc,
            cityId: city.id,
            partnerName: city.name,
            partnerPhoto: city.photoUrl ?? '',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ProjectsGlassShell(
        title: 'City',
        backgroundColor: const Color(0xFFF2F2F2),
        onLightSurface: true,
        body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: GoogleFonts.poppins(
                            color: const Color(0xFFBA1719),
                            fontSize: 12.tsp,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: EdgeInsets.only(
                          left: 14.tw,
                          right: 14.tw,
                          top: 6.th,
                          bottom: 20.th,
                        ),
                        itemCount: _cities.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: const Color(0xFFD5D5D5),
                          thickness: 1,
                          indent: 10.tw,
                          endIndent: 10.tw,
                        ),
                        itemBuilder: (context, index) {
                          final city = _cities[index];

                          return InkWell(
                            onTap: () => _openCityProjects(city),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4.tw,
                                vertical: 10.th,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.location_on,
                                    color: const Color(0xFFD61518),
                                    size: 40.tsp,
                                  ),
                                  SizedBox(width: 8.tw),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          city.name,
                                          maxLines: 5,
                                          style: GoogleFonts.poppins(
                                            fontSize: 21.tsp,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF3A3A3A),
                                          ),
                                        ),
                                        SizedBox(height: 2.th),
                                        Text(
                                          _lastUpdateText(city.lastUpdate),
                                          style: GoogleFonts.poppins(
                                            fontSize: 15.tsp,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFFA2A2A2),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 50.tw,
                                    height: 54.th,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12.tr),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFF3C4C80),
                                          Color(0xFF202F5C),
                                        ],
                                      ),
                                    ),
                                    child: Text(
                                      city.projectCount.toString(),
                                      style: GoogleFonts.poppins(
                                        fontSize: 20.tsp,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      ),
    );
  }
}
