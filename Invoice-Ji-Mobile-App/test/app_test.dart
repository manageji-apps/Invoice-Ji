import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:invoice_ji/core/app_state.dart';
import 'package:invoice_ji/core/db.dart';
import 'package:invoice_ji/core/report_data.dart';
import 'package:invoice_ji/core/store.dart';
import 'package:invoice_ji/core/util.dart';
import 'package:invoice_ji/screens/dashboard.dart';
import 'package:invoice_ji/screens/forms.dart';
import 'package:invoice_ji/screens/notifications_screen.dart';
import 'package:invoice_ji/screens/reports_screen.dart';
import 'package:invoice_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tClient: {"name": "Sample name", "mobile": "9000000001", "email": "sample@example.com", "billingAddress": "Sample billing address", "gstin": "29ABCDE1234F1Z5", "terms": "15"},
    tQuote: {"quoteDate": "2026-11-25", "validTill": "2026-12-05", "items": "Sample note", "amount": "100", "discount": "100", "taxPct": "0", "total": "100", "mobile": "9000000001", "invoiced": "Sample invoiced", "status": "Draft"},
    tInvoice: {"invDate": "2026-11-25", "dueDate": "2026-12-05", "items": "Sample note", "amount": "100", "discount": "100", "taxPct": "0", "total": "100", "paid": "100", "balance": "100", "status": "Unpaid", "mobile": "9000000001", "currency": "INR", "sent": "Draft"},
    tPayment: {"payDate": "2026-11-25", "amount": "100", "mode": "Cash", "reference": "Sample reference", "note": "Sample note"},
    tCnote: {"noteDate": "2026-11-25", "reason": "Sample reason", "amount": "100"},
    tReminder: {"remindDate": "2026-11-25", "channel": "WhatsApp", "message": "Sample message", "lateFee": "100"},
    tRecurring: {"items": "Sample note", "amount": "100", "frequency": "Monthly", "nextDate": "2026-12-05", "endDate": "2026-12-05", "status": "Active"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });
  test('client: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tClient]!);
    final d = await clientBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('quote: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tQuote]!);
    final d = await quoteBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('invoice: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tInvoice]!);
    final d = await invoiceBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('payment: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tPayment]!);
    final d = await paymentBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('cnote: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tCnote]!);
    final d = await cnoteBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
}
