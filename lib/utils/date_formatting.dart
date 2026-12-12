const List<String> _shortMonthsId = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// Memformat tanggal dan waktu singkat (`dd/MM/yyyy HH:mm`).
String formatDateTimeShort(DateTime? value, {String fallback = '-'}) {
  if (value == null) return fallback;
  final local = value.toLocal();
  return '${_twoDigits(local.day)}/${_twoDigits(local.month)}/${local.year} '
      '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

/// Memformat tanggal menengah berbahasa Indonesia (`d MMM yyyy`).
String formatDateMedium(DateTime? value, {String fallback = '-'}) {
  if (value == null) return fallback;
  final local = value.toLocal();
  return '${local.day} ${_shortMonthsId[local.month - 1]} ${local.year}';
}

/// Memformat tanggal dan waktu menengah berbahasa Indonesia (`d MMM yyyy, HH:mm`).
String formatDateTimeMedium(DateTime? value, {String fallback = '-'}) {
  if (value == null) return fallback;
  final local = value.toLocal();
  return '${local.day} ${_shortMonthsId[local.month - 1]} ${local.year}, '
      '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}
