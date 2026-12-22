import 'dart:math';

String money(dynamic cents) {
  final value = int.tryParse('${cents ?? 0}') ?? 0;
  final rupees = value / 100;
  final whole = rupees == rupees.roundToDouble();
  final text = whole ? rupees.toStringAsFixed(0) : rupees.toStringAsFixed(2);
  final parts = text.split('.');
  final chars = parts[0].split('').reversed.toList();
  final grouped = <String>[];
  for (var i = 0; i < chars.length; i++) {
    if (i > 0 && i % 3 == 0) grouped.add(',');
    grouped.add(chars[i]);
  }
  final integer = grouped.reversed.join();
  return 'Rs $integer${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String todayIso() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

String requestKey() {
  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final r = Random.secure();
  return List.generate(28, (_) => chars[r.nextInt(chars.length)]).join();
}

List<Map<String, dynamic>> mapList(dynamic input) {
  if (input is! List) return const [];
  return input.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}


/// Server-submitted financial requests only, in integer paisa.
/// Package changes store both amount and new_amount; count the cash once.
/// Local unsynced requests are deliberately not included in this server total.
int awaitingApprovalCents(dynamic rawRequests, {dynamic fallback}) {
  int positiveCents(dynamic value) {
    final cents = int.tryParse('${value ?? ''}') ?? 0;
    return cents > 0 ? cents : 0;
  }

  // Compatibility for an old cached API response without request details.
  if (rawRequests is! List) return positiveCents(fallback);

  var total = 0;
  for (final request in rawRequests.whereType<Map>()) {
    if (request['status'] != 'Pending') continue;
    final kind = request['kind'];
    if (kind != 'payment' && kind != 'package_upgrade') continue;
    final payload = request['payload'];
    if (payload is! Map) continue;
    final amount = kind == 'package_upgrade'
        ? (payload['amount'] ?? payload['new_amount'])
        : payload['amount'];
    total += positiveCents(amount);
  }
  return total;
}

/// Canonical Pakistani mobile and CNIC input validation for New Connection.
String? connectionPhoneError(String value) =>
    RegExp(r'^03[0-9]{9}$').hasMatch(value) && value.length == 11
        ? null
        : 'Enter 11 digits starting with 03.';

String? connectionCnicError(String value) =>
    RegExp(r'^[0-9]{13}$').hasMatch(value) && value.length == 13
        ? null
        : 'Enter exactly 13 CNIC digits.';
