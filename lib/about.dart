import 'package:flutter/material.dart';
import 'main.dart';

const developer = 'AayushPatel1110';
const profileLink = 'https://github.com/$developer';
const projectLink = '$profileLink/SpendSorter';

/// What the app is, who made it and what it does with your data.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      );

  Widget link(String label, String detail, IconData icon, String url) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text(detail),
        trailing: const Icon(Icons.open_in_new, size: 18),
        onTap: () => channel.invokeMethod('openLink', {'url': url}),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('About')),
        body: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 32), children: [
          const Text('Spend Sorter',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
          FutureBuilder<String?>(
            future: channel.invokeMethod<String>('appVersion'),
            builder: (_, found) => Text('Version ${found.data ?? '…'}',
                style: const TextStyle(color: Colors.grey)),
          ),
          heading('About the app'),
          const Text(
              'Spend Sorter records the money going out of and into your bank '
              'accounts, sorts it into your own labels and shows where it went, '
              'so that you can spend less and save more.'),
          heading('What it does'),
          for (final line in const [
            'Reads bank SMS, and HDFC alerts from Gmail if you connect it',
            'Shows a popup to label each payment',
            'Search, filters, calendar and analytics',
            'Balance, monthly income and savings',
            'Exports your payments to Excel',
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('•  $line'),
            ),
          heading('Your data'),
          const Text(
              'Your entries are stored on this phone. The app connects to the '
              'internet only for Gmail, if you connect it, and for GitHub, to '
              'check for and download updates.'),
          heading('Please note'),
          const Text(
              'A payment can be missed or misread, so treat your bank statement '
              'as the record. Spend Sorter is not made or endorsed by any bank '
              'or payment app.'),
          heading('Developer'),
          link('Developer', developer, Icons.person_outline, profileLink),
          link('Project page', 'Source code, help and downloads', Icons.code,
              projectLink),
        ]),
      );
}
