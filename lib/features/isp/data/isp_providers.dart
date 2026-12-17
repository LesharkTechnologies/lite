import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';
import 'isp_package_model.dart';
import 'isp_repository.dart';

final ispRepositoryProvider = Provider<IspRepository>((ref) {
  return IspRepository(ref.watch(safeDioProvider));
});

final myIspPackagesProvider = FutureProvider.autoDispose<List<IspPackageModel>>(
  (ref) async {
    return ref.watch(ispRepositoryProvider).getMyPackages();
  },
);

final myIspProfileProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  return ref.watch(ispRepositoryProvider).getMyProfile();
});
