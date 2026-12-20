import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/preferences/app_preferences.dart' as preferences;
import '../../core/utils/live_refresh_timer.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../profile/providers.dart';
import '../technician/providers.dart' as technician_state;
import 'data/operations_repository.dart';

class TechnicianOperationsScreen extends ConsumerStatefulWidget {
  const TechnicianOperationsScreen({super.key});

  @override
  ConsumerState<TechnicianOperationsScreen> createState() =>
      _TechnicianOperationsScreenState();
}

class _TechnicianOperationsScreenState
    extends ConsumerState<TechnicianOperationsScreen>
    with WidgetsBindingObserver {
  final _vacancyFormKey = GlobalKey<FormState>();
  final _vacancyIdCtrl = TextEditingController();
  final _coverNoteCtrl = TextEditingController();

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);
  DateTime? _selectedExceptionDate;
  final Set<int> _workingDays = {1, 2, 3, 4, 5, 6}; // 1=Mon..6=Sat, 7=Sun (UI)
  final List<String> _addedExceptions = [];
  bool _hydratedFromServer = false;
  Timer? _syncTimer;

  bool _savingSchedule = false;
  bool _savingException = false;
  bool _applyingVacancy = false;

  static const _dayLabels = <int, String>{
    1: 'Mon',
    2: 'Tue',
    3: 'Wed',
    4: 'Thu',
    5: 'Fri',
    6: 'Sat',
    7: 'Sun',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTimer = startLiveRefreshTimer(const Duration(seconds: 30), () {
      if (!mounted) return;
      _refreshLive();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshLive();
    }
  }

  void _refreshLive() {
    final userId = ref.read(currentProfileProvider).asData?.value.userId ?? '';
    ref.invalidate(myAvailabilityScheduleProvider);
    if (userId.isNotEmpty) {
      ref.invalidate(technicianAvailabilityProvider(userId));
    }
    ref.invalidate(myPromotionsListProvider);
  }

  void _hydrateFromSchedule(Map<String, dynamic> schedule) {
    if (_hydratedFromServer) return;
    final rawRules = schedule['rules'];
    final rawExceptions = schedule['exceptions'];
    if (rawRules is List && rawRules.isNotEmpty) {
      final days = <int>{};
      TimeOfDay? firstStart;
      TimeOfDay? firstEnd;
      for (final item in rawRules) {
        if (item is! Map) continue;
        final weekday = item['weekday'];
        if (weekday is num) {
          // Go weekday: 0=Sunday ... 6=Saturday -> UI: 1=Mon ... 7=Sun
          final w = weekday.toInt();
          days.add(w == 0 ? 7 : w);
        }
        firstStart ??= _parseClock(item['start_time']?.toString());
        firstEnd ??= _parseClock(item['end_time']?.toString());
      }
      if (days.isNotEmpty) {
        _workingDays
          ..clear()
          ..addAll(days);
      }
      if (firstStart != null) _startTime = firstStart;
      if (firstEnd != null) _endTime = firstEnd;
    }
    if (rawExceptions is List) {
      final dates = <String>[];
      for (final item in rawExceptions) {
        if (item is! Map) continue;
        final date = item['date']?.toString().trim() ?? '';
        if (date.isNotEmpty && !dates.contains(date)) {
          dates.add(date);
        }
      }
      _addedExceptions
        ..clear()
        ..addAll(dates);
    }
    _hydratedFromServer = true;
  }

  TimeOfDay? _parseClock(String? raw) {
    if (raw == null || !raw.contains(':')) return null;
    final parts = raw.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  String _errorMessage(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final msg = (data['message'] ?? data['error'] ?? '').toString().trim();
        if (msg.isNotEmpty) return msg;
      }
      if (error.response == null) {
        return 'Can’t connect to server. Check your internet connection.';
      }
    }
    return fallback;
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _vacancyIdCtrl.dispose();
    _coverNoteCtrl.dispose();
    super.dispose();
  }

  String _formatTimeOfDay(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatDateIso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  Future<void> _pickTime({required bool isStart}) async {
    final initial = isStart ? _startTime : _endTime;
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _pickExceptionDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedExceptionDate ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedExceptionDate = picked);
  }

  Future<void> _saveSchedule(String userId) async {
    if (_workingDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one working day.')),
      );
      return;
    }
    setState(() => _savingSchedule = true);
    try {
      await ref.read(operationsRepositoryProvider).replaceAvailability([
        for (final day in _workingDays)
          {
            // Go expects weekday 0=Sunday ... 6=Saturday.
            'weekday': day == 7 ? 0 : day,
            'start_time': _formatTimeOfDay(_startTime),
            'end_time': _formatTimeOfDay(_endTime),
            'timezone': 'Africa/Nairobi',
            'active': true,
          },
      ]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Weekly availability saved to database.'),
          ),
        );
      }
      _hydratedFromServer = false;
      ref.invalidate(myAvailabilityScheduleProvider);
      if (userId.isNotEmpty) {
        ref.invalidate(technicianAvailabilityProvider(userId));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _errorMessage(error, 'Could not save schedule. Try again.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingSchedule = false);
    }
  }

  Future<void> _addException(String userId) async {
    final d = _selectedExceptionDate;
    if (d == null) {
      await _pickExceptionDate();
      return;
    }
    final iso = _formatDateIso(d);
    setState(() => _savingException = true);
    try {
      await ref
          .read(operationsRepositoryProvider)
          .addAvailabilityException(iso);
      if (!mounted) return;
      setState(() {
        if (!_addedExceptions.contains(iso)) _addedExceptions.add(iso);
        _selectedExceptionDate = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Day off added for $iso.')));
      ref.invalidate(myAvailabilityScheduleProvider);
      if (userId.isNotEmpty) {
        ref.invalidate(technicianAvailabilityProvider(userId));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_errorMessage(error, 'Could not add day off.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingException = false);
    }
  }

  Future<void> _removeException(String userId, String iso) async {
    setState(() => _savingException = true);
    try {
      await ref
          .read(operationsRepositoryProvider)
          .deleteAvailabilityException(iso);
      if (!mounted) return;
      setState(() => _addedExceptions.remove(iso));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Day off removed for $iso.')));
      ref.invalidate(myAvailabilityScheduleProvider);
      if (userId.isNotEmpty) {
        ref.invalidate(technicianAvailabilityProvider(userId));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_errorMessage(error, 'Could not remove day off.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingException = false);
    }
  }

  Future<void> _createBoostDialog(String userId) async {
    var placement = 'directory_featured';
    var days = 7;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Boost Technician Profile'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: placement,
                decoration: const InputDecoration(labelText: 'Placement'),
                items: const [
                  DropdownMenuItem(
                    value: 'directory_featured',
                    child: Text('Directory Featured'),
                  ),
                  DropdownMenuItem(
                    value: 'home_banner',
                    child: Text('Home Spotlight'),
                  ),
                ],
                onChanged: (v) =>
                    setModalState(() => placement = v ?? placement),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<int>(
                initialValue: days,
                decoration: const InputDecoration(labelText: 'Duration'),
                items: const [
                  DropdownMenuItem(value: 7, child: Text('7 Days (KES 500)')),
                  DropdownMenuItem(value: 14, child: Text('14 Days (KES 900)')),
                  DropdownMenuItem(
                    value: 30,
                    child: Text('30 Days (KES 1,600)'),
                  ),
                ],
                onChanged: (v) => setModalState(() => days = v ?? 7),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('Create Boost'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amount = days == 30
        ? 1600.0
        : days == 14
        ? 900.0
        : 500.0;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .createPromotion(
            listingType: 'technician',
            listingId: userId,
            placement: placement,
            durationDays: days,
            amount: amount,
          );
      ref.invalidate(myPromotionsListProvider);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_errorMessage(error, 'Could not create boost.')),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final userId = ref.watch(currentProfileProvider).asData?.value.userId ?? '';
    final scheduleAsync = ref.watch(myAvailabilityScheduleProvider);
    final scheduleData = scheduleAsync.asData?.value;
    if (scheduleData != null && !_hydratedFromServer) {
      _hydrateFromSchedule(scheduleData);
    }
    final slotsAsync = ref.watch(technicianAvailabilityProvider(userId));
    final promosAsync = ref.watch(myPromotionsListProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Technician Operations'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Availability'),
              Tab(text: 'Vacancies'),
              Tab(text: 'Promotions'),
            ],
          ),
        ),
        body: ResponsivePageFrame(
          child: TabBarView(
            children: [
              // 1. Live Availability & Schedule
              RefreshIndicator(
                onRefresh: () => userId.isEmpty
                    ? Future<void>.value()
                    : ref.refresh(
                        technicianAvailabilityProvider(userId).future,
                      ),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    const _AvailabilityStatusControl(),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: SoftSurface.cardDecoration(
                        context,
                        radius: AppRadius.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.event_available_rounded,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Live Booking Slots',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Refresh slots',
                                onPressed:
                                    slotsAsync.isLoading || userId.isEmpty
                                    ? null
                                    : () => ref.invalidate(
                                        technicianAvailabilityProvider(userId),
                                      ),
                                icon: const Icon(Icons.refresh_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          slotsAsync.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: LinearProgressIndicator(),
                            ),
                            error: (_, _) => Text(
                              'Could not load current availability.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.error,
                              ),
                            ),
                            data: (slots) => slots.isEmpty
                                ? Text(
                                    'No upcoming open slots found yet. Save your weekly schedule below to publish slots.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  )
                                : Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      for (final slot in slots.take(8))
                                        Chip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(_formatSlotLabel(slot)),
                                        ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: SoftSurface.cardDecoration(
                        context,
                        radius: AppRadius.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Weekly Working Schedule',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final entry in _dayLabels.entries)
                                FilterChip(
                                  label: Text(entry.value),
                                  selected: _workingDays.contains(entry.key),
                                  onSelected: (selected) {
                                    setState(() {
                                      if (selected) {
                                        _workingDays.add(entry.key);
                                      } else {
                                        _workingDays.remove(entry.key);
                                      }
                                    });
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _pickTime(isStart: true),
                                  icon: const Icon(
                                    Icons.schedule_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Start: ${_formatTimeOfDay(_startTime)}',
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _pickTime(isStart: false),
                                  icon: const Icon(
                                    Icons.schedule_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'End: ${_formatTimeOfDay(_endTime)}',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _savingSchedule
                                  ? null
                                  : () => _saveSchedule(userId),
                              child: _savingSchedule
                                  ? SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: scheme.onPrimary,
                                      ),
                                    )
                                  : const Text('Save Schedule'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: SoftSurface.cardDecoration(
                        context,
                        radius: AppRadius.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Day-Off / Exception Date',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _pickExceptionDate,
                                  icon: const Icon(
                                    Icons.calendar_today_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _selectedExceptionDate == null
                                        ? 'Choose date'
                                        : _formatDateIso(
                                            _selectedExceptionDate!,
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              FilledButton(
                                onPressed: _savingException
                                    ? null
                                    : () => _addException(userId),
                                child: _savingException
                                    ? SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: scheme.onPrimary,
                                        ),
                                      )
                                    : const Text('Add Day Off'),
                              ),
                            ],
                          ),
                          if (_addedExceptions.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                for (final iso in _addedExceptions)
                                  InputChip(
                                    label: Text(iso),
                                    onDeleted: _savingException
                                        ? null
                                        : () => _removeException(userId, iso),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 2. ISP Vacancies
              ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: SoftSurface.cardDecoration(
                      context,
                      radius: AppRadius.lg,
                    ),
                    child: Form(
                      key: _vacancyFormKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Apply to ISP Vacancy',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Paste the Vacancy ID shared by an ISP to submit or withdraw your application.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _vacancyIdCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Vacancy ID *',
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter vacancy ID'
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            controller: _coverNoteCtrl,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Cover Letter / Experience Note',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              FilledButton(
                                onPressed: _applyingVacancy
                                    ? null
                                    : () async {
                                        if (!(_vacancyFormKey.currentState
                                                ?.validate() ??
                                            false)) {
                                          return;
                                        }
                                        setState(() => _applyingVacancy = true);
                                        try {
                                          await ref
                                              .read(
                                                operationsRepositoryProvider,
                                              )
                                              .applyVacancy(
                                                _vacancyIdCtrl.text.trim(),
                                                note: _coverNoteCtrl.text
                                                    .trim(),
                                              );
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Application submitted.',
                                                    ),
                                                  ),
                                                );
                                          }
                                        } catch (error) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      _errorMessage(
                                                        error,
                                                        'Could not submit application.',
                                                      ),
                                                    ),
                                                  ),
                                                );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(
                                              () => _applyingVacancy = false,
                                            );
                                          }
                                        }
                                      },
                                child: _applyingVacancy
                                    ? SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: scheme.onPrimary,
                                        ),
                                      )
                                    : const Text('Apply'),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              TextButton(
                                onPressed: _applyingVacancy
                                    ? null
                                    : () async {
                                        final id = _vacancyIdCtrl.text.trim();
                                        if (id.isEmpty) return;
                                        setState(() => _applyingVacancy = true);
                                        try {
                                          await ref
                                              .read(
                                                operationsRepositoryProvider,
                                              )
                                              .withdrawVacancy(id);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Application withdrawn.',
                                                    ),
                                                  ),
                                                );
                                          }
                                        } catch (error) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      _errorMessage(
                                                        error,
                                                        'Could not withdraw application.',
                                                      ),
                                                    ),
                                                  ),
                                                );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(
                                              () => _applyingVacancy = false,
                                            );
                                          }
                                        }
                                      },
                                child: const Text('Withdraw'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // 3. Promotions
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: userId.isEmpty
                            ? null
                            : () => _createBoostDialog(userId),
                        icon: const Icon(Icons.campaign_outlined),
                        label: const Text('Boost Profile'),
                      ),
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () =>
                          ref.refresh(myPromotionsListProvider.future),
                      child: promosAsync.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (_, _) => ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 80),
                            Center(
                              child: TextButton.icon(
                                onPressed: () =>
                                    ref.invalidate(myPromotionsListProvider),
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Retry loading promotions'),
                              ),
                            ),
                          ],
                        ),
                        data: (list) {
                          if (list.isEmpty) {
                            return ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 80),
                                Center(child: Text('No promotions yet.')),
                              ],
                            );
                          }
                          return ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            itemCount: list.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (ctx, i) {
                              final p = list[i];
                              return Container(
                                decoration: SoftSurface.cardDecoration(
                                  ctx,
                                  radius: AppRadius.md,
                                ),
                                child: ListTile(
                                  leading: Icon(
                                    Icons.campaign_outlined,
                                    color: scheme.primary,
                                  ),
                                  title: Text(
                                    '${p['placement'] ?? 'Boost'} · ${p['status'] ?? ''}',
                                  ),
                                  subtitle: Text(
                                    '${p['currency'] ?? 'KES'} ${p['amount'] ?? 0}',
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatSlotLabel(Map<String, dynamic> slot) {
    final rawStart =
        (slot['starts_at'] ?? slot['start'] ?? slot['start_time'] ?? '')
            .toString();
    final dt = DateTime.tryParse(rawStart)?.toLocal();
    if (dt != null) {
      return DateFormat('EEE d MMM · h:mm a').format(dt);
    }
    return rawStart.isEmpty ? 'Open slot' : rawStart;
  }
}

class _AvailabilityStatusControl extends ConsumerWidget {
  const _AvailabilityStatusControl();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(technician_state.technicianAvailabilityProvider);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Taking new work',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            current.subtitle,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<preferences.TechnicianAvailabilityStatus>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: preferences.TechnicianAvailabilityStatus.available,
                  label: Text('Available'),
                ),
                ButtonSegment(
                  value: preferences.TechnicianAvailabilityStatus.busy,
                  label: Text('Busy'),
                ),
                ButtonSegment(
                  value: preferences.TechnicianAvailabilityStatus.offDuty,
                  label: Text('Off-duty'),
                ),
              ],
              selected: {current},
              onSelectionChanged: (selection) async {
                final ok = await ref
                    .read(
                      technician_state.technicianAvailabilityProvider.notifier,
                    )
                    .setStatus(selection.first);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not update availability status.'),
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
