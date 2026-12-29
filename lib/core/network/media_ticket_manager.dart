// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../cache/media_local_store.dart';
import '../security/auth_session_coordinator.dart';
import 'media_url_policy.dart';

class MediaTicket {
  const MediaTicket({
    required this.objectKey,
    required this.token,
    required this.expiresAt,
    required this.sessionGeneration,
    this.issuedAt,
  });

  final String objectKey;
  final String token;
  final DateTime expiresAt;
  final int sessionGeneration;
  final DateTime? issuedAt;

  @override
  String toString() =>
      'MediaTicket(objectKey: $objectKey, expiresAt: $expiresAt, '
      'sessionGeneration: $sessionGeneration, token: [redacted])';
}

class ResolvedMediaUri {
  const ResolvedMediaUri({
    required this.uri,
    required this.access,
    this.expiresAt,
  });
  final Uri uri;
  final MediaAccess access;
  final DateTime? expiresAt;
}

class MediaTicketException implements Exception {
  const MediaTicketException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => 'MediaTicketException($message, status: $statusCode)';
}

class MediaTicketManager {
  MediaTicketManager({
    required Dio api,
    required AuthSessionCoordinator sessions,
    Dio? delivery,
    this.renewalMargin = const Duration(seconds: 30),
    this.maxCachedTickets = 100,
    this.maxConcurrentIssuance = 4,
  }) : _api = api,
       _sessions = sessions,
       _delivery =
           delivery ??
           Dio(
             BaseOptions(
               followRedirects: false,
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
             ),
           );

  final Dio _api;
  final Dio _delivery;
  final AuthSessionCoordinator _sessions;
  final Duration renewalMargin;
  final int maxCachedTickets;
  final int maxConcurrentIssuance;
  final LinkedHashMap<String, MediaTicket> _cache = LinkedHashMap();
  final Map<String, Future<MediaTicket>> _inFlight = {};
  final Set<CancelToken> _cancelTokens = {};
  final List<Completer<void>> _waiters = [];
  int _active = 0;
  int _epoch = 0;
  bool _disposed = false;

  Future<Uri> resolve(Uri originalUri, {bool forceRefresh = false}) async =>
      (await resolveDetailed(originalUri, forceRefresh: forceRefresh)).uri;

  Future<ResolvedMediaUri> resolveDetailed(
    Uri originalUri, {
    bool forceRefresh = false,
  }) async {
    final validated = MediaUrlPolicy.parse(originalUri.toString());
    if (validated == null) {
      throw const MediaTicketException('Media URL is not trusted');
    }
    if (validated.access == MediaAccess.unrelated) {
      return ResolvedMediaUri(
        uri: validated.original,
        access: validated.access,
      );
    }
    if (validated.access == MediaAccess.publicMedia) {
      return ResolvedMediaUri(
        uri: MediaUrlPolicy.deliveryUri(validated.objectKey!),
        access: validated.access,
      );
    }
    final ticket = await getTicket(
      validated.objectKey!,
      forceRefresh: forceRefresh,
    );
    return ResolvedMediaUri(
      uri: MediaUrlPolicy.deliveryUri(
        validated.objectKey!,
        ticket: ticket.token,
      ),
      access: validated.access,
      expiresAt: ticket.expiresAt,
    );
  }

