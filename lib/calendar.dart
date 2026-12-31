import 'dart:math';
import 'package:flutter/material.dart';
import 'main.dart';

/// A month of circles: the more spent on a day, the bigger its circle.
/// Tapping a day closes the page and returns that date.
class CalendarPage extends StatefulWidget {
  const CalendarPage(
      {super.key, required this.txns, required this.start, required this.wrap});

  final List<Txn> txns;
  final DateTime start;
  final Widget Function(Widget) wrap; // The app's background.

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime month = DateTime(widget.start.year, widget.start.month);
  late final Map<DateTime, int> spent = () {
    final days = <DateTime, int>{};
    for (final t in widget.txns.where((t) => t.debit)) {
      days.update(dateOf(t.time), (v) => v + t.paise, ifAbsent: () => t.paise);
    }
    return days;
  }();

  void step(int by) =>
      setState(() => month = DateTime(month.year, month.month + by));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = dateOf(DateTime.now());
    final last = DateTime(month.year, month.month + 1, 0).day;
    final blanks = month.weekday % 7; // Weeks start on Sunday.
    final dates = [
      for (var d = 1; d <= last; d++) DateTime(month.year, month.month, d)
    ];
    final most = dates.fold(0, (int m, d) => max(m, spent[d] ?? 0));
    final oldest = spent.keys.fold(today, (DateTime a, b) => b.isBefore(a) ? b : a);
    final canGoBack = month.isAfter(DateTime(oldest.year, oldest.month));
    final canGoOn = month.isBefore(DateTime(today.year, today.month));
    int sum(Iterable<DateTime> list) =>
        list.fold(0, (s, d) => s + (spent[d] ?? 0));

    Widget cell(DateTime date, double width) {
      final value = spent[date] ?? 0;
      final future = date.isAfter(today);
      // A gentle curve, so one very big day does not shrink all the others.
      final share = value == 0 ? 0.0 : pow(value / most, 0.35).toDouble();
      final size = width * (0.45 + 0.8 * share);
      return InkResponse(
        key: ValueKey(date),
        onTap: future ? null : () => Navigator.pop(context, date),
        child: Semantics(
          label: '${date.day} ${months[date.month - 1]}, spent ${rupees(value)}',
          child: SizedBox(
            width: width,
            height: width * 1.15,
            // The biggest circles may spill over their neighbours.
            child: OverflowBox(
              maxWidth: width * 1.3,
              maxHeight: width * 1.3,
              child: Stack(alignment: Alignment.center, children: [
                if (value > 0)
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF14B8A6)
                          .withValues(alpha: 0.22 + 0.45 * share),
                    ),
                  ),
                Text('${date.day}',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            date == today ? FontWeight.w800 : FontWeight.w500,
                        decoration:
                            date == today ? TextDecoration.underline : null,
                        color: future
                            ? scheme.onSurface.withValues(alpha: 0.3)
                            : scheme.onSurface)),
              ]),
            ),
          ),
        ),
      );
    }

    // Sunday to Saturday totals, including days from the neighbouring months.
    final weeks = [
      for (var from = DateTime(month.year, month.month, 1 - blanks);
          !from.isAfter(DateTime(month.year, month.month, last)) &&
              !from.isAfter(today);
          from = DateTime(from.year, from.month, from.day + 7))
        [for (var i = 0; i < 7; i++) DateTime(from.year, from.month, from.day + i)]
    ];
    String short(DateTime d) => '${d.day} ${months[d.month - 1]}';

    return widget.wrap(Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Calendar')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          IconButton(
              tooltip: 'Previous month',
              onPressed: canGoBack ? () => step(-1) : null,
              icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Column(children: [
              Text('${months[month.month - 1]} ${month.year}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700)),
              Text('${rupees(sum(dates))} spent',
                  style: TextStyle(color: scheme.onSurfaceVariant)),
            ]),
          ),
          IconButton(
              tooltip: 'Next month',
              onPressed: canGoOn ? () => step(1) : null,
              icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, box) {
          final width = box.maxWidth / 7;
          return Wrap(children: [
            for (var i = 0; i < blanks; i++) SizedBox(width: width - 0.01),
            for (final date in dates) cell(date, width - 0.01),
          ]);
        }),
        const SizedBox(height: 8),
        Row(children: [
          for (final name in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])
            Expanded(
                child: Text(name,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                        fontSize: 12, color: scheme.onSurfaceVariant))),
        ]),
        const SizedBox(height: 16),
        Text('Tap a day to see where the money went.',
            style: TextStyle(color: scheme.onSurfaceVariant)),
        const Divider(height: 32),
        for (final week in weeks)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${short(week.first)} – ${short(week.last)}',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
                  Text(rupees(sum(week)),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ]),
          ),
      ]),
    ));
  }
}
