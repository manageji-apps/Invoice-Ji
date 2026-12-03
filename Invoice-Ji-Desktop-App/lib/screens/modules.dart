import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Clients', const Color(0xFF2F6AE0), () => Perms.canRead(tClient), () => EntityListScreen(spec: specClient)),
      Module(Icons.receipt_long_rounded, 'Quotes', const Color(0xFF2EA66B), () => Perms.canRead(tQuote), () => EntityListScreen(spec: specQuote, prefill: {'quoteDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Invoices', const Color(0xFFF08A24), () => Perms.canRead(tInvoice), () => EntityListScreen(spec: specInvoice, prefill: {'invDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Payments', const Color(0xFF8B6CF0), () => Perms.canRead(tPayment), () => EntityListScreen(spec: specPayment, prefill: {'payDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Credit notes', const Color(0xFFE5484D), () => Perms.canRead(tCnote), () => EntityListScreen(spec: specCnote, prefill: {'noteDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Reminders and late fees', const Color(0xFF0EA5C6), () => Perms.canRead(tReminder), () => EntityListScreen(spec: specReminder, prefill: {'remindDate': dateStr(today())})),
      Module(Icons.build_rounded, 'Recurring invoices', const Color(0xFFF0668F), () => Perms.canRead(tRecurring), () => EntityListScreen(spec: specRecurring, prefill: {'nextDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tClient)) (Icons.people_alt_rounded, 'Add client', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specClient)),
      if (Perms.canWrite(tQuote)) (Icons.receipt_long_rounded, 'Add quote', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specQuote, prefill: {'quoteDate': dateStr(today())})),
      if (Perms.canWrite(tInvoice)) (Icons.inventory_2_rounded, 'Add invoice', const Color(0xFFF08A24), () => EntityEditScreen(spec: specInvoice, prefill: {'invDate': dateStr(today())})),
      if (Perms.canWrite(tPayment)) (Icons.event_note_rounded, 'Add payment', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specPayment, prefill: {'payDate': dateStr(today())})),
      if (Perms.canWrite(tCnote)) (Icons.assignment_rounded, 'Add credit note', const Color(0xFFE5484D), () => EntityEditScreen(spec: specCnote, prefill: {'noteDate': dateStr(today())})),
      if (Perms.canWrite(tReminder)) (Icons.payments_rounded, 'Add reminder', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specReminder, prefill: {'remindDate': dateStr(today())})),
      if (Perms.canWrite(tRecurring)) (Icons.build_rounded, 'Add recurring invoice', const Color(0xFFF0668F), () => EntityEditScreen(spec: specRecurring, prefill: {'nextDate': dateStr(today())})),

    ];
