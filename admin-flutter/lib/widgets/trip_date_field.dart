import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

String formatVnDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year.toString().padLeft(4, '0')}';
}

String formatIsoDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-$month-$day';
}

DateTime? parseVnDate(String value) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(value.trim());
  if (match == null) return null;
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  if (year < 1) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

class TripDateInputFormatter extends TextInputFormatter {
  const TripDateInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final oldDigits = oldValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (newValue.text.length < oldValue.text.length && digits == oldDigits) {
      digits = digits.isEmpty ? digits : digits.substring(0, digits.length - 1);
    }
    if (digits.length > 8) digits = digits.substring(0, 8);
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) buffer.write('/');
      buffer.write(digits[i]);
    }
    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

Future<DateTime?> showTripDatePickerDialog(
  BuildContext context, {
  required DateTime initialDate,
}) {
  final firstDate = DateTime(2000);
  final lastDate = DateTime(2100, 12, 31);
  final safeInitial = initialDate.isBefore(firstDate)
      ? firstDate
      : initialDate.isAfter(lastDate)
      ? lastDate
      : initialDate;
  return showDatePicker(
    context: context,
    initialDate: safeInitial,
    firstDate: firstDate,
    lastDate: lastDate,
    helpText: 'Chọn ngày chuyến',
    cancelText: 'Hủy',
    confirmText: 'Chọn',
  );
}

class TripDateField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<DateTime>? onPicked;
  final ValueChanged<String>? onChanged;
  final String labelText;
  final String? errorText;

  const TripDateField({
    super.key,
    required this.controller,
    this.onPicked,
    this.onChanged,
    this.labelText = 'Ngày',
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.datetime,
      textInputAction: TextInputAction.done,
      onChanged: onChanged,
      inputFormatters: const [TripDateInputFormatter()],
      decoration: InputDecoration(
        labelText: labelText,
        hintText: 'DD/MM/YYYY',
        errorText: errorText,
        prefixIcon: const Icon(Icons.event_outlined),
        suffixIcon: IconButton(
          key: const ValueKey('trip-date-picker'),
          tooltip: 'Chọn ngày',
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: () async {
            final picked = await showTripDatePickerDialog(
              context,
              initialDate: parseVnDate(controller.text) ?? DateTime.now(),
            );
            if (picked == null) return;
            controller.text = formatVnDate(picked);
            controller.selection = TextSelection.collapsed(
              offset: controller.text.length,
            );
            onPicked?.call(picked);
          },
        ),
      ),
    );
  }
}