  Future<MediaTicket> getTicket(
    String objectKey, {
    bool forceRefresh = false,
  }) async {
    if (_disposed) throw const MediaTicketException('Media session ended');
    final generation = _sessions.generation;
    final tokenRevision = _sessions.tokenRevision;
    final cacheKey = '$generation|$tokenRevision|$objectKey';
    final cachePrefix = '$generation|$tokenRevision|';
    _cache.removeWhere((key, _) => !key.startsWith(cachePrefix));
    final now = DateTime.now().toUtc();
    final cached = _cache.remove(cacheKey);
    if (!forceRefresh && cached != null && cached.expiresAt.isAfter(now)) {
      final remaining = cached.expiresAt.difference(now);
      final originallyShortLived =
          cached.issuedAt != null &&
          cached.expiresAt.difference(cached.issuedAt!) <= renewalMargin;
      if (remaining > renewalMargin ||
          (originallyShortLived && remaining > const Duration(seconds: 5))) {
        _cache[cacheKey] = cached;
        // Short-lived tickets are usable instead of causing a renewal loop.
        return cached;
      }
    }
    final pending = _inFlight[cacheKey];
    if (pending != null) return pending;
    final future = _issue(objectKey, generation, _epoch);
    _inFlight[cacheKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[cacheKey], future)) _inFlight.remove(cacheKey);
    }
  }

  Future<MediaTicket> _issue(
    String objectKey,
    int generation,
    int epoch,
  ) async {
    await _acquireSlot();
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final requestRevision = _sessions.tokenRevision;
        final cancel = CancelToken();
        _cancelTokens.add(cancel);
        try {
          final response = await _api.post<Object?>(
            '/media/access-token',
            data: {'key': objectKey},
            cancelToken: cancel,
            options: Options(headers: const {'Accept': 'application/json'}),
          );
          if (response.statusCode != 201 || response.data is! Map) {
            throw MediaTicketException(
              'Ticket service returned an invalid response',
              statusCode: response.statusCode,
            );
          }
          final root = response.data as Map;
          final data = root['data'];
          if (root['success'] != true || data is! Map) {
            throw const MediaTicketException('Ticket response is malformed');
          }
          final token = data['ticket'];
          final key = data['key'];
          final expiry = DateTime.tryParse('${data['expires_at'] ?? ''}')
              ?.toUtc();
          final expiresIn = (data['expires_in'] as num?)?.toInt();
          final now = DateTime.now().toUtc();
          if (token is! String ||
              !RegExp(r'^[0-9a-f]{64}$').hasMatch(token) ||
              key != objectKey ||
              expiry == null ||
              expiresIn == null ||
              expiresIn <= 0 ||
              expiresIn > 300 ||
              !expiry.isAfter(now)) {
            throw const MediaTicketException(
              'Ticket response failed validation',
            );
          }
          if (_disposed ||
              _epoch != epoch ||
              _sessions.generation != generation) {
            throw const MediaTicketException('Media session changed');
          }
          // Tokens rotating mid-flight revoke the previous session. Reissue
          // instead of caching or returning a ticket bound to that session.
          if (_sessions.tokenRevision != requestRevision) {
            if (attempt < 2) continue;
            throw const MediaTicketException('Media session changed');
          }
          final ticket = MediaTicket(
            objectKey: objectKey,
            token: token,
            expiresAt: expiry,
            sessionGeneration: generation,
            issuedAt: now,
          );
          final cacheKey = '$generation|$requestRevision|$objectKey';
          _cache[cacheKey] = ticket;
          while (_cache.length > maxCachedTickets) {
            _cache.remove(_cache.keys.first);
          }
          return ticket;
        } on DioException catch (error) {
          final status = error.response?.statusCode;
          if (attempt == 2 || (status != 429 && status != 503)) {
            throw MediaTicketException(
              status == 401 || status == 403
                  ? 'Media access was denied'
                  : 'Media access is temporarily unavailable',
              statusCode: status,
            );
          }
          final retryAfter = int.tryParse(
            error.response?.headers.value('retry-after') ?? '',
          );
          await Future<void>.delayed(
            retryAfter == null
                ? Duration(
                    milliseconds: 300 * (1 << attempt) + Random().nextInt(150),
                  )
                : Duration(seconds: retryAfter.clamp(1, 5)),
          );
        } finally {
          _cancelTokens.remove(cancel);
        }
      }
      throw const MediaTicketException('Media access is unavailable');
    } finally {
      _releaseSlot();
    }
  }

  Future<Uint8List> fetchImage(
    Uri originalUri, {
    int maxBytes = 25 * 1024 * 1024,
    MediaStorageTier tier = MediaStorageTier.ephemeralCache,
    bool forceRefresh = false,
    void Function(MediaTransferProgress progress)? onProgress,
  }) async {
    final canonical = originalUri.toString();
    final parsed = MediaUrlPolicy.parse(canonical);
    final protectedMedia = parsed?.access == MediaAccess.protected;
    if (!forceRefresh) {
      final cached = await MediaLocalStore.instance.getCachedBytes(
        canonical,
        tier: tier,
      );
      if (cached != null && cached.isNotEmpty) {
        onProgress?.call(
          MediaTransferProgress(
            transferredBytes: cached.length,
            totalBytes: cached.length,
          ),
        );
        return cached;
      }
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      final resolved = await resolveDetailed(
        originalUri,
        forceRefresh: forceRefresh || attempt > 0,
      );
      final cancel = CancelToken();
      _cancelTokens.add(cancel);
      try {
        final response = await _delivery.getUri<List<int>>(
          resolved.uri,
          cancelToken: cancel,
          onReceiveProgress: (received, total) {
            onProgress?.call(
              MediaTransferProgress(
                transferredBytes: received,
                totalBytes: total > 0 ? total : 0,
              ),
            );
          },
          options: Options(
            responseType: ResponseType.bytes,
            followRedirects: false,
            headers: const {'Accept': 'image/*'},
            validateStatus: (status) => status == 200,
          ),
        );
        final contentType = response.headers
            .value('content-type')
            ?.toLowerCase();
        final bytes = response.data;
        if (contentType == null ||
            !contentType.startsWith('image/') ||
            bytes == null ||
            bytes.isEmpty ||
            bytes.length > maxBytes) {
          throw const MediaTicketException('Media image response was invalid');
        }
        final result = Uint8List.fromList(bytes);
        await MediaLocalStore.instance.saveBytes(canonical, result, tier: tier);
        return result;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        // A cached ticket can be rejected right after token rotation. Force a
        // fresh ticket once; the API client also refreshes an expired token.
        if (protectedMedia &&
            attempt == 0 &&
            (status == 401 || status == 403)) {
          final objectKey = parsed?.objectKey;
          if (objectKey != null) invalidate(objectKey);
          continue;
        }
        throw MediaTicketException(
          status == 404 ? 'Media is unavailable' : 'Media could not be loaded',
          statusCode: status,
        );
      } finally {
        _cancelTokens.remove(cancel);
      }
    }
    throw const MediaTicketException('Media could not be loaded');
  }

  Future<void> _acquireSlot() async {
    if (_active < maxConcurrentIssuance) {
      _active++;
      return;
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    await waiter.future;
    _active++;
  }

  void _releaseSlot() {
    _active--;
    if (_waiters.isNotEmpty) _waiters.removeAt(0).complete();
  }

  void invalidate(String objectKey) {
    _cache.removeWhere((key, _) => key.endsWith('|$objectKey'));
  }

  void clear() {
    _epoch++;
    _cache.clear();
    _inFlight.clear();
    for (final token in _cancelTokens.toList()) {
      token.cancel('session changed');
    }
  }

  void dispose() {
    _disposed = true;
    clear();
    for (final waiter in _waiters) {
      if (!waiter.isCompleted) {
        waiter.completeError(
          const MediaTicketException('Media manager disposed'),
        );
      }
    }
    _waiters.clear();
    _delivery.close(force: true);
  }
}
