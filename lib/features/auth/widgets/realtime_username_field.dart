import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/input_validators.dart';
import '../providers.dart';
import 'auth_split_shell.dart';

/// Real-time debounced username input field used across Registration and
/// Profile Edit.
///
/// When the user pauses typing (~550 ms):
/// - Calls `GET /auth/username/check` to verify uniqueness case-insensitively.
/// - Shows a **small green tick** (`Icons.check_circle_rounded`) when available.
/// - Shows a **circled red X** (`Icons.cancel_rounded`) when taken or invalid,
///   along with tappable 4-digit suggestions (e.g. `leshark4821`).
class RealtimeUsernameField extends ConsumerStatefulWidget {
  const RealtimeUsernameField({
    super.key,
    required this.controller,
    this.isRequired = false,
    this.useAuthDecoration = true,
    this.currentUsername = '',
    this.labelText,
    this.hintText = 'e.g. leshark',
  });

  final TextEditingController controller;
  final bool isRequired;
  final bool useAuthDecoration;
  final String currentUsername;
  final String? labelText;
  final String hintText;

  @override
  ConsumerState<RealtimeUsernameField> createState() =>
      _RealtimeUsernameFieldState();
}

class _RealtimeUsernameFieldState extends ConsumerState<RealtimeUsernameField> {
  Timer? _debounce;
  bool _checking = false;
  String _checkedValue = '';
  bool? _isAvailable;
  String _statusMessage = '';
  List<String> _suggestions = const [];
  int _requestSerial = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleControllerChanged);
    final initial = _normalize(widget.controller.text);
    if (initial.length >= 3 && !_isUnchangedOwnUsername(initial)) {
      _scheduleCheck(initial);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  String _normalize(String raw) =>
      raw.trim().replaceFirst(RegExp(r'^@+'), '');

  bool _isUnchangedOwnUsername(String candidate) {
    final own = _normalize(widget.currentUsername);
    return own.isNotEmpty && own.toLowerCase() == candidate.toLowerCase();
  }

  void _handleControllerChanged() {
    final clean = _normalize(widget.controller.text);
    if (clean == _checkedValue && (_isAvailable != null || _checking)) {
      return;
    }
    _debounce?.cancel();
    if (clean.isEmpty) {
      if (_checking || _isAvailable != null || _statusMessage.isNotEmpty) {
        setState(() {
          _checking = false;
          _checkedValue = '';
          _isAvailable = null;
          _statusMessage = '';
          _suggestions = const [];
        });
      }
      return;
    }
    if (_isUnchangedOwnUsername(clean)) {
      setState(() {
        _checking = false;
        _checkedValue = clean;
        _isAvailable = true;
        _statusMessage = 'Your current username';
        _suggestions = const [];
      });
      return;
    }
    final formatError = AppValidators.username(clean);
    if (formatError != null) {
      setState(() {
        _checking = false;
        _checkedValue = clean;
        _isAvailable = false;
        _statusMessage = formatError;
        _suggestions = const [];
      });
      return;
    }
    _scheduleCheck(clean);
  }

  void _scheduleCheck(String clean) {
    setState(() {
      _checking = true;
      _isAvailable = null;
      _statusMessage = '';
    });
    final serial = ++_requestSerial;
    _debounce = Timer(const Duration(milliseconds: 550), () async {
      try {
        final result = await ref
            .read(authRepositoryProvider)
            .checkUsername(clean);
        if (!mounted || serial != _requestSerial) return;
        setState(() {
          _checking = false;
          _checkedValue = clean;
          _isAvailable = result.available;
          _statusMessage = result.available
              ? '@${result.username} is available'
              : (result.message.isNotEmpty
                    ? result.message
                    : 'Not available');
          _suggestions = result.suggestions;
        });
      } catch (_) {
        if (!mounted || serial != _requestSerial) return;
        setState(() {
          _checking = false;
        });
      }
    });
  }

  void _pickSuggestion(String suggestion) {
    _debounce?.cancel();
    _requestSerial++;
    widget.controller.value = TextEditingValue(
      text: suggestion,
      selection: TextSelection.collapsed(offset: suggestion.length),
    );
    setState(() {
      _checking = false;
      _checkedValue = suggestion;
      _isAvailable = true;
      _statusMessage = '@$suggestion is available';
      _suggestions = const [];
    });
  }

  Widget? _buildSuffixIcon() {
    if (_checking) {
      return const Padding(
        padding: EdgeInsets.all(13),
        child: SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_isAvailable == true) {
      return Tooltip(
        message: 'Username available',
        child: Icon(
          Icons.check_circle_rounded,
          color: Colors.green.shade600,
          size: 20,
        ),
      );
    }
    if (_isAvailable == false) {
      return Tooltip(
        message: 'Username not available',
        child: Icon(
          Icons.cancel_rounded,
          color: Colors.red.shade600,
          size: 20,
        ),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final suffix = _buildSuffixIcon();

    final decoration = widget.useAuthDecoration
        ? authInputDecoration(
            context,
            hintText: widget.hintText,
            prefixIcon: Icons.alternate_email_rounded,
            suffixIcon: suffix,
          )
        : InputDecoration(
            labelText: widget.labelText ?? 'Username',
            hintText: widget.hintText,
            prefixIcon: const Icon(Icons.alternate_email_rounded),
            suffixIcon: suffix,
            border: const OutlineInputBorder(),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          controller: widget.controller,
          autofillHints: const [AutofillHints.username],
          autocorrect: false,
          decoration: decoration,
          validator: (v) {
            final value = _normalize(v ?? '');
            if (value.isEmpty) {
              return widget.isRequired
                  ? 'Username is required for technicians and providers'
                  : null;
            }
            final formatErr = AppValidators.username(value);
            if (formatErr != null) return formatErr;
            if (_checkedValue.toLowerCase() == value.toLowerCase() &&
                _isAvailable == false) {
              return _statusMessage.isNotEmpty
                  ? _statusMessage
                  : 'This username is already taken';
            }
            return null;
          },
        ),
        if (_statusMessage.isNotEmpty && !_checking) ...[
          const SizedBox(height: 5),
          Row(
            children: [
              Icon(
                _isAvailable == true
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                size: 14,
                color: _isAvailable == true
                    ? Colors.green.shade700
                    : Colors.red.shade600,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _statusMessage,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _isAvailable == true
                        ? Colors.green.shade700
                        : Colors.red.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (_isAvailable == false && _suggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Try:',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              for (final s in _suggestions)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '@$s',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => _pickSuggestion(s),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
