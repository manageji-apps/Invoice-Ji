import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Clients', 'Quotes', 'Quotes by status', 'Overdue quotes', 'Invoices', 'Invoices by status', 'Invoices by client', 'Overdue invoices', 'Payments', 'Payments by mode', 'Credit notes', 'Reminders and late fees', 'Recurring invoices', 'Recurring invoices by status', 'Overdue recurring invoices'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Clients':
      final rows = [for (final x in await Store.sorted(tClient)) if (true) [x.s('name'), x.s('mobile'), x.s('email'), x.s('billingAddress'), x.s('gstin'), x.s('terms')]];
      return ReportTable(name, ['Name', 'Mobile', 'Email', 'Billing address', 'GSTIN / Tax ID', 'Payment terms (days)'], rows, notes: []);
    case 'Quotes':
      final rows = [for (final x in await Store.sorted(tQuote)) if (r.has(x.s('quoteDate'))) [x.s('no'), x.s('clientName'), d(x, 'quoteDate'), d(x, 'validTill'), x.s('amount'), x.s('discount'), x.s('taxPct')]];
      return ReportTable(name, ['No', 'Client', 'Quote date', 'Valid till', 'Amount', 'Discount', 'Tax %'], rows, notes: []);
    case 'Quotes by status':
      final rs = [for (final x in await Store.list(tQuote)) if (r.has(x.s('quoteDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue quotes':
      final rows = [for (final x in await Store.sorted(tQuote)) if (r.has(x.s('quoteDate')) && (quoteAlert(x) == 3)) [x.s('no'), x.s('clientName'), d(x, 'quoteDate'), d(x, 'validTill'), x.s('amount'), x.s('discount'), x.s('taxPct')]];
      return ReportTable(name, ['No', 'Client', 'Quote date', 'Valid till', 'Amount', 'Discount', 'Tax %'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Invoices':
      final rows = [for (final x in await Store.sorted(tInvoice)) if (r.has(x.s('invDate'))) [x.s('no'), x.s('clientName'), d(x, 'invDate'), d(x, 'dueDate'), x.s('amount'), x.s('discount'), x.s('taxPct')]];
      return ReportTable(name, ['No', 'Client', 'Inv date', 'Due date', 'Amount', 'Discount', 'Tax %'], rows, notes: []);
    case 'Invoices by status':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Invoices by client':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('clientName').isEmpty ? '(none)' : x.s('clientName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Client', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Overdue invoices':
      final rows = [for (final x in await Store.sorted(tInvoice)) if (r.has(x.s('invDate')) && (invoiceAlert(x) == 3)) [x.s('no'), x.s('clientName'), d(x, 'invDate'), d(x, 'dueDate'), x.s('amount'), x.s('discount'), x.s('taxPct')]];
      return ReportTable(name, ['No', 'Client', 'Inv date', 'Due date', 'Amount', 'Discount', 'Tax %'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Payments':
      final rows = [for (final x in await Store.sorted(tPayment)) if (r.has(x.s('payDate'))) [x.s('no'), x.s('invoiceName'), d(x, 'payDate'), x.s('amount'), x.s('mode'), x.s('reference'), x.s('note')]];
      return ReportTable(name, ['No', 'Invoice', 'Pay date', 'Amount', 'Mode', 'Reference', 'Note'], rows, notes: []);
    case 'Payments by mode':
      final rs = [for (final x in await Store.list(tPayment)) if (r.has(x.s('payDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('mode').isEmpty ? '(none)' : x.s('mode'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('amount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Mode', 'Count', 'Amount'], rows, notes: [r.label]);
    case 'Credit notes':
      final rows = [for (final x in await Store.sorted(tCnote)) if (r.has(x.s('noteDate'))) [x.s('no'), x.s('invoiceName'), d(x, 'noteDate'), x.s('reason'), x.s('amount')]];
      return ReportTable(name, ['No', 'Invoice', 'Note date', 'Reason', 'Amount'], rows, notes: []);
    case 'Reminders and late fees':
      final rows = [for (final x in await Store.sorted(tReminder)) if (r.has(x.s('remindDate'))) [x.s('invoiceName'), d(x, 'remindDate'), x.s('channel'), x.s('message'), x.s('lateFee')]];
      return ReportTable(name, ['Invoice', 'Remind date', 'Channel', 'Message', 'Late fee'], rows, notes: []);
    case 'Recurring invoices':
      final rows = [for (final x in await Store.sorted(tRecurring)) if (r.has(x.s('nextDate'))) [x.s('clientName'), x.s('amount'), x.s('frequency'), d(x, 'nextDate'), d(x, 'endDate'), x.s('status')]];
      return ReportTable(name, ['Client', 'Amount', 'Frequency', 'Next date', 'End date', 'Status'], rows, notes: []);
    case 'Recurring invoices by status':
      final rs = [for (final x in await Store.list(tRecurring)) if (r.has(x.s('nextDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue recurring invoices':
      final rows = [for (final x in await Store.sorted(tRecurring)) if (r.has(x.s('nextDate')) && (recurringAlert(x) == 3)) [x.s('clientName'), x.s('amount'), x.s('frequency'), d(x, 'nextDate'), d(x, 'endDate'), x.s('status')]];
      return ReportTable(name, ['Client', 'Amount', 'Frequency', 'Next date', 'End date', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
