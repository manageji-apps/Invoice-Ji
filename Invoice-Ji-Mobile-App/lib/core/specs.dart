import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tClient = 'client';
const tQuote = 'quote';
const tInvoice = 'invoice';
const tPayment = 'payment';
const tCnote = 'cnote';
const tReminder = 'reminder';
const tRecurring = 'recurring';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tClient, tQuote, tInvoice, tPayment, tCnote, tReminder, tRecurring, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tClient};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const quoteStatus = ['Draft', 'Sent', 'Approved', 'Rejected', 'Converted'];
const invoiceStatus = ['Unpaid', 'Part paid', 'Paid'];
const invoiceCurrency = ['INR', 'USD', 'EUR', 'GBP', 'AED'];
const invoiceSent = ['Draft', 'Sent'];
const paymentMode = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Cheque', 'Other'];
const reminderChannel = ['WhatsApp', 'SMS', 'Email', 'Call'];
const recurringFrequency = ['Monthly', 'Quarterly', 'Yearly'];
const recurringStatus = ['Active', 'Ended'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specClient = Spec(
  type: tClient, title: 'Client', plural: 'Clients', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('email', 'Email', FT.email),
    Fld('billingAddress', 'Billing address', FT.text),
    Fld('gstin', 'GSTIN / Tax ID', FT.text),
    Fld('terms', 'Payment terms (days)', FT.number, def: '15'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('mobile'), r.s('terms')]),
  beforeSave: clientBefore,
);

