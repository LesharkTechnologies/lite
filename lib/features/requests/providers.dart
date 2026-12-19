import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/job_request_repository.dart';
import 'data/customer_requests_repository.dart';
import 'data/installations_repository.dart';
import 'data/escrow_repository.dart';
import 'data/job_pairing_repository.dart';
import 'data/installation_proof_repository.dart';

final jobRequestRepositoryProvider = Provider<JobRequestRepository>(
  (ref) => JobRequestRepository(ref.watch(safeDioProvider)),
);

final customerRequestPassProvider =
    FutureProvider.autoDispose<CustomerRequestPassStatus>(
      (ref) => ref.watch(jobRequestRepositoryProvider).fetchRequestPassStatus(),
    );

final customerRequestsRepositoryProvider = Provider<CustomerRequestsRepository>(
  (ref) => CustomerRequestsRepository(ref.watch(safeDioProvider)),
);

final customerRequestsProvider =
    FutureProvider.autoDispose<List<CustomerJobRequest>>(
      (ref) => ref.watch(customerRequestsRepositoryProvider).loadMine(),
    );

final customerJobDetailProvider = FutureProvider.autoDispose
    .family<CustomerJobRequest?, String>(
      (ref, id) => ref.watch(customerRequestsRepositoryProvider).findMine(id),
    );

final customerJobApplicationsProvider = FutureProvider.autoDispose
    .family<List<CustomerJobApplication>, String>(
      (ref, id) =>
          ref.watch(customerRequestsRepositoryProvider).loadApplications(id),
    );

final installationsRepositoryProvider = Provider<InstallationsRepository>(
  (ref) => InstallationsRepository(ref.watch(safeDioProvider)),
);

final myInstallationsProvider =
    FutureProvider.autoDispose<List<CustomerInstallation>>(
      (ref) => ref.watch(installationsRepositoryProvider).loadMine(),
    );

final escrowRepositoryProvider = Provider<EscrowRepository>(
  (ref) => EscrowRepository(ref.watch(safeDioProvider)),
);

final escrowDetailProvider = FutureProvider.autoDispose
    .family<EscrowPaymentInfo?, String>(
      (ref, jobId) => ref.watch(escrowRepositoryProvider).getEscrow(jobId),
    );

final jobPairingRepositoryProvider = Provider<JobPairingRepository>(
  (ref) => JobPairingRepository(ref.watch(safeDioProvider)),
);

final jobPairingStatusProvider = FutureProvider.autoDispose
    .family<JobPairingSession?, String>(
      (ref, jobId) =>
          ref.watch(jobPairingRepositoryProvider).getPairingStatus(jobId),
    );

final installationProofRepositoryProvider =
    Provider<InstallationProofRepository>(
      (ref) => InstallationProofRepository(ref.watch(safeDioProvider)),
    );

final installationProofProvider = FutureProvider.autoDispose
    .family<InstallationProof?, String>(
      (ref, jobId) =>
          ref.watch(installationProofRepositoryProvider).getProof(jobId),
    );
