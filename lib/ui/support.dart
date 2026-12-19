import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  Future<void> _copy(BuildContext context, String address) async {
    await Clipboard.setData(ClipboardData(text: address));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('copied'))),
      );
    }
  }

  Widget _addressCard(
    BuildContext context, {
    required String title,
    required String address,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            SelectableText(address),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _copy(context, address),
                icon: const Icon(Icons.copy),
                label: Text(tr('support_copy_address')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('support_project'))),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(tr('support_project_desc')),
        const SizedBox(height: 12),
        _addressCard(
          context,
          title: 'Bitcoin (BTC)',
          address: 'bc1q9snxw3sxntxcvzyetstmd57tyjcnllf20zunv5',
        ),
        _addressCard(
          context,
          title: 'Ethereum (ETH)',
          address: '0x9F325f199409d2f36Af00919E6388eCf930de558',
        ),
        _addressCard(
          context,
          title: 'TON',
          address: 'UQA6cjJLkmeCVCFvm57Qg2w6LQI3IxlZ37okZhmNryMZzgAp',
        ),
        const SizedBox(height: 8),
        Text(
          tr('support_crypto_note'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}
