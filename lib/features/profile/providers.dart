import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(
    ref.watch(safeDioProvider),
    ref.watch(secureTokenStoreProvider),
  ),
);

final currentProfileProvider = FutureProvider.autoDispose<CurrentProfile>(
  (ref) => ref.watch(profileRepositoryProvider).loadCurrentProfile(),
);

final profileCompletionProvider =
    FutureProvider.autoDispose<ProfileCompletionReport>(
      (ref) => ref.watch(profileRepositoryProvider).getProfileCompletion(),
    );
