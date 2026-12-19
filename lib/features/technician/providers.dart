import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../core/preferences/app_preferences.dart';
import '../discovery/providers.dart';
import '../profile/providers.dart';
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

  /// Updates local controller state from a fresh backend profile fetch without
  /// issuing a redundant write back to the server.
  void syncFromBackend(bool isAvailable) {
    final next = isAvailable
        ? TechnicianAvailabilityStatus.available
        : TechnicianAvailabilityStatus.offDuty;
    if (state == next) return;
    state = next;
    try {
      ref.read(appPreferencesProvider).setTechnicianAvailability(next);
    } catch (_) {}
  }

  Future<bool> setStatus(TechnicianAvailabilityStatus status) async {
    final previous = state;
    // Optimistically update UI right away for crisp responsiveness.
    state = status;
    try {
      await ref.read(safeDioProvider).patch<Object?>(
        '/my/availability-status',
        data: {
          'availability_status': status.apiValue,
          'is_available': status == TechnicianAvailabilityStatus.available,
        },
      );
      try {
        await ref.read(appPreferencesProvider).setTechnicianAvailability(status);
      } catch (_) {}
      // Invalidate live profile & directory caches so changes show everywhere.
      ref.invalidate(technicianProfileProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(allTechniciansProvider);
      return true;
    } catch (_) {
      // Revert UI if the database write failed so we never display stale status.
      state = previous;
      return false;
    }
  }
}

final technicianAvailabilityProvider =
    NotifierProvider<
      TechnicianAvailabilityController,
      TechnicianAvailabilityStatus
    >(TechnicianAvailabilityController.new);
