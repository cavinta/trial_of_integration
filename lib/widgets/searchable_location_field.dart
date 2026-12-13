import 'package:flutter/material.dart';

import '../models/philippine_address.dart';
import '../services/philippine_location_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Read-only selector field styled like [CustomDropdownField] that opens a
/// searchable modal bottom sheet for choosing a PSGC location item.
class SearchableLocationField extends StatelessWidget {
  final String label;
  final String hint;
  final String searchHint;
  final String sheetTitle;
  final String? value;
  final String? selectedCode;
  final bool enabled;
  final String? disabledHint;
  final String? errorText;
  final Future<List<PhilippineLocationItem>> Function() loadItems;
  final ValueChanged<PhilippineLocationItem> onSelected;

  const SearchableLocationField({
    super.key,
    required this.label,
    required this.hint,
    required this.searchHint,
    required this.sheetTitle,
    required this.value,
    this.selectedCode,
    this.enabled = true,
    this.disabledHint,
    this.errorText,
    required this.loadItems,
    required this.onSelected,
  });

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled) return;
    FocusScope.of(context).unfocus();

    final picked = await showModalBottomSheet<PhilippineLocationItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _LocationSearchSheet(
        title: sheetTitle,
        searchHint: searchHint,
        selectedCode: selectedCode,
        selectedName: value,
        loadItems: loadItems,
      ),
    );

    if (picked != null) {
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.isNotEmpty;
    final hasValue = value != null && value!.trim().isNotEmpty;
    final displayText = hasValue
        ? value!.trim()
        : (enabled ? hint : (disabledHint ?? hint));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTypography.inputLabel,
        ),
        const SizedBox(height: 6),
        Material(
          color: enabled ? Colors.white : AppColors.screenBg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: enabled ? () => _openPicker(context) : null,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: hasError ? AppColors.errorRed : AppColors.cardBorder,
                  width: hasError ? 1.3 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      displayText,
                      style: hasValue
                          ? AppTypography.inputText
                          : AppTypography.inputHint.copyWith(
                              color: enabled
                                  ? AppColors.textMuted
                                  : AppColors.textDisabled,
                            ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color:
                        enabled ? AppColors.textMuted : AppColors.textDisabled,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 5),
          Text(
            errorText!,
            style: AppTypography.errorText,
          ),
        ],
      ],
    );
  }
}

class _LocationSearchSheet extends StatefulWidget {
  final String title;
  final String searchHint;
  final String? selectedCode;
  final String? selectedName;
  final Future<List<PhilippineLocationItem>> Function() loadItems;

  const _LocationSearchSheet({
    required this.title,
    required this.searchHint,
    this.selectedCode,
    this.selectedName,
    required this.loadItems,
  });

  @override
  State<_LocationSearchSheet> createState() => _LocationSearchSheetState();
}

class _LocationSearchSheetState extends State<_LocationSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<PhilippineLocationItem> _allItems = const [];
  List<PhilippineLocationItem> _filteredItems = const [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchItems() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await widget.loadItems();
      if (!mounted) return;
      setState(() {
        _allItems = items;
        _filteredItems = _applyFilter(_searchController.text, items);
        _isLoading = false;
      });
    } on PhilippineLocationException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Unable to load locations. Please check your connection and try again.';
        _isLoading = false;
      });
    }
  }

  List<PhilippineLocationItem> _applyFilter(
    String query,
    List<PhilippineLocationItem> source,
  ) {
    final normalizedQuery =
        PhilippineLocationService.normalizeForMatching(query);
    if (normalizedQuery.isEmpty) return source;
    return source
        .where(
          (item) => PhilippineLocationService.normalizeForMatching(item.name)
              .contains(normalizedQuery),
        )
        .toList(growable: false);
  }

  void _onSearchChanged(String query) {
    setState(() {
      _filteredItems = _applyFilter(query, _allItems);
    });
  }

  bool _isSelected(PhilippineLocationItem item) {
    if (widget.selectedCode != null && widget.selectedCode!.isNotEmpty) {
      return item.code == widget.selectedCode;
    }
    if (widget.selectedName != null && widget.selectedName!.isNotEmpty) {
      return item.name.toLowerCase() == widget.selectedName!.toLowerCase();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final bottomInset = mediaQuery.viewInsets.bottom;
    final sheetHeight = (mediaQuery.size.height * 0.72).clamp(320.0, 620.0);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.cardBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: AppTypography.inputLabel.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                key: const Key('location_picker_search_field'),
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                style: AppTypography.inputText,
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  hintStyle: AppTypography.inputHint,
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.textMuted,
                    size: 20,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear_rounded,
                            color: AppColors.textMuted,
                            size: 18,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.screenBg,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.cardBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.brandDarkGreen,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.cardBorder),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.brandDarkGreen,
          strokeWidth: 2.5,
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 36,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: _fetchItems,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.brandDarkGreen,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_filteredItems.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            'No matching locations found.',
            style: AppTypography.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView.separated(
      itemCount: _filteredItems.length,
      separatorBuilder: (_, __) => const Divider(
        height: 1,
        indent: 20,
        endIndent: 20,
        color: AppColors.cardBorder,
      ),
      itemBuilder: (context, index) {
        final item = _filteredItems[index];
        final selected = _isSelected(item);
        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
          title: Text(
            item.name,
            style: AppTypography.inputText.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.brandDarkGreen : AppColors.textDark,
            ),
          ),
          trailing: selected
              ? const Icon(
                  Icons.check_rounded,
                  color: AppColors.brandDarkGreen,
                  size: 20,
                )
              : null,
          onTap: () => Navigator.of(context).pop(item),
        );
      },
    );
  }
}
