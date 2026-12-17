import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../core/preferences/app_preferences.dart';
import 'data/technician_repository.dart';

final technicianRepositoryProvider = Provider<TechnicianRepository>(
  (ref) => TechnicianRepository(ref.watch(safeDioProvider)),
);

final technicianAvailableJobsProvider =
    FutureProvider.autoDispose<List<TechnicianJob>>(
      (ref) => ref.watch(technicianRepositoryProvider).loadAvailableJobs(),
    );

final technicianMyJobsProvider = FutureProvider.autoDispose
    .family<List<TechnicianJob>, String?>(
      (ref, status) =>
          ref.watch(technicianRepositoryProvider).loadMyJobs(status: status),
    );

final technicianPortfolioProvider =
    FutureProvider.autoDispose<List<TechnicianPortfolioPost>>(
      (ref) => ref.watch(technicianRepositoryProvider).loadPortfolio(),
    );

final technicianEarningsProvider = FutureProvider.autoDispose
    .family<TechnicianEarnings, String>(
      (ref, period) =>
          ref.watch(technicianRepositoryProvider).loadEarnings(period: period),
    );

final technicianProfileProvider =
    FutureProvider.autoDispose<TechnicianProfileData>(
      (ref) => ref.watch(technicianRepositoryProvider).loadProfile(),
    );

class TechnicianAvailabilityController
    extends Notifier<TechnicianAvailabilityStatus> {
  @override
  TechnicianAvailabilityStatus build() {
    try {
      return ref.watch(appPreferencesProvider).technicianAvailability;
    } catch (_) {
      return TechnicianAvailabilityStatus.available;
    }
  }

  Future<void> setStatus(TechnicianAvailabilityStatus status) async {
    state = status;
    try {
      await ref.read(appPreferencesProvider).setTechnicianAvailability(status);
    } catch (_) {}
    // Best-effort sync to backend technician profile if supported.
    try {
      await ref.read(safeDioProvider).patch<Object?>(
        '/technician/availability',
        data: {'availability_status': status.apiValue},
      );
    } catch (_) {}
  }
}

final technicianAvailabilityProvider =
    NotifierProvider<
      TechnicianAvailabilityController,
      TechnicianAvailabilityStatus
    >(TechnicianAvailabilityController.new);
