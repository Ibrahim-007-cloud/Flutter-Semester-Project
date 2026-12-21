const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _two(int value) => value.toString().padLeft(2, '0');

/// Human readable local date/time without pulling in `intl`.
String formatDateTime(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  return '${_months[local.month - 1]} ${local.day}, ${local.year} · '
      '${_two(local.hour)}:${_two(local.minute)}';
}

String formatDate(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  return '${_months[local.month - 1]} ${local.day}, ${local.year}';
}

/// Win percentage, or an em dash before the first finished match.
String formatWinRate(int won, int played) {
  if (played <= 0) return '—';
  return '${((won / played) * 100).round()}%';
}

/// `m:ss` clock for match timers.
String formatClock(int totalSeconds) {
  final seconds = totalSeconds < 0 ? 0 : totalSeconds;
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${_two(s)}';
}

/// Amount of time the app has been searching/connected, e.g. `0:07`.
String formatElapsed(Duration duration) => formatClock(duration.inSeconds);
