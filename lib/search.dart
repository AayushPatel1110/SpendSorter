import 'package:flutter/material.dart';
import 'main.dart';

/// Everything about a payment that can be searched for, in lower case.
String searchText(Txn t) => [
      t.payee,
      t.note,
      t.category ?? (t.debit ? 'unsorted' : ''),
      shownAccount(t.account),
      t.account,
      t.app ?? '',
      t.reference ?? '',
      rupees(t.paise),
      (t.paise / 100).toStringAsFixed(2),
      '${t.time.day} ${months[t.time.month - 1]} ${t.time.year}',
      t.debit ? 'debit spent' : 'credit received',
      if (t.sms) 'sms',
      if (t.mail) 'email',
      if (t.source == 'manual') 'cash added by you',
    ].join(' ').toLowerCase();

/// The payments that fit the words, the section and the dates, newest first.
/// Every word has to be found. [section] is null for all of them.
List<Txn> findPayments(
    List<Txn> all, String query, String? section, DateTimeRange? dates) {
  final words = query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
  final end = dates == null
      ? null
      : DateTime(dates.end.year, dates.end.month, dates.end.day + 1);
  bool fits(Txn t) {
    if (section == 'Unsorted' && !(t.debit && t.category == null)) return false;
    if (section == 'Received' && t.debit) return false;
    if (section != null &&
        section != 'Unsorted' &&
        section != 'Received' &&
        t.category != section) {
      return false;
    }
    if (dates != null &&
        (t.time.isBefore(dates.start) || !t.time.isBefore(end!))) {
      return false;
    }
    final text = searchText(t);
    return words.every(text.contains);
  }

  return all.where(fits).toList()..sort((a, b) => b.time.compareTo(a.time));
}

/// Search across every payment and account, narrowed by section and dates.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.changed,
    required this.payments,
    required this.row,
    required this.addSection,
    required this.removeSection,
  });

  final Listenable changed; // Fires after the payments are reloaded.
  final List<Txn> Function() payments;
  final Widget Function(Txn) row;
  final Future<String?> Function() addSection;
  final Future<void> Function(String) removeSection;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String query = '';
  String? section;
  DateTimeRange? dates;
  final sectionScroll = ScrollController();

  @override
  void dispose() {
    sectionScroll.dispose();
    super.dispose();
  }

  String shortDate(DateTime d) =>
      '${d.day} ${months[d.month - 1].substring(0, 3)} ${d.year}';

  Future<void> chooseDates() async {
    final now = dateOf(DateTime.now());
    final chosen = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: now,
      initialDateRange: dates,
      helpText: 'Show payments between',
      saveText: 'Show',
    );
    if (chosen != null && mounted) setState(() => dates = chosen);
  }

  Widget chips(List<Txn> all) {
    // A removed section stays listed while payments still carry its name.
    final names = {
      ...spendNames,
      for (final t in all)
        if (t.category != null) t.category!,
      ...incomeNames,
    };
    Widget chip(String label, String? value) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: GestureDetector(
            onLongPress: customNames.contains(value)
                ? () async {
                    await widget.removeSection(value!);
                    if (mounted && !customNames.contains(value)) {
                      setState(() => section = null);
                    }
                  }
                : null,
            child: ChoiceChip(
              label: Text(label),
              selected: section == value,
              onSelected: (_) => setState(() => section = value),
            ),
          ),
        );
    return SizedBox(
      height: 60,
      child: Scrollbar(
        controller: sectionScroll,
        thumbVisibility: true, // Shows that there are more sections.
        child: SingleChildScrollView(
          controller: sectionScroll,
          key: const Key('sections'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            chip('All', null),
            for (final name in names) chip('${iconOf(name)} $name', name),
            chip('❔ Unsorted', 'Unsorted'),
            chip('💰 Money received', 'Received'),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('New label'),
              onPressed: () async {
                final added = await widget.addSection();
                if (added != null && mounted) setState(() => section = added);
              },
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.changed,
        builder: (context, _) {
          final all = widget.payments();
          final found = findPayments(all, query, section, dates);
          final range = dates;
          return Scaffold(
            appBar: AppBar(
              titleSpacing: 0,
              title: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: TextField(
                  key: const Key('search'),
                  autofocus: true,
                  decoration: const InputDecoration(
                      hintText: 'Search anything', border: InputBorder.none),
                  onChanged: (text) => setState(() => query = text),
                ),
              ),
            ),
            body: Column(children: [
              chips(all),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: Text(range == null
                        ? 'Any date'
                        : '${shortDate(range.start)} – ${shortDate(range.end)}'),
                    onPressed: chooseDates,
                    onDeleted: range == null
                        ? null
                        : () => setState(() => dates = null),
                    deleteButtonTooltipMessage: 'Clear dates',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${found.length} ${found.length == 1 ? 'payment' : 'payments'}'
                    ' · Spent ${rupees(total(found.where((t) => t.debit)))}'
                    ' · Received ${rupees(total(found.where((t) => !t.debit)))}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              Expanded(
                child: found.isEmpty
                    ? const Center(child: Text('Nothing matches'))
                    : ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: found.length,
                        itemBuilder: (_, i) => widget.row(found[i]),
                      ),
              ),
            ]),
          );
        },
      );
}
