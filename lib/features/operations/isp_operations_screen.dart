import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../profile/providers.dart';
import 'data/operations_repository.dart';

class IspOperationsScreen extends ConsumerStatefulWidget {
  const IspOperationsScreen({super.key});

  @override
  ConsumerState<IspOperationsScreen> createState() =>
      _IspOperationsScreenState();
}

class _IspOperationsScreenState extends ConsumerState<IspOperationsScreen> {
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

  Future<void> _addTechnicianDialog() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Technician'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full name *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: userCtrl,
                  decoration: const InputDecoration(labelText: 'Username *'),
                  validator: (v) =>
                      (v == null || v.trim().length < 3) ? 'Min 3 chars' : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone (+254...) *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email (optional)'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password (min 8 chars) *'),
                  validator: (v) =>
                      (v == null || v.length < 8) ? 'Min 8 characters' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(operationsRepositoryProvider).addTechnician(
              name: nameCtrl.text.trim(),
              username: userCtrl.text.trim(),
              phone: phoneCtrl.text.trim(),
              password: passCtrl.text,
              email: emailCtrl.text.trim(),
            );
        ref.invalidate(myTechniciansListProvider);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_errorMessage(e, 'Could not add technician.'))),
          );
        }
      }
    }
    nameCtrl.dispose();
    userCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _addVacancyDialog() async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final countyCtrl = TextEditingController();
    final slotsCtrl = TextEditingController(text: '1');
    var serviceType = 'Fiber Splicing';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Post Vacancy'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Role title *'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: serviceType,
                    decoration: const InputDecoration(labelText: 'Service Type *'),
                    items: const [
                      DropdownMenuItem(value: 'Fiber Splicing', child: Text('Fiber Splicing')),
                      DropdownMenuItem(value: 'Wi-Fi / LAN Setup', child: Text('Wi-Fi / LAN Setup')),
                      DropdownMenuItem(value: 'Network Maintenance', child: Text('Network Maintenance')),
                      DropdownMenuItem(value: 'CCTV & Security', child: Text('CCTV & Security')),
                    ],
                    onChanged: (v) => setModalState(() => serviceType = v ?? serviceType),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: countyCtrl,
                          decoration: const InputDecoration(labelText: 'County'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextFormField(
                          controller: slotsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Slots'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        await ref.read(operationsRepositoryProvider).createVacancy(
              title: titleCtrl.text.trim(),
              serviceType: serviceType,
              description: descCtrl.text.trim(),
              slots: int.tryParse(slotsCtrl.text.trim()) ?? 1,
              county: countyCtrl.text.trim(),
            );
        ref.invalidate(myVacanciesListProvider);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not post vacancy: $e')),
          );
        }
      }
    }
    titleCtrl.dispose();
    descCtrl.dispose();
    countyCtrl.dispose();
    slotsCtrl.dispose();
  }

  Future<void> _addCoverageDialog() async {
    final countyCtrl = TextEditingController();
    final townCtrl = TextEditingController();
    final estateCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Coverage Area'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: countyCtrl, decoration: const InputDecoration(labelText: 'County')),
            const SizedBox(height: AppSpacing.sm),
            TextField(controller: townCtrl, decoration: const InputDecoration(labelText: 'Town')),
            const SizedBox(height: AppSpacing.sm),
            TextField(controller: estateCtrl, decoration: const InputDecoration(labelText: 'Estate')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok == true && countyCtrl.text.trim().isNotEmpty) {
      final repo = ref.read(operationsRepositoryProvider);
      await repo.addCoverageArea(
        county: countyCtrl.text.trim(),
        town: townCtrl.text.trim(),
        estate: estateCtrl.text.trim(),
      );
      await repo.upsertServiceability(
        county: countyCtrl.text.trim(),
        town: townCtrl.text.trim(),
        estate: estateCtrl.text.trim(),
      );
      ref.invalidate(myCoverageListProvider);
    }
    countyCtrl.dispose();
    townCtrl.dispose();
    estateCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final techsAsync = ref.watch(myTechniciansListProvider);
    final vacanciesAsync = ref.watch(myVacanciesListProvider);
    final coverageAsync = ref.watch(myCoverageListProvider);
    final promosAsync = ref.watch(myPromotionsListProvider);
    final userId = ref.watch(currentProfileProvider).asData?.value.userId ?? '';

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('ISP Operations'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Technicians'),
              Tab(text: 'Vacancies'),
              Tab(text: 'Coverage'),
              Tab(text: 'Promotions'),
            ],
          ),
        ),
        body: ResponsivePageFrame(
          child: TabBarView(
          children: [
            // 1. Technicians
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _addTechnicianDialog,
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                          label: const Text('Add Tech'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            final idCtrl = TextEditingController();
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Link Existing Technician'),
                                content: TextField(
                                  controller: idCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Technician ID',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dCtx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(dCtx, true),
                                    child: const Text('Link'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true && idCtrl.text.trim().isNotEmpty) {
                              await ref
                                  .read(operationsRepositoryProvider)
                                  .linkTechnician(idCtrl.text.trim());
                              ref.invalidate(myTechniciansListProvider);
                            }
                            idCtrl.dispose();
                          },
                          icon: const Icon(Icons.link_rounded),
                          label: const Text('Link Tech'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: techsAsync.when(
                    loading: () => const AppSkeletonList(itemCount: 4),
                    error: (_, _) => SystemStateView(
                      variant: SystemStateVariant.offline,
                      statusLabel: 'Technicians unavailable',
                      title: 'Could not load technicians',
                      body: 'Check your connection and try again.',
                      primaryLabel: 'Try again',
                      onPrimary: () => ref.invalidate(myTechniciansListProvider),
                    ),
                    data: (list) {
                      if (list.isEmpty) {
                        return const Center(child: Text('No technicians linked yet.'));
                      }
                      return RefreshIndicator(
                        onRefresh: () =>
                            ref.refresh(myTechniciansListProvider.future),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (ctx, i) {
                            final t = list[i];
                            final id = (t['id'] ?? t['technician_id'] ?? '').toString();
                            final status = (t['status'] ?? 'active').toString();
                            return Container(
                              decoration: SoftSurface.cardDecoration(
                                ctx,
                                radius: AppRadius.md,
                              ),
                              child: ListTile(
                              title: Text((t['name'] ?? t['display_name'] ?? 'Technician').toString()),
                              subtitle: Text('${t['phone'] ?? ''} · $status'),
                              trailing: PopupMenuButton<String>(
                                onSelected: (action) async {
                                  final repo = ref.read(operationsRepositoryProvider);
                                  final messenger = ScaffoldMessenger.of(ctx);
                                  try {
                                    if (action == 'suspended' || action == 'active') {
                                      await repo.setTechnicianStatus(id, action);
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            action == 'suspended'
                                                ? 'Technician suspended.'
                                                : 'Technician activated.',
                                          ),
                                        ),
                                      );
                                    } else if (action == 'work_request') {
                                      final titleCtrl = TextEditingController();
                                      final descCtrl = TextEditingController();
                                      final ok = await showDialog<bool>(
                                        context: ctx,
                                        builder: (dCtx) => AlertDialog(
                                          title: const Text('Send Work Request'),
                                          content: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              TextField(
                                                controller: titleCtrl,
                                                decoration: const InputDecoration(labelText: 'Job Title'),
                                              ),
                                              const SizedBox(height: AppSpacing.sm),
                                              TextField(
                                                controller: descCtrl,
                                                maxLines: 3,
                                                decoration: const InputDecoration(labelText: 'Description'),
                                              ),
                                            ],
                                          ),
                                          actions: [
                                            TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
                                            FilledButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('Send')),
                                          ],
                                        ),
                                      );
                                      if (ok == true && titleCtrl.text.trim().isNotEmpty) {
                                        await repo.sendTechnicianWorkRequest(
                                          technicianId: id,
                                          title: titleCtrl.text.trim(),
                                          description: descCtrl.text.trim(),
                                        );
                                        messenger.showSnackBar(
                                          const SnackBar(content: Text('Work request sent.')),
                                        );
                                      }
                                      titleCtrl.dispose();
                                      descCtrl.dispose();
                                    } else if (action == 'remove') {
                                      final confirmed = await showDialog<bool>(
                                        context: ctx,
                                        builder: (dCtx) => AlertDialog(
                                          title: const Text('Remove technician?'),
                                          content: const Text('This technician will be unlinked from your ISP.'),
                                          actions: [
                                            TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
                                            FilledButton(onPressed: () => Navigator.pop(dCtx, true), child: const Text('Remove')),
                                          ],
                                        ),
                                      );
                                      if (confirmed != true) return;
                                      await repo.removeTechnician(id);
                                      messenger.showSnackBar(
                                        const SnackBar(content: Text('Technician removed.')),
                                      );
                                    }
                                    ref.invalidate(myTechniciansListProvider);
                                  } catch (_) {
                                    messenger.showSnackBar(
                                      const SnackBar(content: Text('Could not update technician. Please try again.')),
                                    );
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'work_request', child: Text('Send Work Request')),
                                  if (status != 'suspended')
                                    const PopupMenuItem(value: 'suspended', child: Text('Suspend')),
                                  if (status != 'active')
                                    const PopupMenuItem(value: 'active', child: Text('Activate')),
                                  const PopupMenuItem(value: 'remove', child: Text('Remove')),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      );
                    },
                  ),
                ),
              ],
            ),
            // 2. Vacancies
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _addVacancyDialog,
                      icon: const Icon(Icons.work_outline_rounded),
                      label: const Text('Post New Vacancy'),
                    ),
                  ),
                ),
                Expanded(
                  child: vacanciesAsync.when(
                    loading: () => const AppSkeletonList(itemCount: 4),
                    error: (_, _) => SystemStateView(
                      variant: SystemStateVariant.offline,
                      statusLabel: 'Vacancies unavailable',
                      title: 'Could not load vacancies',
                      body: 'Check your connection and try again.',
                      primaryLabel: 'Try again',
                      onPrimary: () => ref.invalidate(myVacanciesListProvider),
                    ),
                    data: (list) {
                      if (list.isEmpty) {
                        return const Center(child: Text('No active vacancies posted.'));
                      }
                      return RefreshIndicator(
                        onRefresh: () =>
                            ref.refresh(myVacanciesListProvider.future),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (ctx, i) {
                            final v = list[i];
                            final id = (v['id'] ?? '').toString();
                            return Container(
                              decoration: SoftSurface.cardDecoration(
                                ctx,
                                radius: AppRadius.md,
                              ),
                              child: ListTile(
                              title: Text((v['title'] ?? 'Vacancy').toString()),
                              subtitle: Text((v['description'] ?? '').toString()),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'View applications',
                                    icon: const Icon(Icons.people_outline_rounded),
                                    onPressed: () async {
                                      final repo = ref.read(operationsRepositoryProvider);
                                      final apps = await repo.vacancyApplications(id);
                                      if (!ctx.mounted) return;
                                      showDialog<void>(
                                        context: ctx,
                                        builder: (dCtx) => AlertDialog(
                                          title: const Text('Applications'),
                                          content: SizedBox(
                                            width: 340,
                                            child: apps.isEmpty
                                                ? const Text('No applications yet.')
                                                : Column(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      for (final a in apps)
                                                        ListTile(
                                                          contentPadding: EdgeInsets.zero,
                                                          title: Text('${a['technician_name'] ?? a['applicant_id'] ?? 'Applicant'}'),
                                                          subtitle: Text('${a['status'] ?? 'pending'}'),
                                                          trailing: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              IconButton(
                                                                icon: const Icon(Icons.check_rounded),
                                                                onPressed: () async {
                                                                  await repo.decideApplication(id, (a['id'] ?? '').toString(), 'accepted');
                                                                  if (dCtx.mounted) Navigator.pop(dCtx);
                                                                },
                                                              ),
                                                              IconButton(
                                                                icon: const Icon(Icons.close_rounded),
                                                                onPressed: () async {
                                                                  await repo.decideApplication(id, (a['id'] ?? '').toString(), 'rejected');
                                                                  if (dCtx.mounted) Navigator.pop(dCtx);
                                                                },
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(dCtx),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Close vacancy',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () async {
                                      await ref.read(operationsRepositoryProvider).closeVacancy(id);
                                      ref.invalidate(myVacanciesListProvider);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      );
                    },
                  ),
                ),
              ],
            ),
            // 3. Coverage & Serviceability
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _addCoverageDialog,
                          icon: const Icon(Icons.add_location_alt_outlined),
                          label: const Text('Add Area'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            final nameCtrl = TextEditingController();
                            final countyCtrl = TextEditingController();
                            final coordsCtrl = TextEditingController(
                              text: '36.81,-1.28; 36.83,-1.28; 36.83,-1.30; 36.81,-1.30; 36.81,-1.28',
                            );
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Add Coverage Polygon'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextField(
                                      controller: nameCtrl,
                                      decoration: const InputDecoration(labelText: 'Zone Name'),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    TextField(
                                      controller: countyCtrl,
                                      decoration: const InputDecoration(labelText: 'County'),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    TextField(
                                      controller: coordsCtrl,
                                      maxLines: 2,
                                      decoration: const InputDecoration(
                                        labelText: 'Lng,Lat pairs (; separated)',
                                      ),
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
                                    child: const Text('Save'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                              final pairs = coordsCtrl.text
                                  .split(';')
                                  .map((s) => s.trim().split(','))
                                  .where((p) => p.length == 2)
                                  .map((p) => [
                                        double.tryParse(p[0].trim()) ?? 0.0,
                                        double.tryParse(p[1].trim()) ?? 0.0,
                                      ])
                                  .toList();
                              if (pairs.length >= 4) {
                                await ref
                                    .read(operationsRepositoryProvider)
                                    .createCoveragePolygon(
                                      name: nameCtrl.text.trim(),
                                      county: countyCtrl.text.trim(),
                                      coordinates: pairs,
                                    );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Coverage polygon saved.')),
                                  );
                                }
                              }
                            }
                            nameCtrl.dispose();
                            countyCtrl.dispose();
                            coordsCtrl.dispose();
                          },
                          icon: const Icon(Icons.pentagon_outlined),
                          label: const Text('Add Polygon'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: coverageAsync.when(
                    loading: () => const AppSkeletonList(itemCount: 4),
                    error: (_, _) => SystemStateView(
                      variant: SystemStateVariant.offline,
                      statusLabel: 'Coverage unavailable',
                      title: 'Could not load coverage areas',
                      body: 'Check your connection and try again.',
                      primaryLabel: 'Try again',
                      onPrimary: () => ref.invalidate(myCoverageListProvider),
                    ),
                    data: (list) {
                      if (list.isEmpty) {
                        return const Center(child: Text('No coverage areas configured yet.'));
                      }
                      return RefreshIndicator(
                        onRefresh: () => ref.refresh(myCoverageListProvider.future),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (ctx, i) {
                            final c = list[i];
                            final id = (c['id'] ?? '').toString();
                            return Container(
                              decoration: SoftSurface.cardDecoration(
                                ctx,
                                radius: AppRadius.md,
                              ),
                              child: ListTile(
                              leading: const Icon(Icons.location_on_outlined),
                              title: Text('${c['county'] ?? ''} ${c['town'] ?? ''}'),
                              subtitle: Text((c['estate'] ?? '').toString()),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  final repo = ref.read(operationsRepositoryProvider);
                                  if (c['geometry'] != null) {
                                    await repo.deleteCoveragePolygon(id);
                                  } else {
                                    await repo.deleteCoverageArea(id);
                                    try {
                                      await repo.deleteServiceability(id);
                                    } catch (_) {}
                                  }
                                  ref.invalidate(myCoverageListProvider);
                                },
                              ),
                            ),
                          );
                        },
                      ),
                      );
                    },
                  ),
                ),
              ],
            ),
            // 4. Promotions
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: userId.isEmpty
                          ? null
                          : () async {
                              await ref.read(operationsRepositoryProvider).createPromotion(
                                    listingType: 'isp',
                                    listingId: userId,
                                    placement: 'home_banner',
                                    durationDays: 7,
                                    amount: 1500,
                                  );
                              ref.invalidate(myPromotionsListProvider);
                            },
                      icon: const Icon(Icons.campaign_outlined),
                      label: const Text('Create 7-Day Promotion'),
                    ),
                  ),
                ),
                Expanded(
                  child: promosAsync.when(
                    loading: () => const AppSkeletonList(itemCount: 4),
                    error: (_, _) => SystemStateView(
                      variant: SystemStateVariant.offline,
                      statusLabel: 'Promotions unavailable',
                      title: 'Could not load promotions',
                      body: 'Check your connection and try again.',
                      primaryLabel: 'Try again',
                      onPrimary: () =>
                          ref.invalidate(myPromotionsListProvider),
                    ),
                    data: (list) {
                      if (list.isEmpty) {
                        return const Center(child: Text('No promotions created yet.'));
                      }
                      return RefreshIndicator(
                        onRefresh: () =>
                            ref.refresh(myPromotionsListProvider.future),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (ctx, i) {
                            final p = list[i];
                            final id = (p['id'] ?? '').toString();
                            return Container(
                              decoration: SoftSurface.cardDecoration(
                                ctx,
                                radius: AppRadius.md,
                              ),
                              child: ListTile(
                              leading: const Icon(Icons.bolt_rounded),
                              title: Text('${p['placement'] ?? 'Promotion'} · ${p['status'] ?? ''}'),
                              subtitle: Text('${p['currency'] ?? 'KES'} ${p['amount'] ?? 0}'),
                              trailing: PopupMenuButton<String>(
                                onSelected: (action) async {
                                  final repo = ref.read(operationsRepositoryProvider);
                                  if (action == 'renew') {
                                    await repo.renewPromotion(id);
                                    ref.invalidate(myPromotionsListProvider);
                                  } else if (action == 'insights') {
                                    final insights = await repo.promotionInsights(id);
                                    final enquiries = await repo.promotionEnquiries(id);
                                    if (ctx.mounted) {
                                      showDialog<void>(
                                        context: ctx,
                                        builder: (dCtx) => AlertDialog(
                                          title: const Text('Promotion Insights'),
                                          content: Text(
                                            'Impressions: ${insights['impressions'] ?? 0}\n'
                                            'Clicks: ${insights['clicks'] ?? 0}\n'
                                            'Enquiries: ${enquiries.length}',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(dCtx),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                  } else if (action == 'cancel') {
                                    await repo.cancelPromotion(id);
                                    ref.invalidate(myPromotionsListProvider);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'insights', child: Text('Insights & Enquiries')),
                                  PopupMenuItem(value: 'renew', child: Text('Renew (7 Days)')),
                                  PopupMenuItem(value: 'cancel', child: Text('Cancel')),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      );
                    },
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
}
