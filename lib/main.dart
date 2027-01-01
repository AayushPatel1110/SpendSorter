import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'about.dart';
import 'calendar.dart';
import 'search.dart';

const channel = MethodChannel('spend');
/// Labels you added yourself, and built-in ones you removed.
var customNames = <String>[];
var hiddenNames = <String>[];
var customIcons = <String, String>{};
const labelIcons = [
  '🏷️', '🏠', '🚕', '🎬', '🛍️', '💊', '📚', '🏋️', '🐶', '📱', '💡', '✈️',
  '🎁', '👕', '💇', '🎮',
];
const builtInNames = ['Food', 'Cafe', 'Grocery', 'Drinks', 'Petrol', 'Other'];
List<String> get spendNames => [
      for (final name in builtInNames)
        if (name != 'Other' && !hiddenNames.contains(name)) name,
      ...customNames,
      if (!hiddenNames.contains('Other')) 'Other',
    ];
const incomeNames = ['Salary', 'Friend', 'Refund', 'Other'];
const icons = {
  'Food': '🍔', 'Cafe': '☕', 'Friend': '🤝', 'Drinks': '🍹', 'Petrol': '⛽',
  'Grocery': '🛒',
  'Salary': '💼', 'Refund': '↩️', 'Other': '📦',
};
const colors = {
  'Food': Color(0xFFF97316), 'Grocery': Color(0xFF65A30D),
  'Cafe': Color(0xFFA16207),
  'Friend': Color(0xFF6366F1), 'Drinks': Color(0xFFDB2777),
  'Petrol': Color(0xFF0D9488), 'Other': Color(0xFF64748B),
  'Unsorted': Color(0xFFCBD5E1),
};
String iconOf(String name) => icons[name] ?? customIcons[name] ?? '🏷️';

Color colorOf(String name) =>
    colors[name] ??
    Colors.primaries[name.codeUnits.fold(0, (a, b) => a + b) %
        Colors.primaries.length];

const green = Color(0xFF059669);
const red = Color(0xFFDC2626);
const accent = Color(0xFF0F766E);

const months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December',
];

final themeMode = ValueNotifier(ThemeMode.system);
const themeNames = {
  'system': ThemeMode.system,
  'light': ThemeMode.light,
  'dark': ThemeMode.dark,
};

ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0D9488), brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    // The gradient behind each screen shows through.
    scaffoldBackgroundColor:
        dark ? const Color(0xFF0B1215) : const Color(0xFFEEF5F6),
    appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent, scrolledUnderElevation: 0),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor:
            dark ? const Color(0xF2141D22) : const Color(0xF2F8FBFC),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)))),
    dialogTheme: DialogThemeData(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
  );
}

class SpendApp extends StatelessWidget {
  const SpendApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: themeMode,
        builder: (_, mode, __) => MaterialApp(
          title: 'Spend Sorter',
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: mode,
          home: const Home(),
        ),
      );
}

void main() => runApp(const SpendApp());

/// Indian digit grouping: 1,23,456.50
String rupees(int paise) {
  var whole = '${paise.abs() ~/ 100}';
  if (whole.length > 3) {
    final head = whole.substring(0, whole.length - 3);
    final grouped = head.replaceAllMapped(
        RegExp(r'\B(?=(\d{2})+$)'), (m) => ',');
    whole = '$grouped,${whole.substring(whole.length - 3)}';
  }
  final cents = paise.abs() % 100;
  return '${paise < 0 ? '−' : ''}₹$whole'
      '${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
}

DateTime dateOf(DateTime t) => DateTime(t.year, t.month, t.day);

String dayName(DateTime day) {
  final today = dateOf(DateTime.now());
  if (day == today) return 'Today';
  if (day == DateTime(today.year, today.month, today.day - 1)) {
    return 'Yesterday';
  }
  return '${day.day} ${months[day.month - 1]}'
      '${day.year == today.year ? '' : ' ${day.year}'}';
}

/// The bank names as shown. Saved entries keep the SMS sender's short name.
String shownAccount(String account) => RegExp(r'^\d+$').hasMatch(account)
    ? 'Account ··$account'
    : account.replaceAll('BNSB', 'Nagrik');
String bankOf(String account) => shownAccount(account).split(' ··').first;

int total(Iterable<Txn> items) => items.fold(0, (sum, t) => sum + t.paise);

class Txn {
  Txn(Map m)
      : id = m['id'],
        paise = m['paise'],
        debit = m['debit'],
        payee = m['payee'] ?? 'Unknown',
        category = m['category'],
        note = m['note'],
        account = m['account'] ?? 'Cash / other',
        source = m['source'],
        app = m['app'],
        sms = m['sms'] ?? false,
        mail = m['mail'] ?? false,
        reference = m['reference'],
        time = DateTime.fromMillisecondsSinceEpoch(m['time']);

  final int id, paise;
  final bool debit, sms, mail;
  final String payee, note, account;
  final String? category, source, app, reference;
  final DateTime time;

  /// Every source that reported this payment.
  List<String> get sources =>
      [if (sms) 'SMS', if (mail) 'Email', if (app != null) app!];

