import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/build_config.dart';
import '../config/klaro_links.dart';
import '../theme/klaro.dart';
import '../widgets/klaro_button.dart';

/// Shown once, before Klaro asks Android for SMS or contacts access.
///
/// Google Play requires a "prominent disclosure" inside the app, ahead of the
/// system permission prompt, saying what personal data is read, how it is
/// used and whether it leaves the device, followed by an explicit choice. It
/// is also simply the right thing to do: a finance app asking for SMS access
/// cold, with no explanation, is the moment people uninstall.
///
/// Every statement here must stay true to the code: SMS text is parsed on
/// the phone and never uploaded (see Expense.toSyncJson — only the parsed
/// fields plus a one-way dedupe hash are sent), and the contact list itself is
/// never uploaded, but a matched contact's name does become the payee name.
///
/// Pops `true` when the user chooses to continue, `false` for "Not now".
class DataDisclosureScreen extends StatelessWidget {
  const DataDisclosureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back is not consent: leaving this screen any way other than the
      // Continue button counts as "Not now".
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(false);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  children: [
                    const Text(
                      'Before Klaro starts',
                      style: TextStyle(
                        fontFamily: Klaro.display,
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        color: Klaro.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Here is exactly what Klaro reads on this phone and why. '
                      'Android will ask you to confirm each one next.',
                      style: TextStyle(
                          fontSize: 14.5, color: Klaro.textMuted, height: 1.45),
                    ),
                    const SizedBox(height: 24),
                    if (kSmsEnabled)
                      const _Item(
                        icon: Icons.sms_outlined,
                        title: 'Your SMS messages',
                        points: [
                          'Klaro reads bank and UPI transaction alerts to log '
                              'each payment automatically: the amount, who it '
                              'was paid to, the date, and whether money went '
                              'in or out.',
                          'This happens on your phone. The text of your '
                              'messages is never uploaded or shared. Personal '
                              'messages and OTPs are ignored.',
                          'Only the transaction details above are synced to '
                              'your Klaro account, so you can see them on the '
                              'web dashboard and restore them on a new phone.',
                        ],
                      ),
                    const _Item(
                      icon: Icons.contacts_outlined,
                      title: 'Your contacts',
                      points: [
                        'When you pay someone in your contacts, Klaro shows '
                            'their saved name instead of the bank\'s version '
                            'and files it under Personal.',
                        'Your contact list is never uploaded. Only the name '
                            'of the person a payment went to is saved with '
                            'that transaction.',
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'No ads, no selling your data, and you can delete your '
                      'account and everything in it from Settings at any time.',
                      style: TextStyle(
                          fontSize: 13, color: Klaro.textMuted, height: 1.45),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => launchUrl(
                          Uri.parse(KlaroLinks.privacy),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const Text('Read the privacy policy'),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KlaroButton(
                      label: 'Continue',
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(
                        kSmsEnabled
                            ? 'Not now — I\'ll add expenses myself'
                            : 'Not now',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.title, required this.points});

  final IconData icon;
  final String title;
  final List<String> points;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Klaro.surface,
        borderRadius: BorderRadius.circular(Klaro.radiusLg),
        border: Border.all(color: Klaro.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Klaro.violetLt, size: 22),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Klaro.text,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 10),
                    child: Icon(Icons.circle, size: 5, color: Klaro.textMuted),
                  ),
                  Expanded(
                    child: Text(
                      p,
                      style: const TextStyle(
                          fontSize: 13.5, color: Klaro.text, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
