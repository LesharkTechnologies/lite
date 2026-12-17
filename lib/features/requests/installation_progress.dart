enum InstallationStepState { done, current, upcoming }

class InstallationProgressStep {
  const InstallationProgressStep({
    required this.id,
    required this.label,
    required this.detail,
    required this.state,
  });

  final String id;
  final String label;
  final String detail;
  final InstallationStepState state;

  bool get isDone => state == InstallationStepState.done;
  bool get isCurrent => state == InstallationStepState.current;
}

class InstallationProgress {
  const InstallationProgress({
    required this.headline,
    required this.steps,
    required this.currentIndex,
    required this.isCancelled,
    this.isStopped = false,
  });

  final String headline;
  final List<InstallationProgressStep> steps;
  final int currentIndex;
  final bool isCancelled;
  final bool isStopped;

  double get fraction {
    if (isStopped || steps.isEmpty) return 0;
    if (currentIndex < 0) return 0;
    return ((currentIndex + 1) / steps.length).clamp(0.0, 1.0);
  }

  static const List<String> labels = [
    'Requested',
    'Quoted',
    'Tech assigned',
    'En route',
    'Installing',
    'Speed verified',
    'Completed',
  ];

  static InstallationProgress fromStatus({
    required String status,
    bool hasQuote = false,
  }) {
    final normalised = status.trim().toLowerCase();
    final cancelled = normalised == 'cancelled' || normalised == 'canceled';
    final closed =
        normalised == 'unavailable' ||
        normalised == 'lost' ||
        normalised == 'rejected';

    final currentIndex = switch (normalised) {
      'open' || 'pending' => hasQuote ? 1 : 0,
      'viewed' => 0,
      'quoted' => 1,
      'accepted' => 2,
      'assigned' => 2,
      'scheduled' => 3,
      'in_progress' => 4,
      'completed' => 6,
      'cancelled' || 'canceled' => -1,
      _ => hasQuote ? 1 : 0,
    };

    final details = <String>[
      'Your installation request was submitted.',
      hasQuote
          ? 'Provider quotations have been received.'
          : 'Waiting for provider quotations.',
      switch (normalised) {
        'accepted' =>
          'A provider accepted the request. Technician assignment is pending.',
        'assigned' ||
        'scheduled' ||
        'in_progress' ||
        'completed' => 'A technician is assigned to this installation.',
        _ => 'A technician will be assigned after a provider is selected.',
      },
      normalised == 'scheduled'
          ? 'The visit is scheduled. Contact the technician before travelling.'
          : 'Shown here once the visit is scheduled.',
      switch (normalised) {
        'in_progress' => 'Work is currently in progress.',
        'completed' => 'Installation work has been completed.',
        _ => 'Starts when the technician begins the installation.',
      },
      normalised == 'completed'
          ? 'Confirmed in the completion record.'
          : 'Checked before the installation is closed.',
      normalised == 'completed'
          ? 'Installation closed successfully.'
          : 'The final step after confirmation.',
    ];

    final completed = normalised == 'completed';
    final steps = <InstallationProgressStep>[];
    for (var index = 0; index < labels.length; index++) {
      final state = cancelled
          ? (index == 0
                ? InstallationStepState.done
                : InstallationStepState.upcoming)
          : closed
          ? (index == 0
                ? InstallationStepState.done
                : InstallationStepState.upcoming)
          : completed
          ? InstallationStepState.done
          : index < currentIndex
          ? InstallationStepState.done
          : index == currentIndex
          ? InstallationStepState.current
          : InstallationStepState.upcoming;
      steps.add(
        InstallationProgressStep(
          id: 'stage_$index',
          label: labels[index],
          detail: details[index],
          state: state,
        ),
      );
    }

    return InstallationProgress(
      headline: cancelled
          ? 'Request cancelled'
          : normalised == 'unavailable'
          ? 'Unavailable in this area'
          : normalised == 'lost'
          ? 'Request closed'
          : normalised == 'rejected'
          ? 'Request not accepted'
          : normalised == 'completed'
          ? 'Installation completed'
          : currentIndex >= 0
          ? labels[currentIndex]
          : 'Installation update',
      steps: List.unmodifiable(steps),
      currentIndex: currentIndex,
      isCancelled: cancelled,
      isStopped: cancelled || closed,
    );
  }
}

String installationStatusLabel(String status) {
  return switch (status.trim().toLowerCase()) {
    'open' => 'Request received',
    'pending' => 'Request received',
    'viewed' => 'Providers reviewing',
    'quoted' => 'Quotation received',
    'accepted' => 'Provider accepted',
    'assigned' => 'Technician assigned',
    'scheduled' => 'Visit scheduled',
    'in_progress' => 'Installation in progress',
    'completed' => 'Connected',
    'cancelled' || 'canceled' => 'Cancelled',
    'unavailable' => 'Unavailable in this area',
    'lost' => 'Closed',
    _ => 'Installation update',
  };
}