  /// Two entries that may be one payment: same money at about the same time,
  /// each from a different source, and no two reference numbers to tell apart.
  bool mayRepeat(Txn other) =>
      id != other.id &&
      paise == other.paise &&
      debit == other.debit &&
      source != 'manual' &&
      other.source != 'manual' &&
      (reference == null || other.reference == null) &&
      time.difference(other.time).inMinutes.abs() < 15 &&
      !sources.any(other.sources.contains);
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  List<Txn> txns = [];
  Map<String, String> balances = {}, budgets = {};
  bool listener = true;
  String span = 'Month';
  final changed = ValueNotifier(0);
  bool importing = false, updating = false;
  Map<String, String>? update; // A newer version on GitHub.
  DateTime? lookedForUpdate;
  bool overlay = true, sms = true;
  int tab = 0;
  String? account;
  DateTime? picked; // Home's day; null follows today past midnight.
  bool everyDay = false; // Home's "All" filter.

  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    channel.invokeMethod<String>('theme').then(
        (name) => themeMode.value = themeNames[name] ?? ThemeMode.system);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'open') await openById(call.arguments as int?);
    });
    refresh().then((_) async {
      await openById(await channel.invokeMethod<int>('initial'));
      await checkMailQuietly();
      await checkUpdate();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Reload after returning from settings or after the popup saved something.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh().then((_) async {
        await checkMailQuietly();
        await checkUpdate();
      });
    
  }

  bool checkingMail = false;

  /// Catches up with mail whose notification was missed. Silent if it fails.
  Future<void> checkMailQuietly() async {
    if (checkingMail) return;
    checkingMail = true;
    try {
      if (await channel.invokeMethod<String>('mail') == null) return;
      await channel.invokeMethod<int>('checkMail');
      await refresh();
    } finally {
      checkingMail = false;
    }
  }

  /// Looks at most once an hour, and stays quiet unless you asked.
  Future<void> checkUpdate({bool asked = false}) async {
    final last = lookedForUpdate;
    if (!asked &&
        last != null &&
        DateTime.now().difference(last) < const Duration(hours: 1)) {
      return;
    }
    lookedForUpdate = DateTime.now();
    try {
      final found =
          await channel.invokeMapMethod<String, String>('checkUpdate');
      if (!mounted) return;
      setState(() => update = found);
      if (asked) {
        say(found == null
            ? 'You have the latest version'
            : 'Version ${found['name']} is ready on Home');
      }
    } on PlatformException {
      if (asked && mounted) say('Could not check. Are you online?');
    }
  }

  Future<void> installUpdate() async {
    setState(() => updating = true);
    final problem = await channel
        .invokeMethod<String>('installUpdate', {'sha256': update!['sha256']});
    if (!mounted) return;
    setState(() => updating = false);
    if (problem != null) say(problem);
  }

  Future<void> refresh() async {
    final status = await channel.invokeMapMethod<String, bool>('status');
    final rows = await channel.invokeListMethod<Map>('list', {'since': 0});
    final saved =
        await channel.invokeMapMethod<String, String>('balances');
    final limits = await channel.invokeMapMethod<String, String>('budgets');
    final mine = await channel.invokeListMethod<String>('sections');
    final chosen =
        await channel.invokeMapMethod<String, String>('sectionIcons');
    final gone = await channel.invokeListMethod<String>('hiddenSections');
    if (!mounted) return;
    setState(() {
      customNames = mine ?? [];
      customIcons = chosen ?? {};
      hiddenNames = gone ?? [];
      budgets = limits!;
      listener = status!['listener']!;
      balances = saved!;
      overlay = status['overlay']!;
      sms = status['sms']!;
      txns = rows!.map(Txn.new).toList();
    });
    changed.value++;
  }

  Future<void> openById(int? id) async {
    if (id == null) return;
    await refresh();
    final match = txns.where((t) => t.id == id);
    if (match.isNotEmpty) await sort(match.first);
  }

  Future<void> sort(Txn txn, {bool grouped = false}) async {
    var note = txn.note;
    // Names that stand for many different people are never grouped.
    final others = !txn.debit || txn.payee == 'UPI transfer' || txn.payee == 'Unknown'
        ? 0
        : txns
            .where((t) =>
                t.id != txn.id &&
                t.debit &&
                t.category == null &&
                t.payee == txn.payee)
            .length;
    var all = grouped && others > 0;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 0, 24, 24 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${txn.debit ? '−' : '+'}${rupees(txn.paise)}',
              style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: txn.debit ? null : green)),
          Text(txn.payee, style: const TextStyle(fontSize: 16)),
          Text('${txn.time.day} ${months[txn.time.month - 1]} · ${shownAccount(txn.account)}',
              style: const TextStyle(color: Colors.grey)),
          if (txn.reference != null)
            Text('Ref ${txn.reference}',
                style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 8),
          badges(txn),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: note,
            decoration: const InputDecoration(hintText: 'Add a note'),
            onChanged: (value) => note = value,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () async {
                await channel.invokeMethod('note', {'id': txn.id, 'note': note});
                if (sheet.mounted) Navigator.pop(sheet);
              },
              child: const Text('Save note'),
            ),
          ),
          const SizedBox(height: 16),
          if (others > 0)
            StatefulBuilder(
              builder: (_, redraw) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Also save $others more from this payee'),
                value: all,
                onChanged: (value) => redraw(() => all = value),
              ),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final name in {
              ...txn.debit ? spendNames : incomeNames,
              // Still shown if its label was removed, so it can be cleared.
              if (txn.category != null) txn.category!,
            })
              ChoiceChip(
                label: Text('${iconOf(name)} $name'),
                selected: name == txn.category,
                onSelected: (_) async {
                  // Tapping the chosen section again takes it away.
                  await channel.invokeMethod('sort', {
                    'id': txn.id,
                    'category': name == txn.category ? '' : name,
                    'note': note,
                    'others': all,
                  });
                  if (sheet.mounted) Navigator.pop(sheet);
                },
              ),
            if (txn.debit)
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('New label'),
                onPressed: () async {
                  final name = await addSection();
                  if (name == null) return;
                  await channel.invokeMethod('sort', {
                    'id': txn.id,
                    'category': name,
                    'note': note,
                    'others': all,
                  });
                  if (sheet.mounted) Navigator.pop(sheet);
                },
              ),
          ]),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              await channel.invokeMethod('delete', {'id': txn.id});
              if (sheet.mounted) Navigator.pop(sheet);
            },
            child: const Text('Delete entry'),
          ),
        ]),
      ),
    );
    await refresh();
  }

  Future<String?> ask(String title, String initial, TextInputType keyboard) {
    var value = initial;
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          keyboardType: keyboard,
          maxLines: null,
          onChanged: (text) => value = text,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialog, value),
              child: const Text('OK')),
        ],
      ),
    );
  }

  /// Asks for a name and an icon and adds the label. Null if nothing was added.
  Future<String?> addSection() async {
    var text = '', icon = labelIcons.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('New label'),
        content: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (_, redraw) =>
                Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                maxLength: 14,
                decoration: const InputDecoration(hintText: 'Name, e.g. Rent'),
                onChanged: (value) => text = value,
              ),
              Wrap(spacing: 4, runSpacing: 4, children: [
                for (final choice in labelIcons)
                  ChoiceChip(
                    label: Text(choice),
                    showCheckmark: false,
                    selected: choice == icon,
                    onSelected: (_) => redraw(() => icon = choice),
                  ),
              ]),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Add')),
        ],
      ),
    );
    final name = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (ok != true || name.isEmpty) return null;
    final added = await channel
        .invokeMethod<String>('addSection', {'name': name, 'icon': icon});
    if (added == null) {
      say('That name is taken, or you already have 9 of your own');
      return null;
    }
    await refresh();
    return added;
  }

  Future<void> myLabels() async {
    await showDialog<void>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('My labels'),
        children: [
          for (final name in spendNames)
            ListTile(
              leading: Text(iconOf(name), style: const TextStyle(fontSize: 22)),
              title: Text(name),
              trailing: IconButton(
                tooltip: 'Remove $name',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  Navigator.pop(dialog);
                  await removeSection(name);
                },
              ),
            ),
          SimpleDialogOption(
            onPressed: () async {
              Navigator.pop(dialog);
              await addSection();
            },
            child: const Text('+ New label'),
          ),
          if (hiddenNames.isNotEmpty)
            const Padding(
                padding: EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Text('Removed', style: TextStyle(color: Colors.grey))),
          for (final name in hiddenNames)
            ListTile(
              leading: Text(iconOf(name), style: const TextStyle(fontSize: 22)),
              title: Text(name),
              trailing: TextButton(
                onPressed: () async {
                  Navigator.pop(dialog);
                  await channel
                      .invokeMethod('restoreSection', {'name': name});
                  await refresh();
                },
                child: const Text('Restore'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> removeSection(String name) async {
    if (spendNames.length == 1) return say('Keep at least one label');
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Remove $name?'),
        content: const Text('Payments already saved under it keep the name.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true) return;
    await channel.invokeMethod('removeSection', {'name': name});
    await refresh();
  }

  void openSearch() => Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => SearchPage(
              changed: changed,
              payments: () => txns,
              row: row,
              addSection: addSection,
              removeSection: removeSection)));

  Future<void> addCash() async {
    final text = await ask('Cash spent (₹)', '',
        const TextInputType.numberWithOptions(decimal: true));
    final amount = double.tryParse(text?.replaceAll(',', '') ?? '');
    if (amount == null || amount <= 0) return;
    await openById(await channel
        .invokeMethod<int>('addCash', {'paise': (amount * 100).round()}));
  }

  List<String> get accountNames =>
      ({...txns.map((t) => t.account), ...balances.keys, 'Cash / other'}.toList()
        ..sort());

  /// The balance you entered, plus money in and minus money out since then.
  int balanceOf(String name) {
    final parts = balances[name]!.split('|');
    final from = DateTime.fromMillisecondsSinceEpoch(int.parse(parts[1]));
    var value = int.parse(parts[0]);
    for (final t in txns) {
      if (t.account == name && t.time.isAfter(from)) {
        value += t.debit ? -t.paise : t.paise;
      }
    }
    return value;
  }

  Future<void> money(String method, String heading) async {
    var name = account ?? accountNames.first;
    var value = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(heading),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            initialValue: name,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Account'),
            items: [
              for (final a in accountNames)
                DropdownMenuItem(value: a, child: Text(shownAccount(a))),
            ],
            onChanged: (a) => name = a!,
          ),
          TextField(
            decoration: const InputDecoration(labelText: 'Amount (₹)'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (text) => value = text,
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Save')),
        ],
      ),
    );
    final amount = double.tryParse(value.replaceAll(',', ''));
    if (ok != true || amount == null || amount < 0) return;
    if (method == 'addFunds' && amount == 0) return;
    await channel.invokeMethod(
        method, {'account': name, 'paise': (amount * 100).round()});
    await refresh();
  }

  /// Asks which payments to take. Null if you backed out. [until] is not
  /// included, and [label] reads like " since 5 January 2027".
  Future<({int since, int? until, String label})?> choosePeriod(
      String heading, String verb) async {
    final days = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(heading),
        children: [
          for (final choice in const {
            'Last 3 months': 92,
            'Last 12 months': 366,
            'Everything': 0,
            'From a date till today…': -1,
            'One day only…': -2,
          }.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, choice.value),
              child: Text(choice.key),
            ),
        ],
      ),
    );
    if (days == null || !mounted) return null;
    var since = 0;
    int? until;
    var label = '';
    if (days > 0) {
      since =
          DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    } else if (days < 0) {
      final day = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2015),
        lastDate: DateTime.now(),
        helpText: days == -1 ? '$verb from' : '$verb one day',
        confirmText: verb,
      );
      if (day == null || !mounted) return null;
      since = day.millisecondsSinceEpoch;
      if (days == -2) {
        until =
            DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch;
      }
      final date = '${day.day} ${months[day.month - 1]} ${day.year}';
      label = days == -1 ? ' since $date' : ' for $date';
    }
    return (since: since, until: until, label: label);
  }

  Future<void> exportExcel() async {
    final period = await choosePeriod('Export to Excel', 'Export');
    if (period == null) return;
    final items = txns.where((t) {
      final at = t.time.millisecondsSinceEpoch;
      return at >= period.since && (period.until == null || at < period.until!);
    }).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    if (items.isEmpty) return say('No payments${period.label} to export');
    String two(int n) => n.toString().padLeft(2, '0');
    final now = DateTime.now();
    final error = await channel.invokeMethod<String>('export', {
      'name': 'SpendSorter-${now.year}-${two(now.month)}-${two(now.day)}.xlsx',
      'rows': [
        [
          'Date', 'Time', 'Bank', 'Name', 'Label', 'Debit', 'Credit', 'Note',
          'Reference', 'Seen in',
        ],
        for (final t in items)
          [
            // Excel counts days from the end of 1899.
            DateTime.utc(t.time.year, t.time.month, t.time.day)
                .difference(DateTime.utc(1899, 12, 30))
                .inDays,
            '${two(t.time.hour)}:${two(t.time.minute)}',
            bankOf(t.account),
            t.payee,
            t.category ?? (t.debit ? 'Details not added' : ''),
            t.debit ? t.paise / 100 : null,
            t.debit ? null : t.paise / 100,
            t.note,
            t.reference,
            [
              if (t.sms) 'SMS',
              if (t.mail) 'Email',
              if (t.app != null) t.app!,
              if (t.source == 'manual') 'Added by you',
            ].join(', '),
          ],
      ],
    });
    if (error == null) {
      say('${items.length} ${items.length == 1 ? 'payment' : 'payments'} saved to Excel');
    } else if (error.isNotEmpty) {
      say(error);
    }
  }

  Future<void> importSms() async {
    final period = await choosePeriod('Import past bank SMS', 'Import');
    if (period == null) return;
    final since = period.since, until = period.until;
    setState(() => importing = true);
    final added = await channel
        .invokeMethod<int>('import', {'since': since, 'until': until});
    await refresh();
    if (!mounted) return;
    setState(() => importing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(added! < 0
            ? 'Could not read SMS. Allow the SMS permission and try again.'
            : '$added payments imported${period.label}')));
  }

  /// One row for each payee. The sheet offers to sort all their payments.
  List<Widget> toSort(List<Txn> unsorted) {
    final groups = <String, List<Txn>>{};
    for (final t in unsorted) {
      groups.putIfAbsent(t.payee, () => []).add(t);
    }
    final ranked = groups.values.toList()
      ..sort((a, b) => total(b).compareTo(total(a)));
    return [
      for (final group in ranked.take(5))
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(group.first.payee,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(group.length == 1
              ? '1 payment'
              : '${group.length} payments'),
          trailing: Text(rupees(total(group))),
          onTap: () => sort(group.first, grouped: true),
        ),
      if (ranked.length > 5)
        Text('and ${ranked.length - 5} more payees',
            style: const TextStyle(color: Colors.grey)),
    ];
  }

  Future<void> reset() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Reset everything?'),
        content: const Text(
            'This erases all payments, notes, sorting memory, balances and budgets. '
            'Past SMS can be imported again, but your sorting, notes, cash entries, balances and budgets cannot be recovered.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Erase all')),
        ],
      ),
    );
    if (yes != true) return;
    await channel.invokeMethod('reset');
    account = null;
    await refresh();
  }

  Future<void> setBudget(String name) async {
    final text = await ask('Monthly budget for $name (₹, 0 removes it)', '',
        TextInputType.number);
    final amount = double.tryParse(text?.replaceAll(',', '') ?? '');
    if (amount == null || amount < 0) return;
    await channel.invokeMethod(
        'setBudget', {'category': name, 'paise': (amount * 100).round()});
    await refresh();
  }

  void showList(String heading, List<Txn> items) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SizedBox(
        height: MediaQuery.sizeOf(sheet).height * 0.75,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            title('$heading · ${items.length} · '
                '${rupees(total(items.where((t) => t.debit)))} spent'),
            if (items.isEmpty)
              const Text('No payments here yet.',
                  style: TextStyle(color: Colors.grey))
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                    'Received ${rupees(total(items.where((t) => !t.debit)))}',
                    style: const TextStyle(color: green)),
              ),
            for (final t in items.take(200))
              row(t, before: () => Navigator.pop(sheet)),
          ],
        ),
      ),
    );
  }

  void say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> gmail() async {
    final current = await channel.invokeMethod<String>('mail');
    if (!mounted) return;
    var email = current ?? '', password = '';
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('HDFC alerts from Gmail'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(current == null
                ? 'Use a Google app password, not your normal password.'
                : 'Connected: $current'),
            if (current == null) ...[
              const SizedBox(height: 8),
              const Text(
                  '1. Turn on 2-Step Verification.\n'
                  '2. Tap below and create an app password.\n'
                  '3. Copy it and paste it here.',
                  style: TextStyle(fontSize: 13)),
              TextButton.icon(
                onPressed: () => channel.invokeMethod('appPasswords'),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Get app password'),
              ),
              TextField(
                decoration: const InputDecoration(labelText: 'Gmail address'),
                keyboardType: TextInputType.emailAddress,
                onChanged: (text) => email = text,
              ),
              TextField(
                decoration: const InputDecoration(labelText: 'App password'),
                obscureText: true,
                onChanged: (text) => password = text,
              ),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel')),
          if (current != null)
            TextButton(
                onPressed: () => Navigator.pop(dialog, 'disconnect'),
                child: const Text('Disconnect')),
          TextButton(
              onPressed: () => Navigator.pop(
                  dialog, current == null ? 'connect' : 'checkMail'),
              child: Text(current == null ? 'Connect' : 'Check last 7 days')),
        ],
      ),
    );
    if (choice == null) return;
    if (choice == 'disconnect') {
      await channel.invokeMethod('disconnect');
      return say('Gmail disconnected');
    }
    say(choice == 'connect' ? 'Connecting…' : 'Checking mail…');
    if (choice == 'connect') {
      final error = await channel.invokeMethod<String>(
          'connect', {'email': email, 'password': password});
      return say(error == null ? 'Gmail connected' : 'Not connected: $error');
    }
    final added = await channel.invokeMethod<int>('checkMail');
    await refresh();
    say(added! < 0
        ? 'Could not read the mail. Check the internet and app password.'
        : 'Mail checked. $added new payments.');
  }

  /// How many payments each source reported. Each payment is stored once.
  void collected() {
    final today = dateOf(DateTime.now());
    final kinds = <String, bool Function(Txn)>{
      'Bank SMS': (t) => t.sms,
      'Email': (t) => t.mail,
      'Google Pay': (t) => t.app == 'Google Pay',
      'Paytm': (t) => t.app == 'Paytm',
      'Seen by two or more': (t) => t.sources.length > 1,
      'Cash and added by you': (t) => t.source == 'manual',
    };
    final repeats = txns.where((t) => txns.any(t.mayRepeat)).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          title('Collected payments'),
          Text('${txns.length}',
              style:
                  const TextStyle(fontSize: 44, fontWeight: FontWeight.w700)),
          const Text(
              'Each payment is counted once here. It can show under several sources below.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
                repeats.isEmpty ? Icons.verified_outlined : Icons.warning_amber,
                color: repeats.isEmpty ? green : const Color(0xFFB45309)),
            title: Text(repeats.isEmpty
                ? 'No likely duplicates found'
                : '${repeats.length} entries may be duplicates'),
            subtitle: repeats.isEmpty
                ? null
                : const Text('Tap to compare, then delete the extra one'),
            onTap: repeats.isEmpty
                ? null
                : () {
                    Navigator.pop(sheet);
                    showList('Possible duplicates', repeats);
                  },
          ),
          for (final kind in kinds.entries)
            Builder(builder: (_) {
              final items = txns.where(kind.value).toList();
              final fresh =
                  items.where((t) => dateOf(t.time) == today).length;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(kind.key),
                subtitle: Text('$fresh today'),
                trailing: Text('${items.length}',
                    style: const TextStyle(fontSize: 18)),
                onTap: () {
                  Navigator.pop(sheet);
                  showList(kind.key, items);
                },
              );
            }),
        ]),
      ),
    );
  }

  Future<void> appearance() async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Appearance'),
        children: [
          for (final e in themeNames.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, e.key),
              child: Row(children: [
                Icon(themeMode.value == e.value
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off),
                const SizedBox(width: 12),
                Text(const {
                  'system': 'Same as phone',
                  'light': 'Light',
                  'dark': 'Dark',
                }[e.key]!),
              ]),
            ),
        ],
      ),
    );
    if (name == null) return;
    themeMode.value = themeNames[name]!;
    await channel.invokeMethod('setTheme', {'mode': name});
  }

  Future<void> testAlert() async {
    final text = await ask(
        'Test with SMS text',
        'Rs.80.00 has been debited from account **1234 to VPA demo@okaxis DEMO SHOP on 30-12-26.',
        TextInputType.multiline);
    if (text == null) return;
    final added = await channel.invokeMethod<bool>('test', {'text': text});
    await refresh();
    if (added != true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not read a new payment from this text.')));
    }
  }

  Widget card(List<Widget> children, {Color? color}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(28);
    final hero = color == accent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: Colors.transparent,
        borderRadius: shape,
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: shape,
            color: hero
                ? null
                : color ??
                    (dark ? const Color(0x14FFFFFF) : const Color(0xB8FFFFFF)),
            gradient: hero
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF14948A), Color(0xFF0B5E59)])
                : null,
            // A bright rim, as light catches the edge of glass.
            border: Border.all(
                color: hero
                    ? const Color(0x59FFFFFF)
                    : dark
                        ? const Color(0x1FFFFFFF)
                        : Colors.white),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      ),
    );
  }

  /// Soft colour behind the glass. It is still, so it costs no battery.
  Widget backdrop(Widget child) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF0F2A2E), Color(0xFF0B1215), Color(0xFF171A2E)]
              : const [Color(0xFFD5F2EE), Color(0xFFF2F6F8), Color(0xFFE6E9FA)],
        ),
      ),
      child: child,
    );
  }

  Widget title(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      );

  Widget badges(Txn t) {
    Widget badge(String label, IconData icon, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: color)),
          ]),
        );
    return Wrap(spacing: 6, runSpacing: 4, children: [
      t.debit
          ? badge('Debit', Icons.arrow_upward, red)
          : badge('Credit', Icons.arrow_downward, green),
      if (t.account != 'Cash / other')
        badge(bankOf(t.account), Icons.account_balance_outlined,
            const Color(0xFF64748B)),
      if (t.sms) badge('SMS', Icons.sms_outlined, const Color(0xFF2563EB)),
      if (t.mail) badge('Email', Icons.mail_outline, const Color(0xFFC2410C)),
      if (t.app != null)
        badge(t.app!, Icons.smartphone, const Color(0xFF7C3AED)),
      if (t.source == 'manual')
        badge('Added by you', Icons.edit_outlined, const Color(0xFF64748B)),
      if (t.debit && t.category == null)
        badge('Details not added', Icons.edit_note, const Color(0xFFB45309)),
      if (t.source == 'app')
        badge('No bank alert', Icons.warning_amber, const Color(0xFFB45309)),
    ]);
  }

  Widget row(Txn t, {VoidCallback? before}) => InkWell(
        onTap: () {
          before?.call();
          sort(t);
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: const Color(0x2664748B),
              child: Text(t.category != null
                  ? iconOf(t.category!)
                  : (t.debit ? '❔' : '💰')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.payee, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    '${t.time.day} ${months[t.time.month - 1].substring(0, 3)}'
                    ', ${t.time.hour.toString().padLeft(2, '0')}:'
                    '${t.time.minute.toString().padLeft(2, '0')}'
                    ' · ${shownAccount(t.account)}'
                    '${t.note.isEmpty ? '' : ' · ${t.note}'}'
                    '${t.reference == null ? '' : '\nRef ${t.reference}'}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  badges(t),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text('${t.debit ? '−' : '+'}${rupees(t.paise)}',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: t.debit ? null : green)),
          ]),
        ),
      );

  Widget bar(String label, int value, int of, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
            Text(rupees(value),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: of == 0 ? 0 : value / of,
            color: color,
            backgroundColor: const Color(0x2664748B),
            minHeight: 6,
            borderRadius: BorderRadius.circular(6),
          ),
        ]),
      );

  DateTime get day => picked ?? dateOf(DateTime.now());

  void pick(DateTime value) => setState(() {
        everyDay = false;
        picked = value.isBefore(dateOf(DateTime.now())) ? value : null;
      });

  Widget dayFilter() {
    final today = dateOf(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final scheme = Theme.of(context).colorScheme;
    Widget tabFor(String label, bool selected, VoidCallback choose) =>
        Expanded(
          child: InkWell(
            onTap: choose,
            borderRadius: BorderRadius.circular(24),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? scheme.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color:
                          selected ? scheme.onPrimary : scheme.onSurfaceVariant)),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0x1F64748B),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Material(
        color: Colors.transparent,
        child: Row(children: [
          tabFor('Today', !everyDay && day == today, () => pick(today)),
          tabFor('Yesterday', !everyDay && day == yesterday,
              () => pick(yesterday)),
          tabFor('All', everyDay, () => setState(() => everyDay = true)),
        ]),
      ),
    );
  }

  /// The teal card: one big figure and up to four facts under it.
  Widget summary(String heading, int amount, String detail,
      List<(String, String)> facts) {
    const faint = TextStyle(color: Colors.white70, fontSize: 13);
    Widget fact((String, String) f) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.$1, style: faint),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(f.$2,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600)),
            ),
          ]),
        );
    return card(color: accent, [
      Text(heading, style: faint.copyWith(fontSize: 15)),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(rupees(amount),
            style: const TextStyle(
                color: Colors.white,
                fontSize: 56,
                fontWeight: FontWeight.w700)),
      ),
      Text(detail, style: faint),
      const Divider(color: Colors.white24, height: 28),
      for (var i = 0; i < facts.length; i += 2)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
          child: Row(children: [
            fact(facts[i]),
            const SizedBox(width: 16),
            i + 1 < facts.length ? fact(facts[i + 1]) : const Spacer(),
          ]),
        ),
    ]);
  }

  /// Each section's share of the spending, biggest first. Tap for its payments.
  Widget breakdown(String heading, List<Txn> debits) {
    final ranked = group(debits, (t) => t.category ?? 'Unsorted')
        .entries
        .toList()
      ..sort((a, b) => total(b.value).compareTo(total(a.value)));
    final all = total(debits);
    return card([
      title(heading),
      for (final e in ranked)
        InkWell(
          onTap: () => showList(e.key, e.value),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              CircleAvatar(
                backgroundColor: const Color(0x2664748B),
                child: Text(e.key == 'Unsorted' ? '❔' : iconOf(e.key)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(children: [
                  Row(children: [
                    Expanded(
                        child: Text(e.key == 'Unsorted'
                            ? 'Not sorted yet'
                            : e.key)),
                    Text(rupees(total(e.value)),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: all == 0 ? 0 : total(e.value) / all,
                    color: colorOf(e.key),
                    backgroundColor: const Color(0x2664748B),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                        '${(total(e.value) * 100 / max(1, all)).round()}% · '
                        '${e.value.length == 1 ? '1 payment' : '${e.value.length} payments'}',
                        style: const TextStyle(
                            color: Colors.grey, fontSize: 12)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }

  /// What is left of the balances you entered. It drops as you spend.
  Widget balanceCard() {
    final tracked = balances.keys
        .where((name) => account == null || name == account)
        .toList()
      ..sort();
    var spent = 0, left = 0;
    for (final name in tracked) {
      final parts = balances[name]!.split('|');
      final from = DateTime.fromMillisecondsSinceEpoch(int.parse(parts[1]));
      left += balanceOf(name);
      spent += total(txns.where(
          (t) => t.debit && t.account == name && t.time.isAfter(from)));
    }
    // Spending from these does not lower the figure, so say so.
    final missing = tracked.isEmpty
        ? <String>[]
        : accountNames
            .where((name) =>
                !balances.containsKey(name) &&
                (account == null || name == account) &&
                txns.any((t) => t.debit && t.account == name))
            .toList();
    const faint = TextStyle(color: Colors.grey, fontSize: 12);
    return card([
      const Text('Total balance', style: TextStyle(color: Colors.grey)),
      Text(tracked.isEmpty ? 'Not set' : rupees(left),
          style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w700,
              color: left < 0 ? red : null)),
      Text(
          tracked.isEmpty
              ? 'Enter what you have now. Each payment after that lowers it.'
              : '${rupees(spent)} spent since you set it',
          style: faint),
      if (tracked.length > 1)
        for (final name in tracked)
          Row(children: [
            Expanded(child: Text(shownAccount(name))),
            Text(rupees(balanceOf(name))),
          ]),
      if (missing.isNotEmpty)
        Text('Not counted, no balance set: ${missing.map(shownAccount).join(', ')}',
            style: faint),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        FilledButton.tonal(
            onPressed: () => money('setBalance', 'Set current balance'),
            child: const Text('Set balance')),
        OutlinedButton(
            onPressed: () => money('addFunds', 'Add funds'),
            child: const Text('Add funds')),
      ]),
    ]);
  }

  Future<void> setIncome() async {
    final text = await ask(
        'Monthly income (₹, 0 removes it)', '', TextInputType.number);
    final amount = double.tryParse(text?.replaceAll(',', '') ?? '');
    if (amount == null || amount < 0) return;
    await channel.invokeMethod(
        'setBudget', {'category': '_income', 'paise': (amount * 100).round()});
    await refresh();
  }

  /// Income against spending for one month, over all accounts.
  Widget savingsCard(DateTime of) {
    final income = int.tryParse(budgets['_income'] ?? '') ?? 0;
    final spent = total(txns.where((t) =>
        t.debit && t.time.year == of.year && t.time.month == of.month));
    final today = DateTime.now();
    final current = of.year == today.year && of.month == today.month;
    final length = DateTime(of.year, of.month + 1, 0).day;
    // A few days are needed before the pace means anything.
    final early = current && today.day < 5;
    final expected = !current
        ? spent
        : (spent / today.day * length).round();
    var planned = 0;
    for (final name in spendNames) {
      planned += int.tryParse(budgets[name] ?? '') ?? 0;
    }
    Widget line(String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 8),
            Text(value,
                style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          ]),
        );
    final saved = income - spent;
    return card([
      title('Savings · ${months[of.month - 1]}'
          '${account == null ? '' : ' · all accounts'}'),
      if (income > 0) ...[
        Text(rupees(saved.abs()),
            style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                color: saved < 0 ? red : green)),
        Text(
            saved < 0
                ? 'spent more than your income'
                : current
                    ? 'left to save so far'
                    : 'saved',
            style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: min(1, spent / income),
          color: saved < 0 ? red : green,
          backgroundColor: const Color(0x2664748B),
          minHeight: 8,
          borderRadius: BorderRadius.circular(6),
        ),
        const SizedBox(height: 8),
        line('Monthly income', rupees(income)),
      ],
      line('Spent', rupees(spent)),
      if (planned > 0) line('Planned in budgets', rupees(planned)),
      if (current)
        line('Expected by month end',
            early ? 'After 5 days' : rupees(expected)),
      if (current && income > 0 && !early)
        line(
            expected > income ? 'Expected shortfall' : 'Expected savings',
            rupees((income - expected).abs()),
            color: expected > income ? red : green),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
            onPressed: setIncome,
            child: Text(
                income > 0 ? 'Change income' : 'Set monthly income')),
      ),
    ]);
  }

  /// Every payment, under a heading for its day with what that day cost.
  List<Widget> history(Iterable<Txn> items) {
    final days = group(items, (t) => dateOf(t.time).toIso8601String());
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    var room = 300; // Older payments are reached by searching.
    return [
      for (final key in keys)
        if (room > 0) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(children: [
              Expanded(child: title(dayName(DateTime.parse(key)))),
              title(rupees(total(days[key]!.where((t) => t.debit)))),
            ]),
          ),
          for (final t in days[key]!)
            if (room-- > 0) row(t),
        ],
    ];
  }

  List<Widget> allDays(List<Txn> all) {
    final debits = all.where((t) => t.debit).toList();
    final unsorted = debits.where((t) => t.category == null).toList();
    final spent = total(debits);
    final today = dateOf(DateTime.now());
    final first = all.isEmpty
        ? today
        : dateOf(all.map((t) => t.time).reduce((a, b) => a.isBefore(b) ? a : b));
    final days = max(1, (today.difference(first).inHours / 24).round() + 1);
    return [
      dayFilter(),
      summary(
          'Total spent',
          spent,
          all.isEmpty
              ? 'No payments yet'
              : '${debits.length} payments since ${first.day} '
                  '${months[first.month - 1]} ${first.year}',
          [
            ('Money received', rupees(total(all.where((t) => !t.debit)))),
            ('Average per day', rupees(spent ~/ days)),
          ]),
      balanceCard(),
      savingsCard(DateTime(today.year, today.month)),
      if (unsorted.isNotEmpty)
        card(color: const Color(0x26F59E0B), [
          title('Waiting for a section (${unsorted.length})'),
          ...toSort(unsorted),
        ]),
      if (debits.isNotEmpty) breakdown('Where your money went', debits),
      card([
        title('Every payment'),
        ...history(all),
      ]),
    ];
  }

  /// The week ending today, or ending on an older day that was picked.
  Widget week(List<Txn> all) {
    final today = dateOf(DateTime.now());
    final recent = DateTime(today.year, today.month, today.day - 6);
    final end = day.isBefore(recent) ? day : today;
    final dates = [
      for (var back = 6; back >= 0; back--)
        DateTime(end.year, end.month, end.day - back)
    ];
    final spends = [
      for (final d in dates)
        total(all.where((t) => t.debit && dateOf(t.time) == d))
    ];
    final most = max(1, spends.reduce(max));
    const initials = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return card([
      title(end == today ? 'Last 7 days' : '7 days to ${dayName(end)}'),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: InkWell(
              onTap: () => pick(dates[i]),
              borderRadius: BorderRadius.circular(8),
              child: Column(children: [
                SizedBox(
                  height: 16,
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(spends[i] == 0 ? '' : rupees(spends[i]),
                          style: const TextStyle(fontSize: 11))),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 22,
                  height: 4 + 70 * spends[i] / most,
                  decoration: BoxDecoration(
                    color: dates[i] == day
                        ? accent
                        : const Color(0xFF99F6E4),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(initials[dates[i].weekday - 1],
                    style: const TextStyle(fontSize: 11)),
                Text('${dates[i].day}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ]),
            ),
          ),
      ]),
    ]);
  }

  /// One line for each day that has payments, newest first.
  List<Widget> dayLines(Iterable<Txn> items) {
    final days = group(items, (t) => dateOf(t.time).toIso8601String());
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final key in keys)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(dayName(DateTime.parse(key))),
          subtitle: Text(days[key]!.length == 1
              ? '1 payment'
              : '${days[key]!.length} payments'),
          trailing: Text(
              rupees(total(days[key]!.where((t) => t.debit))),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          onTap: () => pick(DateTime.parse(key)),
        ),
    ];
  }

  List<Widget> overview(List<Txn> all) {
    if (everyDay) return allDays(all);
    final ofDay = all.where((t) => dateOf(t.time) == day).toList();
    final debits = ofDay.where((t) => t.debit).toList();
    final inMonth = all
        .where((t) => t.time.year == day.year && t.time.month == day.month)
        .toList();
    final spent = total(debits);
    final received = total(ofDay.where((t) => !t.debit));
    final monthSpent = total(inMonth.where((t) => t.debit));
    final unsorted =
        inMonth.where((t) => t.debit && t.category == null).toList();
    final today = dateOf(DateTime.now());
    final thisMonth = day.year == today.year && day.month == today.month;
    final length = DateTime(day.year, day.month + 1, 0).day;
    final elapsed = thisMonth ? today.day : length;
    final month = months[day.month - 1];

    // Budgets cover only the sections that have a limit.
    var limit = 0, used = 0;
    for (final name in spendNames) {
      final value = int.tryParse(budgets[name] ?? '') ?? 0;
      if (value == 0) continue;
      limit += value;
      used += total(inMonth.where((t) => t.debit && t.category == name));
    }
    final facts = <(String, String)>[
      ('Spent in $month', rupees(monthSpent)),
      ('Received in $month', rupees(total(inMonth.where((t) => !t.debit)))),
      ('Average per day', rupees(monthSpent ~/ elapsed)),
      if (limit == 0)
        (
          'Biggest payment',
          debits.isEmpty
              ? '—'
              : rupees(debits.map((t) => t.paise).reduce(max))
        )
      else if (used > limit)
        ('Over budget by', rupees(used - limit))
      else if (thisMonth)
        ('Can spend per day', rupees((limit - used) ~/ (length - today.day + 1)))
      else
        ('Budget saved', rupees(limit - used)),
    ];
    return [
      dayFilter(),
      summary(
          picked == null || dayName(day) == 'Yesterday'
              ? 'Spent ${dayName(day).toLowerCase()}'
              : 'Spent on ${dayName(day)}',
          spent,
          '${debits.length == 1 ? '1 payment' : '${debits.length} payments'}'
              '${received == 0 ? '' : ' · ${rupees(received)} received'}',
          facts),
      balanceCard(),
      savingsCard(DateTime(day.year, day.month)),
      if (unsorted.isNotEmpty)
        card(color: const Color(0x26F59E0B), [
          title('Waiting for a section (${unsorted.length})'),
          ...toSort(unsorted),
        ]),
      if (debits.isNotEmpty) breakdown('Where it went', debits),
      card([
        title('Payments'),
        if (ofDay.isEmpty)
          const Text('Nothing recorded on this day.',
              style: TextStyle(color: Colors.grey)),
        ...ofDay.map(row),
      ]),
      week(all),
      card([
        title('Earlier in $month'),
        ...dayLines(inMonth.where((t) => dateOf(t.time).isBefore(day))),
        if (!inMonth.any((t) => dateOf(t.time).isBefore(day)))
          const Text('No earlier payments this month.',
              style: TextStyle(color: Colors.grey)),
      ]),
    ];
  }

  /// The chosen month as a bank-statement sheet: date by date, debit and credit.
  List<Widget> statement(List<Txn> all) {
    final items = all
        .where((t) => t.time.year == month.year && t.time.month == month.month)
        .toList();
    final days = group(items, (t) => dateOf(t.time).toIso8601String());
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    final banks = group(items, (t) => bankOf(t.account));
    int out(Iterable<Txn> list) => total(list.where((t) => t.debit));
    int into(Iterable<Txn> list) => total(list.where((t) => !t.debit));

    Widget amount(int paise, Color color, {bool bold = false}) => Container(
          width: 94,
          padding: const EdgeInsets.only(left: 10),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(paise == 0 ? '—' : rupees(paise),
                style: TextStyle(
                    color: paise == 0 ? Colors.grey : color,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          ),
        );
    Widget line(Widget name, int debit, int credit, {bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: name),
            amount(debit, red, bold: bold),
            amount(credit, green, bold: bold),
          ]),
        );
    const head = TextStyle(color: Colors.grey, fontSize: 12);
    const header = Row(children: [
      Expanded(child: Text('Details', style: head)),
      SizedBox(
          width: 94,
          child: Text('Debit', textAlign: TextAlign.end, style: head)),
      SizedBox(
          width: 94,
          child: Text('Credit', textAlign: TextAlign.end, style: head)),
    ]);
    const strong = TextStyle(fontWeight: FontWeight.w700);

    return [
      card([
        title('${months[month.month - 1]} ${month.year} by bank'),
        header,
        for (final e in banks.entries)
          line(Text(e.key), out(e.value), into(e.value)),
        const Divider(),
        line(const Text('Total', style: strong), out(items), into(items),
            bold: true),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: items.isEmpty ? null : () => copySheet(items),
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy for Excel or Sheets'),
        ),
      ]),
      if (items.isEmpty) card([const Text('No transactions in this month.')]),
      for (final key in keys)
        card([
          line(Text(dayName(DateTime.parse(key)), style: strong),
              out(days[key]!), into(days[key]!),
              bold: true),
          const Divider(height: 8),
          header,
          for (final t in days[key]!)
            InkWell(
              onTap: () => sort(t),
              child: line(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.payee, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                      '${t.time.hour.toString().padLeft(2, '0')}:'
                      '${t.time.minute.toString().padLeft(2, '0')}'
                      ' · ${bankOf(t.account)}'
                      '${t.category == null ? '' : ' · ${t.category}'}',
                      style: head),
                  if (t.debit && t.category == null)
                    const Text('Details not added',
                        style: TextStyle(
                            color: Color(0xFFB45309), fontSize: 12)),
                ]),
                t.debit ? t.paise : 0,
                t.debit ? 0 : t.paise,
              ),
            ),
        ]),
    ];
  }

  /// Copies the rows as tab-separated text, which pastes into columns.
  Future<void> copySheet(List<Txn> items) async {
    String clean(String text) => text.replaceAll(RegExp(r'[\t\r\n]+'), ' ');
    String money(int paise) => (paise / 100).toStringAsFixed(2);
    final rows = [
      'Date\tTime\tBank\tName\tSection\tDebit\tCredit\tReference',
      for (final t in items)
        [
          '${t.time.day}-${months[t.time.month - 1].substring(0, 3)}-${t.time.year}',
          '${t.time.hour}:${t.time.minute.toString().padLeft(2, '0')}',
          bankOf(t.account),
          clean(t.payee),
          t.category ?? (t.debit ? 'Details not added' : ''),
          t.debit ? money(t.paise) : '',
          t.debit ? '' : money(t.paise),
          // The apostrophe stops a spreadsheet rounding the long number.
          t.reference == null ? '' : "'${t.reference}",
        ].join('\t'),
    ];
    await Clipboard.setData(ClipboardData(text: rows.join('\n')));
    say('${items.length} transactions copied');
  }

  /// Analytics: what each day cost, tap a day for its payments.
  Widget dayByDay(List<Txn> debits) {
    final days = group(debits, (t) => dateOf(t.time).toIso8601String());
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    final most = days.values.map(total).fold(1, max);
    return card([
      title('Day by day'),
      for (final key in keys.take(31))
        tapBar(dayName(DateTime.parse(key)), days[key]!, most,
            const Color(0xFF0F766E)),
    ]);
  }

  static const spans = {
    'Day': 1,
    'Month': 1,
    '3 months': 3,
    '12 months': 12,
    'All': 0
  };

  /// Everything about the one date chosen in the calendar.
  List<Widget> dayAnalytics(List<Txn> all) {
    final items = all.where((t) => dateOf(t.time) == day).toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    final debits = items.where((t) => t.debit).toList();
    final spent = total(debits);
    final received = total(items.where((t) => !t.debit));
    final when = '${day.day} ${months[day.month - 1]} ${day.year}';
    final heading = card([
      title(when),
      OutlinedButton.icon(
        onPressed: pickDate,
        icon: const Icon(Icons.calendar_month_outlined, size: 18),
        label: const Text('Choose another date'),
      ),
    ]);
    if (items.isEmpty) {
      return [heading, card([const Text('No payments on this date.')])];
    }
    final sections = group(debits, (t) => t.category ?? 'Unsorted').entries.toList()
      ..sort((a, b) => total(b.value).compareTo(total(a.value)));
    final accounts = group(debits, (t) => shownAccount(t.account));
    final times = group(debits, (t) {
      final h = t.time.hour;
      return h < 12 ? 'Morning' : h < 17 ? 'Afternoon' : 'Evening and night';
    });
    return [
      heading,
      card([
        title('Summary'),
        Wrap(spacing: 16, runSpacing: 12, children: [
          stat('Spent', rupees(spent)),
          stat('Received', rupees(received)),
          stat('Payments', '${debits.length}'),
          stat('Average payment',
              debits.isEmpty ? '—' : rupees(spent ~/ debits.length)),
          stat(
              'Biggest payment',
              debits.isEmpty
                  ? '—'
                  : rupees(debits.map((t) => t.paise).reduce(max))),
        ]),
      ]),
      if (sections.isNotEmpty)
        card([
          title('Where it went'),
          for (final e in sections)
            tapBar(e.key, e.value, spent, colorOf(e.key)),
        ]),
      if (debits.isNotEmpty)
        card([
          title('Time of day'),
          for (final name in ['Morning', 'Afternoon', 'Evening and night'])
            tapBar(name, times[name] ?? [], spent, accent),
        ]),
      if (accounts.isNotEmpty)
        card([
          title('Paid from'),
          for (final e in accounts.entries)
            tapBar(e.key, e.value, spent, accent),
        ]),
      card([title('Transactions'), for (final t in items) row(t)]),
    ];
  }

  /// The month of circles. Tapping a day opens its analytics.
  Future<void> pickDate() async {
    final chosen = await Navigator.push<DateTime>(
        context,
        MaterialPageRoute(
            builder: (_) => CalendarPage(
                txns: account == null || !txns.any((t) => t.account == account)
                    ? txns
                    : txns.where((t) => t.account == account).toList(),
                start: day,
                wrap: backdrop)));
    if (chosen == null) return;
    pick(chosen);
    setState(() {
      month = DateTime(chosen.year, chosen.month);
      tab = 1;
      span = 'Day';
    });
  }

  /// One button of the bottom bar. The highlight behind it slides between them.
  Widget navItem(int index, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    final selected = tab == index;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () => setState(() => tab = index),
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TweenAnimationBuilder<Color?>(
              duration: const Duration(milliseconds: 320),
              tween: ColorTween(
                  end: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant),
              builder: (_, ink, __) =>
                  Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, color: ink),
                const SizedBox(height: 2),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Payments in the chosen span, or in the span just before it.
  List<Txn> inSpan(List<Txn> all, {bool previous = false}) {
    final size = spans[span]!;
    if (size == 0) return previous ? [] : all;
    final shift = previous ? size : 0;
    final from = DateTime(month.year, month.month - size + 1 - shift);
    final to = DateTime(month.year, month.month + 1 - shift);
    return all
        .where((t) => !t.time.isBefore(from) && t.time.isBefore(to))
        .toList();
  }

  Map<String, List<Txn>> group(Iterable<Txn> items, String Function(Txn) key) {
    final groups = <String, List<Txn>>{};
    for (final t in items) {
      groups.putIfAbsent(key(t), () => []).add(t);
    }
    return groups;
  }

  Widget stat(String label, String value) => SizedBox(
        width: (MediaQuery.sizeOf(context).width - 92) / 2,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          Text(value,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget tapBar(String label, List<Txn> items, int of, Color color) => InkWell(
        onTap: items.isEmpty ? null : () => showList(label, items),
        child: bar('$label  (${items.length})', total(items), of, color),
      );

  Widget ranking(String heading, Iterable<MapEntry<String, List<Txn>>> entries,
      Color color) {
    final list = entries.take(8).toList();
    if (list.isEmpty) return const SizedBox();
    final most = list.map((e) => total(e.value)).reduce(max);
    return card([
      title(heading),
      for (final e in list) tapBar(e.key, e.value, most, color),
    ]);
  }

  List<Widget> analytics(List<Txn> all) {
    final current = span == 'Day' ? <Txn>[] : inSpan(all);
    final debits = current.where((t) => t.debit).toList();
    final credits = current.where((t) => !t.debit).toList();
    final spent = total(debits), received = total(credits);
    final before = inSpan(all, previous: true).where((t) => t.debit).toList();

    final chooser = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4)),
        segments: [
          for (final name in spans.keys)
            ButtonSegment(
                value: name,
                label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                        const {'3 months': '3M', '12 months': '1Y'}[name] ?? name,
                        softWrap: false))),
        ],
        selected: {span},
        onSelectionChanged: (value) => setState(() => span = value.first),
      ),
    );
    if (span == 'Day') return [chooser, ...dayAnalytics(all)];
    if (current.isEmpty) {
      return [
        chooser,
        card([const Text('No payments in this period.')])
      ];
    }

    // Days covered so far, so a month still running is not under-averaged.
    final now = DateTime.now();
    final first = spans[span] == 0
        ? current.map((t) => t.time).reduce((a, b) => a.isBefore(b) ? a : b)
        : DateTime(month.year, month.month - spans[span]! + 1);
    final monthEnd = DateTime(month.year, month.month + 1);
    final last = spans[span] == 0 || monthEnd.isAfter(now) ? now : monthEnd;
    final days = max(1, (last.difference(first).inHours / 24).ceil());

    final sizes = debits.map((t) => t.paise).toList()..sort();
    final categories = group(debits, (t) => t.category ?? 'Unsorted');
    final oldCategories = group(before, (t) => t.category ?? 'Unsorted');
    final ranked = categories.entries.toList()
      ..sort((a, b) => total(b.value).compareTo(total(a.value)));
    final payees = group(debits, (t) => t.payee).entries.toList();
    final byValue = [...payees]
      ..sort((a, b) => total(b.value).compareTo(total(a.value)));
    final byCount = [...payees]
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final sources = group(credits, (t) => t.payee).entries.toList()
      ..sort((a, b) => total(b.value).compareTo(total(a.value)));
    final largest = [...debits]..sort((a, b) => b.paise.compareTo(a.paise));

    final trend = [
      for (var back = 5; back >= 0; back--)
        DateTime(month.year, month.month - back)
    ];
    List<Txn> ofMonth(DateTime m, bool debit) => all
        .where((t) =>
            t.debit == debit &&
            t.time.year == m.year &&
            t.time.month == m.month)
        .toList();
    final trendMax = max(
        1,
        trend
            .map((m) =>
                max(total(ofMonth(m, true)), total(ofMonth(m, false))))
            .reduce(max));

    String change() {
      final old = total(before);
      if (old == 0) return '—';
      final percent = ((spent - old) * 100 / old).round();
      return '${percent > 0 ? '▲' : '▼'} ${percent.abs()}%';
    }

    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const dayParts = {
      'Night (12–6)': 0, 'Morning (6–12)': 6,
      'Afternoon (12–6)': 12, 'Evening (6–12)': 18,
    };
    const buckets = {
      'Up to ₹100': (0, 10000), '₹101–500': (10000, 50000),
      '₹501–2,000': (50000, 200000), 'Over ₹2,000': (200000, 1 << 60),
    };
    final accounts = group(current, (t) => t.account);
    final confirmed = current.where((t) => t.source == 'sms' && t.app != null);
    final appOnly = current.where((t) => t.source == 'app').toList();

    return [
      chooser,
      card([
        title('Summary'),
        Wrap(spacing: 16, runSpacing: 14, children: [
          stat('Spent', rupees(spent)),
          stat('Received', rupees(received)),
          stat('Net', rupees(received - spent)),
          stat('Savings rate',
              received == 0 ? '—' : '${((received - spent) * 100 / received).round()}%'),
          stat('Spend per day', rupees(spent ~/ days)),
          stat('Payments', '${debits.length}'),
          stat('Average payment',
              debits.isEmpty ? '—' : rupees(spent ~/ debits.length)),
          stat('Typical (median)',
              sizes.isEmpty ? '—' : rupees(sizes[sizes.length ~/ 2])),
          if (spans[span] != 0) stat('Spend vs previous', change()),
        ]),
      ]),
      if (debits.isNotEmpty) dayByDay(debits),
      card([
        title('Accounts'),
        for (final e in accounts.entries) ...[
          InkWell(
            onTap: () => showList(shownAccount(e.key), e.value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(shownAccount(e.key),
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                            '${e.value.length} payments'
                            '${balances.containsKey(e.key) ? ' · balance ${rupees(balanceOf(e.key))}' : ''}',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 12)),
                      ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('−${rupees(total(e.value.where((t) => t.debit)))}'),
                  Text('+${rupees(total(e.value.where((t) => !t.debit)))}',
                      style: const TextStyle(color: green)),
                ]),
              ]),
            ),
          ),
        ],
      ]),
      if (debits.isNotEmpty)
        card([
          title('Where it went'),
          SizedBox(
            height: 180,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(
                  size: const Size.square(180),
                  painter: Donut({
                    for (final e in ranked) e.key: total(e.value)
                  }, spent)),
              Text(rupees(spent),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w600)),
            ]),
          ),
          for (final e in ranked) ...[
            tapBar(e.key, e.value, spent, colorOf(e.key)),
            if (before.isNotEmpty)
              Text(
                  '${(total(e.value) * 100 / spent).round()}% · previous ${rupees(total(oldCategories[e.key] ?? []))}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ]),
      savingsCard(month),
      card([
        title('Monthly budgets · ${months[month.month - 1]}'),
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('New label'),
            onPressed: addSection,
          ),
        ),
        const Text('Tap a section to set its limit.',
            style: TextStyle(color: Colors.grey, fontSize: 12)),
        for (final name in spendNames)
          InkWell(
            onTap: () => setBudget(name),
            child: Builder(builder: (_) {
              final used = total(ofMonth(month, true)
                  .where((t) => t.category == name));
              final limit = int.tryParse(budgets[name] ?? '') ?? 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('${iconOf(name)} $name')),
                    Text(limit == 0
                        ? '${rupees(used)} · no limit'
                        : '${rupees(used)} of ${rupees(limit)}'),
                  ]),
                  if (limit > 0)
                    LinearProgressIndicator(
                      value: min(1, used / limit),
                      color: used > limit ? Colors.red : green,
                      minHeight: 6,
                    ),
                ]),
              );
            }),
          ),
      ]),
      card([
        title('6-month trend'),
        SizedBox(
          height: 130,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final m in trend)
              Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final debit in [true, false])
                              Tooltip(
                                message: rupees(total(ofMonth(m, debit))),
                                triggerMode: TooltipTriggerMode.tap,
                                child: Container(
                                  width: 12,
                                  height: 3 +
                                      100 *
                                          total(ofMonth(m, debit)) /
                                          trendMax,
                                  margin: const EdgeInsets.all(1),
                                  color: debit ? const Color(0xFF0F766E)
                                      : const Color(0xFF86EFAC),
                                ),
                              ),
                          ]),
                      Text(months[m.month - 1].substring(0, 3),
                          style: const TextStyle(fontSize: 11)),
                    ]),
              ),
          ]),
        ),
        const Text('Dark: spent · Light: received',
            style: TextStyle(color: Colors.grey, fontSize: 12)),
      ]),
      if (debits.isNotEmpty) ...[
        card([
          title('By weekday'),
          for (var d = 1; d <= 7; d++)
            tapBar(weekdays[d - 1],
                debits.where((t) => t.time.weekday == d).toList(), spent,
                const Color(0xFF0D9488)),
        ]),
        card([
          title('By time of day'),
          for (final e in dayParts.entries)
            tapBar(
                e.key,
                debits
                    .where((t) =>
                        t.time.hour >= e.value && t.time.hour < e.value + 6)
                    .toList(),
                spent,
                const Color(0xFF6366F1)),
        ]),
        card([
          title('By payment size'),
          for (final e in buckets.entries)
            tapBar(
                e.key,
                debits
                    .where((t) =>
                        t.paise > e.value.$1 && t.paise <= e.value.$2)
                    .toList(),
                spent,
                const Color(0xFFF97316)),
        ]),
        ranking('Top payees by amount', byValue, const Color(0xFF6366F1)),
        ranking('Most frequent payees', byCount, const Color(0xFFDB2777)),
        card([
          title('Largest payments'),
          for (final t in largest.take(5)) row(t),
        ]),
      ],
      ranking('Money received from', sources, green),
      card([
        title('Verification'),
        Wrap(spacing: 16, runSpacing: 14, children: [
          stat('Bank + app', '${confirmed.length}'),
          stat('App only, no bank', '${appOnly.length}'),
          stat('Bank only',
              '${current.where((t) => t.source != 'app' && t.source != 'manual' && t.app == null).length}'),
        ]),
        if (appOnly.isNotEmpty)
          TextButton(
              onPressed: () => showList('No bank alert', appOnly),
              child: const Text('Check these against your bank statement')),
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final accounts = txns.map((t) => t.account).toSet().toList()..sort();
    final selected = accounts.contains(account) ? account : null;
    final ofAccount = selected == null
        ? txns
        : txns.where((t) => t.account == selected).toList();
    final now = DateTime.now();

    Widget step(int by, IconData icon) {
      final next = DateTime(month.year, month.month + by);
      return IconButton(
        icon: Icon(icon),
        onPressed: next.isAfter(now) ? null : () => setState(() => month = next),
      );
    }

    Widget dayStep(int by, IconData icon) => IconButton(
          icon: Icon(icon),
          onPressed: by > 0 && picked == null
              ? null
              : () => pick(DateTime(day.year, day.month, day.day + by)),
        );

    final dark = Theme.of(context).brightness == Brightness.dark;
    return backdrop(Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      appBar: AppBar(
        titleSpacing: 8,
        title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (tab == 0 && everyDay)
            const Text('All days', style: TextStyle(fontSize: 17))
          else if (tab == 0 || (tab == 1 && span == 'Day')) ...[
            dayStep(-1, Icons.chevron_left),
            Text(dayName(day), style: const TextStyle(fontSize: 17)),
            dayStep(1, Icons.chevron_right),
          ] else ...[
            step(-1, Icons.chevron_left),
            Text('${months[month.month - 1]} ${month.year}',
                style: const TextStyle(fontSize: 17)),
            step(1, Icons.chevron_right),
          ],
        ])),
        actions: [
          IconButton(
              tooltip: 'Choose a date',
              onPressed: pickDate,
              icon: const Icon(Icons.calendar_month_outlined)),
          IconButton(
              tooltip: 'Import past SMS',
              onPressed: importing ? null : importSms,
              icon: const Icon(Icons.download_outlined)),
          IconButton(
              tooltip: 'Export to Excel',
              onPressed: exportExcel,
              icon: const Icon(Icons.upload_file_outlined)),
          PopupMenuButton<VoidCallback>(
            onSelected: (run) => run(),
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: appearance, child: const Text('Appearance')),
              PopupMenuItem(value: myLabels, child: const Text('My labels')),
              PopupMenuItem(
                  value: () => checkUpdate(asked: true),
                  child: const Text('Check for updates')),
              PopupMenuItem(
                  value: collected, child: const Text('Collected payments')),
              PopupMenuItem(
                  value: () => channel.invokeMethod('island'),
                  child: const Text('Island settings')),
              PopupMenuItem(value: gmail, child: const Text('Gmail alerts')),
              PopupMenuItem(
                  value: testAlert, child: const Text('Test with SMS text')),
              PopupMenuItem(value: reset, child: const Text('Reset all data')),
              PopupMenuItem(
                  value: () => Navigator.push(context,
                      MaterialPageRoute<void>(builder: (_) => const AboutPage())),
                  child: const Text('About')),
            ],
          ),
        ],
      ),
      floatingActionButton: tab == 0
          ? FloatingActionButton.extended(
              onPressed: addCash,
              icon: const Icon(Icons.add),
              label: const Text('Cash'))
          : null,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(36),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                border: Border.all(
                    color: dark ? const Color(0x26FFFFFF) : Colors.white),
              ),
              child: Material(
                key: const Key('bar'),
                color: dark ? const Color(0x8C1B262C) : const Color(0x99FFFFFF),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Stack(children: [
                    Positioned.fill(
                      child: AnimatedAlign(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment(tab - 1, 0),
                        child: FractionallySizedBox(
                          widthFactor: 1 / 3,
                          heightFactor: 1,
                          child: DecoratedBox(
                            key: const Key('pill'),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(children: [
                      navItem(0, Icons.receipt_long_outlined, 'Home'),
                      navItem(1, Icons.donut_large_outlined, 'Analytics'),
                      navItem(2, Icons.table_chart_outlined, 'Sheet'),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 180), children: [
        if (importing) const LinearProgressIndicator(),
        if (update != null && tab == 0)
          card(color: const Color(0x332563EB), [
            title('Update available: version ${update!['name']}'),
            const Text('Your entries are kept.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: updating ? null : installUpdate,
                child: Text(updating ? 'Downloading…' : 'Update'),
              ),
            ),
          ]),
        if (!overlay)
          card([
            ListTile(
                title: const Text('Allow popup over other apps'),
                onTap: () => channel.invokeMethod('allowOverlay'))
          ]),
        if (!sms)
          card([
            ListTile(
                title: const Text('Allow reading bank SMS'),
                onTap: () => channel.invokeMethod('allowSms'))
          ]),
        if (!listener)
          card([
            ListTile(
                title: const Text('Verify with Google Pay and Paytm'),
                subtitle: const Text('Allow notification access'),
                onTap: () => channel.invokeMethod('allowListener'))
          ]),
        if (tab == 0)
          card([
            InkWell(
              key: const Key('openSearch'),
              onTap: openSearch,
              child: const Row(children: [
                Icon(Icons.search, color: Colors.grey),
                SizedBox(width: 12),
                Expanded(
                    child: Text('Search all payments',
                        style: TextStyle(color: Colors.grey))),
                Icon(Icons.tune, color: Colors.grey),
              ]),
            ),
          ]),
        if (accounts.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: [
              for (final name in [null, ...accounts])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(name == null ? 'All accounts' : shownAccount(name)),
                    selected: name == selected,
                    onSelected: (_) => setState(() => account = name),
                  ),
                ),
            ]),
          ),
        ...(tab == 0
            ? overview(ofAccount)
            : tab == 1
                ? analytics(ofAccount)
                : statement(ofAccount)),
      ]),
    ));
  }
}

class Donut extends CustomPainter {
  Donut(this.parts, this.total);

  final Map<String, int> parts;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(12);
    var start = -pi / 2;
    for (final part in parts.entries) {
      final sweep = 2 * pi * part.value / total;
      canvas.drawArc(
          rect,
          start,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 20
            ..color = colorOf(part.key));
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(Donut old) => true;
}
