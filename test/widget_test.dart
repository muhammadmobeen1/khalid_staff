import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:khalid_networks_staff/widgets/ui.dart';
import 'package:khalid_networks_staff/core/catalogue_package.dart';
import 'package:khalid_networks_staff/core/helpers.dart';
import 'package:khalid_networks_staff/widgets/printing_animation.dart';

void main() {
  test('Awaiting approval includes normal and package collections once', () {
    final requests = [
      {'kind': 'payment', 'status': 'Pending', 'payload': {'amount': 400100}},
      {'kind': 'package_upgrade', 'status': 'Pending',
        'payload': {'amount': '180000', 'new_amount': 180000}},
      {'kind': 'package_upgrade', 'status': 'Pending',
        'payload': {'new_amount': 200050}},
      {'kind': 'payment', 'status': 'Rejected', 'payload': {'amount': 500000}},
      {'kind': 'payment', 'status': 'Approved', 'payload': {'amount': 500000}},
      {'kind': 'connection', 'status': 'Pending', 'payload': {'fee': 2000}},
      {'kind': 'complaint', 'status': 'Pending', 'payload': {}},
    ];
    expect(awaitingApprovalCents(requests, fallback: 400100), 780150);
    expect(awaitingApprovalCents([], fallback: 400100), 0);
    expect(awaitingApprovalCents(null, fallback: '400100'), 400100);
    expect(awaitingApprovalCents([
      {'kind': 'package_upgrade', 'status': 'Pending',
        'payload': {'amount': 0, 'new_amount': 200000}},
    ]), 0);
  });
  test('New connection requires exact Pakistani mobile and CNIC lengths', () {
    expect(connectionPhoneError('03001234567'), isNull);
    for (final phone in ['0300123456', '030012345678', '04001234567', '03abc123456', '']) {
      expect(connectionPhoneError(phone), isNotNull);
    }
    expect(connectionCnicError('8110112345671'), isNull);
    for (final cnic in ['811011234567', '81101123456710', '81101-1234567-1', '811011234567a', '']) {
      expect(connectionCnicError(cnic), isNotNull);
    }
  });
  test('Catalogue keeps integer paisa and rejects stale prices', () {
    final selected = CataloguePackage.fromMap(
      {'id': 2, 'name': 'Home', 'speed': '10 Mbps', 'fee': 180050})!;
    expect(selected.feeInput, '1800.50');
    expect(selected.billingName, '10 Mbps');
    final changed = CataloguePackage.fromMap(
      {'id': 2, 'name': 'Home', 'speed': '10 Mbps', 'fee': 200000})!;
    expect(selected.matches(changed), isFalse);
    expect(CataloguePackage.fromMap(
      {'id': 2, 'name': 'Home', 'fee': 180000, 'active': 0}), isNull);
  });
  testWidgets('Receipt preview reveals paper over 3500 ms', (tester) async {
    final key = find.byKey(const ValueKey('receipt-paper-feed'));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(
      child: ReceiptFeedReveal(child: SizedBox(width: 160, height: 200)),
    ))));
    expect(tester.getSize(key).height, closeTo(0, 1));
    await tester.pump(const Duration(milliseconds: 1750));
    expect(tester.getSize(key).height, closeTo(100, 1));
    await tester.pump(const Duration(milliseconds: 1750));
    expect(tester.getSize(key).height, closeTo(200, 1));
  });
  test('Printer animation duration is exactly 3500 ms', () {
    expect(PrintingAnimationDialog.duration.inMilliseconds, 3500);
  });
  testWidgets('Developer footer is visible on receipt', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: DeveloperReceiptFooter())));
    expect(find.text('Contact Developer'), findsOneWidget);
    expect(find.text('0307-8929774'), findsOneWidget);
  });
  testWidgets('Print action sends once and waits for animation', (tester) async {
    var sends = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PrintingAnimationDialog(
      receipt: const {'receipt_no': 'TEST', 'payload': {'amount': 200000}},
      printerName: 'Test printer',
      send: (onSending) async { sends++; onSending(); },
    ))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('Receipt sent'), findsNothing);
    await tester.pump(const Duration(milliseconds: 2600));
    expect(sends, 1);
    expect(find.text('Receipt sent'), findsOneWidget);
  });
}
