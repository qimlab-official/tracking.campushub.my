import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_network/image_network.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_barcodes/barcodes.dart';

class SearchInventory extends StatefulWidget {
  const SearchInventory({
    super.key,
    this.onToggleTheme,
  });

  final void Function(Brightness currentBrightness)? onToggleTheme;

  @override
  State<SearchInventory> createState() => _SearchInventoryState();
}

class _SearchInventoryState extends State<SearchInventory> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  String _activeQuery = '';
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? _searchFuture;
  final List<String> _recentSearches = [];

  void _handleInputStateChange() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_handleInputStateChange);
    _searchFocusNode.addListener(_handleInputStateChange);

    // Support direct tracking links such as ?tracking=ABC123 or ?id=ABC123
    final params = Uri.base.queryParameters;
    final initialId =
        (params['tracking'] ?? params['id'] ?? params['q'] ?? '').trim();
    if (initialId.isNotEmpty) {
      _searchController.text = initialId;
      _runSearch(initialId);
    }
  }

  @override
  void dispose() {
    _searchController.removeListener(_handleInputStateChange);
    _searchFocusNode.removeListener(_handleInputStateChange);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _runSearch([String? explicitQuery]) {
    final query = (explicitQuery ?? _searchController.text).trim();
    if (query.isEmpty) {
      _clearSearch();
      return;
    }

    if (_searchController.text != query) {
      _searchController.text = query;
      _searchController.selection = TextSelection.collapsed(
        offset: query.length,
      );
    }

    _searchFocusNode.unfocus();

    setState(() {
      _activeQuery = query;
      _searchFuture = _performSearch(query);
      _recentSearches.remove(query);
      _recentSearches.insert(0, query);
      if (_recentSearches.length > 4) {
        _recentSearches.removeLast();
      }
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _activeQuery = '';
      _searchFuture = null;
    });
    _searchFocusNode.requestFocus();
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _performSearch(
    String searchTerm,
  ) async {
    const trackingFields = [
      'trackingId1',
      'trackingId2',
      'trackingId3',
      'trackingId4',
    ];

    for (final field in trackingFields) {
      final snapshot = await _firestore
          .collection('parcelInventory')
          .where(field, isEqualTo: searchTerm)
          .get();
      if (snapshot.docs.isNotEmpty) {
        return snapshot.docs;
      }
    }

    return const [];
  }

  Future<void> _copyToClipboard(String text, {String label = 'Tracking ID'}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$label copied to clipboard'),
          duration: const Duration(seconds: 2),
          width: 300,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 600;

    return Scaffold(
      body: Column(
        children: [
          _TopHeader(
            isDark: isDark,
            onReset: _activeQuery.isNotEmpty ? _clearSearch : null,
            onToggleTheme: widget.onToggleTheme == null
                ? null
                : () => widget.onToggleTheme!(theme.brightness),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 16 : 24,
                vertical: isCompact ? 20 : 32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HeroSearchSection(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        isCompact: isCompact,
                        hasActiveQuery: _activeQuery.isNotEmpty,
                        recentSearches: _recentSearches,
                        activeQuery: _activeQuery,
                        onSearch: _runSearch,
                        onClear: _clearSearch,
                      ),
                      SizedBox(height: isCompact ? 24 : 32),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _buildResultsSection(
                          colorScheme: colorScheme,
                          isCompact: isCompact,
                        ),
                      ),
                      const SizedBox(height: 48),
                      _Footer(colorScheme: colorScheme),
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

  Widget _buildResultsSection({
    required ColorScheme colorScheme,
    required bool isCompact,
  }) {
    if (_activeQuery.isEmpty || _searchFuture == null) {
      return _IdleStateView(
        key: const ValueKey('idle'),
        isCompact: isCompact,
      );
    }

    return FutureBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      key: ValueKey('result-$_activeQuery'),
      future: _searchFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _LoadingSkeleton(isCompact: isCompact);
        }

        if (snapshot.hasError) {
          return _ErrorStateView(
            message: snapshot.error.toString(),
            onRetry: () => _runSearch(_activeQuery),
          );
        }

        final docs = snapshot.data ?? const [];
        if (docs.isEmpty) {
          return _NotFoundStateView(
            searchTerm: _activeQuery,
            onClear: _clearSearch,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (docs.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  '${docs.length} parcels matched "$_activeQuery"',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ),
            for (int i = 0; i < docs.length; i++) ...[
              _ParcelResultCard(
                key: ValueKey(docs[i].id),
                data: docs[i].data(),
                onCopy: _copyToClipboard,
              ),
              if (i < docs.length - 1) const SizedBox(height: 20),
            ],
          ],
        );
      },
    );
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({
    required this.isDark,
    this.onReset,
    this.onToggleTheme,
  });

  final bool isDark;
  final VoidCallback? onReset;
  final VoidCallback? onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest.withValues(
          alpha: isDark ? 0.85 : 0.92,
        ),
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  InkWell(
                    onTap: onReset,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: colorScheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Image.asset(
                              'assets/images/postalhub_logo_outlined.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Campus Hub',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  height: 1.1,
                                ),
                              ),
                              Text(
                                'Parcel Tracking',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (onToggleTheme != null)
                    IconButton(
                      onPressed: onToggleTheme,
                      tooltip: isDark
                          ? 'Switch to light mode'
                          : 'Switch to dark mode',
                      style: IconButton.styleFrom(
                        backgroundColor: colorScheme.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: Icon(
                        isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        size: 20,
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

class _HeroSearchSection extends StatelessWidget {
  const _HeroSearchSection({
    required this.controller,
    required this.focusNode,
    required this.isCompact,
    required this.hasActiveQuery,
    required this.recentSearches,
    required this.activeQuery,
    required this.onSearch,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isCompact;
  final bool hasActiveQuery;
  final List<String> recentSearches;
  final String activeQuery;
  final void Function([String? explicitQuery]) onSearch;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasText = controller.text.isNotEmpty;

    return Column(
      children: [
        AnimatedPadding(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.only(
            top: hasActiveQuery ? 0 : (isCompact ? 8 : 20),
            bottom: isCompact ? 18 : 24,
          ),
          child: Column(
            children: [
              Text(
                'Track your parcel',
                textAlign: TextAlign.center,
                style: (isCompact
                        ? theme.textTheme.headlineSmall
                        : theme.textTheme.headlineMedium)
                    ?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: Text(
                  'Enter your tracking number to check sorting, delivery status, and pickup barcode.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: focusNode.hasFocus
                    ? colorScheme.primary
                    : colorScheme.outlineVariant.withValues(alpha: 0.7),
                width: focusNode.hasFocus ? 1.5 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.shadow.withValues(alpha: 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => onSearch(),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter tracking number',
                      hintStyle: theme.textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.65),
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                if (hasText)
                  IconButton(
                    onPressed: onClear,
                    tooltip: 'Clear',
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: () => onSearch(),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 16 : 22,
                      vertical: 15,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.search_rounded, size: 19),
                  label: Text(
                    isCompact ? 'Find' : 'Track',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Case-sensitive · Supports primary and linked tracking IDs',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
                ),
              ),
            ),
          ],
        ),
        if (recentSearches.isNotEmpty) ...[
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: recentSearches.map((item) {
                final isSelected = item == activeQuery;
                return ActionChip(
                  onPressed: () => onSearch(item),
                  avatar: Icon(
                    Icons.history_rounded,
                    size: 15,
                    color: isSelected
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                  label: Text(
                    item,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurface,
                    ),
                  ),
                  backgroundColor: isSelected
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerLowest,
                  side: BorderSide(
                    color: isSelected
                        ? colorScheme.primary.withValues(alpha: 0.4)
                        : colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }
}

class _IdleStateView extends StatelessWidget {
  const _IdleStateView({
    super.key,
    required this.isCompact,
  });

  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 20 : 36,
        vertical: isCompact ? 28 : 40,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.35),
              shape: BoxShape.circle,
            ),
            child: Image.asset(
              'assets/images/components/search_parcel.png',
              width: 96,
              height: 96,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Ready to find your parcel',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              'Paste the exact tracking number from your courier to view live hub arrival, barcode, and delivery updates.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: const [
              _StageHintChip(
                icon: Icons.inventory_2_outlined,
                label: '1. Arrived & Sorted',
              ),
              _StageHintChip(
                icon: Icons.local_shipping_outlined,
                label: '2. On Delivery',
              ),
              _StageHintChip(
                icon: Icons.check_circle_outline_rounded,
                label: '3. Delivered',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StageHintChip extends StatelessWidget {
  const _StageHintChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _NotFoundStateView extends StatelessWidget {
  const _NotFoundStateView({
    required this.searchTerm,
    required this.onClear,
  });

  final String searchTerm;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        children: [
          Image.asset(
            'assets/images/components/parcel_not_found.png',
            width: 100,
            height: 100,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 18),
          Text(
            'No parcel found',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              searchTerm,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              'We could not find a record for this tracking number, or your parcel has not been sorted yet. Please double-check capitalization and try again later.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: onClear,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try another number'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorStateView extends StatelessWidget {
  const _ErrorStateView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.error.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 36,
            color: colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text(
            'Unable to fetch parcel details',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _LoadingSkeleton extends StatefulWidget {
  const _LoadingSkeleton({required this.isCompact});

  final bool isCompact;

  @override
  State<_LoadingSkeleton> createState() => _LoadingSkeletonState();
}

class _LoadingSkeletonState extends State<_LoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pulseColor = Color.lerp(
          colorScheme.surfaceContainerLow,
          colorScheme.surfaceContainerHigh,
          Curves.easeInOut.transform(_controller.value),
        )!;

        return Container(
          padding: EdgeInsets.all(widget.isCompact ? 20 : 28),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _SkeletonBox(width: 110, height: 28, color: pulseColor),
                  const Spacer(),
                  _SkeletonBox(width: 90, height: 28, color: pulseColor),
                ],
              ),
              const SizedBox(height: 16),
              _SkeletonBox(width: 240, height: 24, color: pulseColor),
              const SizedBox(height: 24),
              const Divider(height: 1),
              const SizedBox(height: 24),
              for (int i = 0; i < 3; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SkeletonBox(
                      width: 24,
                      height: 24,
                      radius: 12,
                      color: pulseColor,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SkeletonBox(
                            width: 140,
                            height: 16,
                            color: pulseColor,
                          ),
                          const SizedBox(height: 8),
                          _SkeletonBox(
                            width: 220,
                            height: 13,
                            color: pulseColor,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (i < 2) const SizedBox(height: 22),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    required this.width,
    required this.height,
    required this.color,
    this.radius = 8,
  });

  final double width;
  final double height;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _ParcelResultCard extends StatelessWidget {
  const _ParcelResultCard({
    super.key,
    required this.data,
    required this.onCopy,
  });

  final Map<String, dynamic> data;
  final Future<void> Function(String text, {String label}) onCopy;

  DateTime? _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    return null;
  }

  String _cleanString(dynamic raw) => raw?.toString().trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final trackingId1 = _cleanString(data['trackingId1']);
    final trackingId2 = _cleanString(data['trackingId2']);
    final trackingId3 = _cleanString(data['trackingId3']);
    final trackingId4 = _cleanString(data['trackingId4']);
    final imageUrl = _cleanString(data['imageUrl']);
    final remarks = _cleanString(data['remarks']);
    final status = _cleanString(data['status']);
    final warehouseCode = _cleanString(data['warehouse']);
    final timestampSorted = _parseTimestamp(data['timestamp_arrived_sorted']);
    final timestampDelivered = _parseTimestamp(data['timestamp_delivered']);

    final isDelivered = timestampDelivered != null;
    final isOnDelivery =
        !isDelivered && status.toLowerCase() == 'on delivery';
    final isSorted = timestampSorted != null;

    final secondaryIds = <(String, String)>[
      if (trackingId2.isNotEmpty) ('Tracking ID 2', trackingId2),
      if (trackingId3.isNotEmpty) ('Tracking ID 3', trackingId3),
      if (trackingId4.isNotEmpty) ('Tracking ID 4', trackingId4),
    ];

    final statusMeta = _resolveStatusMeta(
      colorScheme: colorScheme,
      isDelivered: isDelivered,
      isOnDelivery: isOnDelivery,
      isSorted: isSorted,
    );

    final dateFormat = DateFormat.yMMMd().add_jm();

    final steps = [
      _TimelineStepData(
        title: 'Arrived & Sorted',
        subtitle: timestampSorted != null
            ? 'Sorted on ${dateFormat.format(timestampSorted)}'
            : 'Not sorted yet',
        state: isSorted ? _StepState.completed : _StepState.pending,
      ),
      _TimelineStepData(
        title: 'On Delivery',
        subtitle: isOnDelivery
            ? 'Parcel is currently out for delivery'
            : isDelivered
                ? 'Delivery stage completed'
                : 'Not scheduled for delivery',
        state: isDelivered
            ? _StepState.completed
            : isOnDelivery
                ? _StepState.active
                : _StepState.pending,
      ),
      _TimelineStepData(
        title: 'Delivered',
        subtitle: timestampDelivered != null
            ? 'Delivered on ${dateFormat.format(timestampDelivered)}'
            : 'Not delivered yet',
        state: isDelivered ? _StepState.completed : _StepState.pending,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.04),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header banner
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow.withValues(alpha: 0.65),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(23),
              ),
              border: Border(
                bottom: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusMeta.background,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            statusMeta.icon,
                            size: 16,
                            color: statusMeta.foreground,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusMeta.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: statusMeta.foreground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (warehouseCode.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: colorScheme.outlineVariant
                                .withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.storefront_rounded,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Hub: $warehouseCode',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (trackingId1.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          trackingId1,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        onPressed: () => onCopy(trackingId1),
                        tooltip: 'Copy tracking number',
                        style: IconButton.styleFrom(
                          side: BorderSide(
                            color: colorScheme.outlineVariant
                                .withValues(alpha: 0.7),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 17),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Body
          Padding(
            padding: const EdgeInsets.all(22),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 660;
                final hasRightPanel = trackingId1.isNotEmpty ||
                    imageUrl.isNotEmpty ||
                    secondaryIds.isNotEmpty;

                final timelineColumn = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tracking Progress',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurfaceVariant,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _TrackingTimeline(steps: steps),
                    if (remarks.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _RemarksCard(remarks: remarks),
                    ],
                  ],
                );

                final detailsColumn = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (trackingId1.isNotEmpty)
                      _BarcodeSection(trackingId: trackingId1),
                    if (imageUrl.isNotEmpty) ...[
                      if (trackingId1.isNotEmpty) const SizedBox(height: 16),
                      _ParcelPhotoCard(imageUrl: imageUrl),
                    ],
                    if (secondaryIds.isNotEmpty) ...[
                      if (trackingId1.isNotEmpty || imageUrl.isNotEmpty)
                        const SizedBox(height: 16),
                      _SecondaryIdsCard(
                        ids: secondaryIds,
                        onCopy: onCopy,
                      ),
                    ],
                  ],
                );

                if (isWide && hasRightPanel) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: timelineColumn),
                      const SizedBox(width: 28),
                      Expanded(flex: 5, child: detailsColumn),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    timelineColumn,
                    if (hasRightPanel) ...[
                      const SizedBox(height: 24),
                      const Divider(height: 1),
                      const SizedBox(height: 24),
                      detailsColumn,
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  _StatusMeta _resolveStatusMeta({
    required ColorScheme colorScheme,
    required bool isDelivered,
    required bool isOnDelivery,
    required bool isSorted,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    if (isDelivered) {
      return _StatusMeta(
        label: 'Delivered',
        icon: Icons.check_circle_rounded,
        background: isDark
            ? const Color(0xFF143524)
            : const Color(0xFFE4F7EC),
        foreground: isDark
            ? const Color(0xFF6EE7A8)
            : const Color(0xFF146C43),
      );
    }
    if (isOnDelivery) {
      return _StatusMeta(
        label: 'On Delivery',
        icon: Icons.local_shipping_rounded,
        background: isDark
            ? const Color(0xFF3A2A0A)
            : const Color(0xFFFFF3CD),
        foreground: isDark
            ? const Color(0xFFFFD166)
            : const Color(0xFF996000),
      );
    }
    if (isSorted) {
      return _StatusMeta(
        label: 'Arrived / Sorted',
        icon: Icons.inventory_2_rounded,
        background: colorScheme.primaryContainer,
        foreground: colorScheme.onPrimaryContainer,
      );
    }
    return _StatusMeta(
      label: 'Pending',
      icon: Icons.schedule_rounded,
      background: colorScheme.surfaceContainerHigh,
      foreground: colorScheme.onSurfaceVariant,
    );
  }
}

class _StatusMeta {
  const _StatusMeta({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
}

enum _StepState { completed, active, pending }

class _TimelineStepData {
  const _TimelineStepData({
    required this.title,
    required this.subtitle,
    required this.state,
  });

  final String title;
  final String subtitle;
  final _StepState state;
}

class _TrackingTimeline extends StatelessWidget {
  const _TrackingTimeline({required this.steps});

  final List<_TimelineStepData> steps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      children: [
        for (int i = 0; i < steps.length; i++)
          _buildStep(
            context: context,
            theme: theme,
            colorScheme: colorScheme,
            step: steps[i],
            isLast: i == steps.length - 1,
            nextActive:
                i < steps.length - 1 && steps[i + 1].state != _StepState.pending,
          ),
      ],
    );
  }

  Widget _buildStep({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required _TimelineStepData step,
    required bool isLast,
    required bool nextActive,
  }) {
    final isCompleted = step.state == _StepState.completed;
    final isActive = step.state == _StepState.active;
    final isHighlighted = isCompleted || isActive;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCompleted
                        ? colorScheme.primary
                        : isActive
                            ? colorScheme.primaryContainer
                            : colorScheme.surfaceContainerLow,
                    border: Border.all(
                      color: isHighlighted
                          ? colorScheme.primary
                          : colorScheme.outlineVariant,
                      width: isActive ? 2 : 1.5,
                    ),
                  ),
                  child: Center(
                    child: isCompleted
                        ? Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: colorScheme.onPrimary,
                          )
                        : isActive
                            ? Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colorScheme.primary,
                                ),
                              )
                            : null,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: nextActive
                            ? colorScheme.primary
                            : colorScheme.outlineVariant.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 22),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isHighlighted
                      ? colorScheme.surfaceContainerLow
                      : colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isActive
                        ? colorScheme.primary.withValues(alpha: 0.45)
                        : colorScheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isHighlighted
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      step.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemarksCard extends StatelessWidget {
  const _RemarksCard({required this.remarks});

  final String remarks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.tertiary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: colorScheme.tertiary,
              ),
              const SizedBox(width: 8),
              Text(
                'Remarks',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.tertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            remarks,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurface,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _BarcodeSection extends StatelessWidget {
  const _BarcodeSection({required this.trackingId});

  final String trackingId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.qr_code_2_rounded,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Pickup Barcode',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // High-contrast white surface ensures reliable scanning in dark mode
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SizedBox(
              height: 64,
              child: SfBarcodeGenerator(
                value: trackingId,
                showValue: true,
                barColor: const Color(0xFF111318),
                textStyle: const TextStyle(
                  color: Color(0xFF111318),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'GoogleSans',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParcelPhotoCard extends StatefulWidget {
  const _ParcelPhotoCard({required this.imageUrl});

  final String imageUrl;

  @override
  State<_ParcelPhotoCard> createState() => _ParcelPhotoCardState();
}

class _ParcelPhotoCardState extends State<_ParcelPhotoCard> {
  bool _hasFailed = false;

  @override
  void didUpdateWidget(covariant _ParcelPhotoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _hasFailed = false;
    }
  }

  void _openLightbox(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final previewSize = (size.shortestSide * 0.78).clamp(240.0, 560.0);

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton.filled(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  child: ImageNetwork(
                    image: widget.imageUrl,
                    height: previewSize,
                    width: previewSize,
                    fitWeb: BoxFitWeb.contain,
                    fitAndroidIos: BoxFit.contain,
                    onLoading: const SizedBox(
                      height: 48,
                      width: 48,
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                    onError: const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasFailed) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.photo_camera_outlined,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Parcel Photo',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _openLightbox(context),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.open_in_full_rounded, size: 14),
                label: const Text('Expand'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ImageNetwork(
                image: widget.imageUrl,
                height: 220,
                width: 220,
                fitWeb: BoxFitWeb.cover,
                fitAndroidIos: BoxFit.cover,
                onTap: () => _openLightbox(context),
                onLoading: const Center(
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
                onError: Builder(
                  builder: (context) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && !_hasFailed) {
                        setState(() => _hasFailed = true);
                      }
                    });
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecondaryIdsCard extends StatelessWidget {
  const _SecondaryIdsCard({
    required this.ids,
    required this.onCopy,
  });

  final List<(String, String)> ids;
  final Future<void> Function(String text, {String label}) onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.tag_rounded,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Linked Tracking IDs',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < ids.length; i++) ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ids[i].$1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        ids[i].$2,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => onCopy(ids[i].$2, label: ids[i].$1),
                  tooltip: 'Copy ${ids[i].$1}',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (i < ids.length - 1) const Divider(height: 16),
          ],
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Text(
      '© Campus Hub · Parcel Tracking',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
    );
  }
}