final specQuote = Spec(
  type: tQuote, title: 'Quote', plural: 'Quotes', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('clientId', 'Client', FT.ref, ref: tClient, req: true),
    Fld('quoteDate', 'Quote date', FT.date, req: true),
    Fld('validTill', 'Valid till', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('taxPct', 'Tax %', FT.number, def: '0'),
    Fld('total', 'Total', FT.money),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('invoiced', 'Invoiced', FT.text),
    Fld('status', 'Status', FT.choice, opts: quoteStatus, def: 'Draft'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('clientName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('quoteDate')), (r.s('total').isEmpty ? '' : money(num_(r, 'total'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'QTE',
  dateKey: 'quoteDate',
  descending: true,
  alert: (r) => quoteAlert(r),
  beforeSave: quoteBefore,
  afterSave: quoteAfter,
  actions: [
      RecAction('Mark sent', Icons.local_shipping_rounded, (r) => r.s('status') == 'Draft', (r) => {'status': 'Sent'}, roles: {'org_admin', 'owner', 'accountant', 'sales'}, ),
      RecAction('Client approved', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Sent', (r) => {'status': 'Approved'}, roles: {'org_admin', 'owner', 'accountant', 'sales'}, ),
      RecAction('Rejected', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Sent', (r) => {'status': 'Rejected'}, roles: {'org_admin', 'owner', 'accountant', 'sales'}, ),
      RecAction('Convert to invoice', Icons.task_alt, (r) => r.s('status') == 'Approved', (r) => {'status': 'Converted'}, roles: {'org_admin', 'owner', 'accountant'}, confirm: 'Convert this quote to an invoice?', ),
    ],
);

final specInvoice = Spec(
  type: tInvoice, title: 'Invoice', plural: 'Invoices', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('clientId', 'Client', FT.ref, ref: tClient, req: true),
    Fld('invDate', 'Inv date', FT.date, req: true),
    Fld('dueDate', 'Due date', FT.date),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('taxPct', 'Tax %', FT.number, def: '0'),
    Fld('total', 'Total', FT.money),
    Fld('paid', 'Paid', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('status', 'Status', FT.choice, opts: invoiceStatus, def: 'Unpaid'),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('currency', 'Currency', FT.choice, opts: invoiceCurrency, def: 'INR'),
    Fld('sent', 'Sent state', FT.choice, opts: invoiceSent, def: 'Draft'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('clientName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('invDate')), fmtDate(r.s('dueDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  statusKey: 'status',
  numberPrefix: 'INV',
  dateKey: 'invDate',
  descending: true,
  alert: (r) => invoiceAlert(r),
  beforeSave: invoiceBefore,
  actions: [
      RecAction('Mark sent', Icons.local_shipping_rounded, (r) => true, (r) => {'sent': 'Sent'}, roles: {'org_admin', 'owner', 'accountant', 'sales'}, ),
    ],
  children: [ChildDef(tPayment, 'invoiceId', 'Payments'), ChildDef(tCnote, 'invoiceId', 'Credit notes'), ChildDef(tReminder, 'invoiceId', 'Reminders')],
);

final specPayment = Spec(
  type: tPayment, title: 'Payment', plural: 'Payments', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('invoiceId', 'Invoice', FT.ref, ref: tInvoice, req: true),
    Fld('payDate', 'Pay date', FT.date, req: true),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('mode', 'Mode', FT.choice, opts: paymentMode, def: 'Cash'),
    Fld('reference', 'Reference', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('invoiceName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('payDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('mode')]),
  numberPrefix: 'PMT',
  dateKey: 'payDate',
  descending: true,
  beforeSave: paymentBefore,
  afterSave: paymentAfter,
);

final specCnote = Spec(
  type: tCnote, title: 'Credit note', plural: 'Credit notes', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('invoiceId', 'Invoice', FT.ref, ref: tInvoice, req: true),
    Fld('noteDate', 'Note date', FT.date, req: true),
    Fld('reason', 'Reason', FT.text),
    Fld('amount', 'Amount', FT.money, req: true),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('invoiceName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('noteDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount')))]),
  numberPrefix: 'CRN',
  dateKey: 'noteDate',
  descending: true,
  beforeSave: cnoteBefore,
);

final specReminder = Spec(
  type: tReminder, title: 'Reminder', plural: 'Reminders and late fees', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('invoiceId', 'Invoice', FT.ref, ref: tInvoice, req: true),
    Fld('remindDate', 'Remind date', FT.date, req: true),
    Fld('channel', 'Channel', FT.choice, opts: reminderChannel, def: 'WhatsApp'),
    Fld('message', 'Message', FT.text),
    Fld('lateFee', 'Late fee', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('invoiceName'), r.s('channel')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('remindDate')), (r.s('lateFee').isEmpty ? '' : money(num_(r, 'lateFee')))]),
  dateKey: 'remindDate',
  descending: true,
);

final specRecurring = Spec(
  type: tRecurring, title: 'Recurring invoice', plural: 'Recurring invoices', icon: Icons.build_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('clientId', 'Client', FT.ref, ref: tClient, req: true),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('frequency', 'Frequency', FT.choice, opts: recurringFrequency, def: 'Monthly'),
    Fld('nextDate', 'Next date', FT.date, req: true),
    Fld('endDate', 'End date', FT.date),
    Fld('status', 'Status', FT.choice, opts: recurringStatus, def: 'Active'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('clientName'), r.s('frequency')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('nextDate')), (r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), r.s('status')]),
  statusKey: 'status',
  dateKey: 'nextDate',
  descending: true,
  alert: (r) => recurringAlert(r),
  actions: [
      RecAction('Invoice raised', Icons.task_alt, (r) => r.s('status') == 'Active', (r) => {'nextDate': _nextRun(r)}, roles: {'org_admin', 'owner', 'accountant'}, confirm: 'Move the next date forward after raising the invoice?', ),
      RecAction('End', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Active', (r) => {'status': 'Ended'}, roles: {'org_admin', 'owner', 'accountant'}, ),
    ],
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tClient: specClient,
  tQuote: specQuote,
  tInvoice: specInvoice,
  tPayment: specPayment,
  tCnote: specCnote,
  tReminder: specReminder,
  tRecurring: specRecurring,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


Future<Map<String, dynamic>?> clientBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tClient)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<String> _fv(Map<String, dynamic> d, String ref, String k) async {
  final e = await Store.get('${d[ref] ?? ''}');
  return e == null ? '' : e.s(k);
}

int quoteAlert(Rec r) {
  if ({'Rejected', 'Converted'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('validTill'), 3);
}

Map<String, dynamic> _calcQuote(Map<String, dynamic> d) {
  d['total'] = double.parse(((_nv(d['amount'])-_nv(d['discount']))*(1+_nv(d['taxPct'])/100)).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> quoteBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcQuote(d);
  if ('${d['mobile'] ?? ''}'.isEmpty) d['mobile'] = await _fv(d, 'clientId', 'mobile');
  return d;
}

Future<void> quoteAfter(Rec rec) async {
  if (rec.s('status') == 'Converted' && rec.s('invoiced').isEmpty) {
    final count = 1;
    final start = parseDate(dateStr(today())) ?? today();
    for (var i = 1; i <= count; i++) {
      final due = DateTime(start.year, start.month + i - 1, start.day);
      await Store.save(tInvoice, data: {'clientId': rec.s('clientId'), 'invDate': dateStr(today()), 'dueDate': dateStr(today().add(const Duration(days: 15))), 'items': rec.s('items'), 'amount': rec.s('amount'), 'discount': rec.s('discount'), 'taxPct': rec.s('taxPct'), 'total': rec.s('total'), 'paid': 0, 'balance': rec.s('total'), 'status': 'Unpaid', 'mobile': rec.s('mobile'), 'sent': 'Draft', 'currency': 'INR'}, audit: false);
    }
    await Store.save(tQuote, id: rec.id, data: {...rec.data, 'invoiced': 'yes'}, audit: false);
  }
}

int invoiceAlert(Rec r) {
  if ({'Paid'}.contains(r.s('status'))) return 1;
  if (num_(r, 'balance') <= 0.5) return 1;
  return dateAlert(r.s('dueDate'), 5);
}

Map<String, dynamic> _calcInvoice(Map<String, dynamic> d) {
  d['total'] = double.parse(((_nv(d['amount'])-_nv(d['discount']))*(1+_nv(d['taxPct'])/100)).toStringAsFixed(2));
  d['balance'] = double.parse((_nv(d['total'])-_nv(d['paid'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> invoiceBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['amount'])) {
    _say('Discount cannot be more than the amount.');
    return null;
  }
  _calcInvoice(d);
  if ('${d['mobile'] ?? ''}'.isEmpty) d['mobile'] = await _fv(d, 'clientId', 'mobile');
  d['status'] = _nv(d['balance']) <= 0.5 ? 'Paid' : (_nv(d['paid']) > 0 ? 'Part paid' : 'Unpaid');
  return d;
}

Future<Map<String, dynamic>?> paymentBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

Future<void> paymentAfter(Rec rec) async {
  final pid = rec.s('invoiceId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tPayment)) {
        if (c.s('invoiceId') != pid) continue;
        sum += _nv(c.data['amount']) * 1;
      }
      final nd = <String, dynamic>{...p.data, 'paid': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await invoiceBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tInvoice, id: p.id, data: nd2, audit: false);
    }
  }
}

Future<Map<String, dynamic>?> cnoteBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['amount']) <= 0) {
    _say('Amount must be more than zero.');
    return null;
  }
  return d;
}

String _nextRun(Rec r) {
  final s = parseDate(r.s('nextDate')) ?? today();
  final m = r.s('frequency') == 'Yearly' ? 12 : (r.s('frequency') == 'Quarterly' ? 3 : 1);
  return dateStr(DateTime(s.year, s.month + m, s.day));
}

int recurringAlert(Rec r) {
  if ({'Ended'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('nextDate'), 3);
}