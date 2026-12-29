import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/customer_cards_repository.dart';
import 'data/customer_with_jobs_card.dart';
import 'data/discovery_repository.dart';
import 'data/isp_details.dart';
import 'data/isp_details_repository.dart';
import 'data/job_card.dart';
import 'data/job_cards_repository.dart';
import 'data/platform_summary.dart';
import 'data/technician_directory_repository.dart';
import 'data/technician_card.dart';

final discoveryRepositoryProvider = Provider<DiscoveryRepository>((ref) {
  final dio = ref.watch(safeDioProvider);
  final preferences = ref.watch(appPreferencesProvider);
  return DiscoveryRepository(dio, preferences.sharedPreferences);
});

final featuredIspsProvider = FutureProvider.autoDispose
    .family<IspDiscoverySnapshot, String?>(
      (ref, county) =>
          ref.watch(discoveryRepositoryProvider).loadIsps(county: county),
    );

final allIspsProvider = FutureProvider.autoDispose
    .family<IspDiscoverySnapshot, String?>(
      (ref, county) => ref
          .watch(discoveryRepositoryProvider)
          .loadIsps(county: county, limit: 100),
    );

final searchIspsProvider = FutureProvider.autoDispose
    .family<IspDiscoverySnapshot, String>((ref, query) {
      final repository = ref.watch(discoveryRepositoryProvider);
      final county = ref.watch(selectedCountyProvider);
      return repository.searchIsps(query, county: county);
    });

final ispDetailsRepositoryProvider = Provider<IspDetailsRepository>(
  (ref) => IspDetailsRepository(ref.watch(safeDioProvider)),
);

final ispProfileProvider = FutureProvider.autoDispose
    .family<IspProfile, String>(
      (ref, id) => ref.watch(ispDetailsRepositoryProvider).loadProfile(id),
    );

final ispPackagesProvider = FutureProvider.autoDispose
    .family<List<IspPackage>, String>(
      (ref, id) => ref.watch(ispDetailsRepositoryProvider).loadPackages(id),
    );

final comparisonPackagesProvider = FutureProvider.autoDispose
    .family<List<IspPackage>, String?>(
      (ref, county) => ref
          .watch(ispDetailsRepositoryProvider)
          .loadAllPackages(county: county),
    );

final technicianDirectoryRepositoryProvider =
    Provider<TechnicianDirectoryRepository>(
      (ref) => TechnicianDirectoryRepository(ref.watch(safeDioProvider)),
    );

final technicianDirectoryProvider = FutureProvider.autoDispose
    .family<List<TechnicianDirectoryCard>, String?>(
      (ref, county) =>
          ref.watch(technicianDirectoryRepositoryProvider).load(county: county),
    );

final allTechniciansProvider = FutureProvider.autoDispose
    .family<List<TechnicianDirectoryCard>, String?>(
      (ref, county) => ref
          .watch(technicianDirectoryRepositoryProvider)
          .load(county: county, limit: 100),
    );

final technicianSearchProvider = FutureProvider.autoDispose
    .family<List<TechnicianDirectoryCard>, String>((ref, query) {
      final county = ref.watch(selectedCountyProvider);
      return ref
          .watch(technicianDirectoryRepositoryProvider)
          .search(query, county: county);
    });

final technicianByIdProvider = FutureProvider.autoDispose
    .family<TechnicianDirectoryCard?, String>((ref, id) {
      return ref.watch(technicianDirectoryRepositoryProvider).getById(id);
    });

final publicJobCardsRepositoryProvider = Provider<PublicJobCardsRepository>(
  (ref) => PublicJobCardsRepository(ref.watch(safeDioProvider)),
);

final publicJobCardsProvider = FutureProvider.autoDispose
    .family<List<PublicJobCard>, String?>(
      (ref, county) =>
          ref.watch(publicJobCardsRepositoryProvider).load(county: county),
    );

final allPublicJobsProvider = FutureProvider.autoDispose
    .family<List<PublicJobCard>, String?>(
      (ref, county) => ref
          .watch(publicJobCardsRepositoryProvider)
          .load(county: county, limit: 100),
    );

final publicCustomerCardsRepositoryProvider =
    Provider<PublicCustomerCardsRepository>(
      (ref) => PublicCustomerCardsRepository(ref.watch(safeDioProvider)),
    );

final allCustomersWithJobsProvider = FutureProvider.autoDispose
    .family<List<CustomerWithJobsCard>, String?>(
      (ref, county) => ref
          .watch(publicCustomerCardsRepositoryProvider)
          .load(county: county, limit: 100),
    );

final platformSummaryProvider = FutureProvider.autoDispose
    .family<PlatformSummary, String?>((ref, county) {
      return ref
          .watch(discoveryRepositoryProvider)
          .loadPlatformSummary(county: county);
    });
