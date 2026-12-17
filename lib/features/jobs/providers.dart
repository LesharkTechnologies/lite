import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/job_detail_repository.dart';

final jobDetailRepositoryProvider = Provider<JobDetailRepository>(
  (ref) => JobDetailRepository(ref.watch(safeDioProvider)),
);

final jobDetailProvider = FutureProvider.autoDispose.family<JobDetail, String>(
  (ref, id) => ref.watch(jobDetailRepositoryProvider).load(id),
);
