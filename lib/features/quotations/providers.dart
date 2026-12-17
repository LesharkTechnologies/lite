import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/quotation_repository.dart';

final quotationRepositoryProvider = Provider<QuotationRepository>(
  (ref) => QuotationRepository(ref.watch(safeDioProvider)),
);

final quotationsProvider = FutureProvider.autoDispose
    .family<List<QuotationSummary>, String?>((ref, status) {
      return ref.watch(quotationRepositoryProvider).list(status: status);
    });

final quotationProvider = FutureProvider.autoDispose
    .family<QuotationSummary, String>(
      (ref, id) => ref.watch(quotationRepositoryProvider).get(id),
    );

final quotationUnitsProvider = FutureProvider.autoDispose<List<QuotationUnit>>(
  (ref) => ref.watch(quotationRepositoryProvider).listUnits(),
);

final quotationTargetsProvider = FutureProvider.autoDispose
    .family<List<QuotationTarget>, String>(
      (ref, role) => ref.watch(quotationRepositoryProvider).listTargets(role),
    );

final quotationPdfBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, QuotationSummary>((ref, quotation) async {
      final raw = await ref
          .watch(quotationRepositoryProvider)
          .downloadPdf(quotation);
      return Uint8List.fromList(raw);
    });

final publicQuotationPdfProvider = FutureProvider.autoDispose
    .family<({QuotationSummary quotation, Uint8List bytes}), String>((
      ref,
      code,
    ) async {
      final repo = ref.watch(quotationRepositoryProvider);
      final quotation = await repo.getPublicByCode(code);
      final raw = await repo.downloadPublicPdfByCode(code);
      return (quotation: quotation, bytes: Uint8List.fromList(raw));
    });
