import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

class CountyPickerSheet extends StatefulWidget {
  const CountyPickerSheet({
    super.key,
    this.selectedCounty,
    this.allowNationwide = true,
  });

  final String? selectedCounty;
  final bool allowNationwide;

  static Future<String?> show(
    BuildContext context, {
    String? selectedCounty,
    bool allowNationwide = true,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (context) => CountyPickerSheet(
        selectedCounty: selectedCounty,
        allowNationwide: allowNationwide,
      ),
    );
  }

  static const counties = <String>[
    'Baringo',
    'Bomet',
    'Bungoma',
    'Busia',
    'Elgeyo-Marakwet',
    'Embu',
    'Garissa',
    'Homa Bay',
    'Isiolo',
    'Kajiado',
    'Kakamega',
    'Kericho',
    'Kiambu',
    'Kilifi',
    'Kirinyaga',
    'Kisii',
    'Kisumu',
    'Kitui',
    'Kwale',
    'Laikipia',
    'Lamu',
    'Machakos',
    'Makueni',
    'Mandera',
    'Marsabit',
    'Meru',
    'Migori',
    'Mombasa',
    "Murang'a",
    'Nairobi',
    'Nakuru',
    'Nandi',
    'Narok',
    'Nyamira',
    'Nyandarua',
    'Nyeri',
    'Samburu',
    'Siaya',
    'Taita-Taveta',
    'Tana River',
    'Tharaka-Nithi',
    'Trans Nzoia',
    'Turkana',
    'Uasin Gishu',
    'Vihiga',
    'Wajir',
    'West Pokot',
  ];

  @override
  State<CountyPickerSheet> createState() => _CountyPickerSheetState();
}

class _CountyPickerSheetState extends State<CountyPickerSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final query = _search.text.trim().toLowerCase();
    final matches = CountyPickerSheet.counties
        .where((county) => county.toLowerCase().contains(query))
        .toList(growable: false)
      ..sort((a, b) {
        if (query.isEmpty) return a.compareTo(b);
        final aStarts = a.toLowerCase().startsWith(query);
        final bStarts = b.toLowerCase().startsWith(query);
        if (aStarts && !bStarts) return -1;
        if (!aStarts && bStarts) return 1;
        return a.compareTo(b);
      });

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.allowNationwide ? 'Select Service Location' : 'Select County',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              widget.allowNationwide
                  ? 'Filter providers and technicians by county.'
                  : 'Choose your county from the list below.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              autofocus: false,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Search counties (e.g. Machakos, Nairobi)...',
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (widget.allowNationwide) ...[
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(Icons.public_rounded, color: scheme.primary),
                title: const Text('All Kenya (No filter)'),
                subtitle: const Text('Show all providers nationwide'),
                trailing:
                    widget.selectedCounty == null ||
                        widget.selectedCounty!.isEmpty
                    ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                    : const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).pop(''),
              ),
              Divider(height: 1, color: scheme.outlineVariant),
            ],
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          'No county matching "${_search.text}"',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final county = matches[index];
                        final isSelected = widget.selectedCounty != null &&
                            widget.selectedCounty!.toLowerCase() ==
                                county.toLowerCase();
                        return ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          leading: Icon(
                            Icons.location_on_outlined,
                            color: isSelected
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          title: Text(
                            county,
                            style: TextStyle(
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isSelected ? scheme.primary : null,
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: scheme.primary,
                                )
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context).pop(county),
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

/// A read-only form field that opens the searchable, scrollable [CountyPickerSheet].
class CountyFormField extends StatelessWidget {
  const CountyFormField({
    super.key,
    required this.controller,
    this.labelText = 'County',
    this.hintText = 'Select county',
    this.prefixIcon,
    this.onChanged,
    this.validator,
    this.allowNationwide = false,
  });

  final TextEditingController controller;
  final String labelText;
  final String hintText;
  final Widget? prefixIcon;
  final VoidCallback? onChanged;
  final FormFieldValidator<String>? validator;
  final bool allowNationwide;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      validator: validator ??
          (value) => (value == null || value.trim().isEmpty)
              ? 'Please select a county'
              : null,
      onTap: () async {
        final selected = await CountyPickerSheet.show(
          context,
          selectedCounty:
              controller.text.trim().isEmpty ? null : controller.text.trim(),
          allowNationwide: allowNationwide,
        );
        if (selected != null) {
          controller.text = selected;
          onChanged?.call();
        }
      },
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        prefixIcon: prefixIcon ?? const Icon(Icons.location_on_outlined),
        suffixIcon: const Icon(Icons.arrow_drop_down_rounded, size: 28),
      ),
    );
  }
}
