import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../core/update/app_update.dart';
import '../../core/update/app_update_models.dart';
import 'data/content_repository.dart';

final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => ContentRepository(ref.watch(safeDioProvider)),
);

final contentPagesProvider = FutureProvider.autoDispose<List<ContentPage>>(
  (ref) => ref.watch(contentRepositoryProvider).loadPages(),
);

final contentPageProvider = FutureProvider.autoDispose
    .family<ContentPage, String>(
      (ref, slug) => ref.watch(contentRepositoryProvider).loadPage(slug),
    );

final localAppVersionProvider = FutureProvider<LocalAppVersion>(
  (ref) => readLocalAppVersion(),
);

final appReleaseStatusProvider = FutureProvider.autoDispose<AppReleaseStatus?>((
  ref,
) async {
  final local = await ref.watch(localAppVersionProvider.future);
  if (local.platform == 'unknown' || local.platform == 'desktop') return null;
  try {
    return await ref
        .watch(contentRepositoryProvider)
        .checkRelease(platform: local.platform, versionCode: local.versionCode);
  } on ContentFailure {
    return null;
  }
});

final appReleasesProvider = FutureProvider.autoDispose<List<AppRelease>>((
  ref,
) async {
  final local = await ref.watch(localAppVersionProvider.future);
  return ref
      .watch(contentRepositoryProvider)
      .loadReleases(platform: local.platform == 'ios' ? 'ios' : 'android');
});

final adminContentPagesProvider = FutureProvider.autoDispose<List<ContentPage>>(
  (ref) => ref.watch(contentRepositoryProvider).adminListPages(),
);

final adminAppReleasesProvider = FutureProvider.autoDispose<List<AppRelease>>(
  (ref) => ref.watch(contentRepositoryProvider).adminListReleases(),
);
