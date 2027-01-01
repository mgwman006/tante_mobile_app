import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

const listingAppUrl = String.fromEnvironment('LISTING_APP_URL');

String _formatRent(Object? value) {
  final amount = num.tryParse(value?.toString() ?? '');
  if (amount == null) return '—';
  final text = amount.toStringAsFixed(0);
  return text.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

String? unitListingUrl(int unitId, {String baseUrl = listingAppUrl}) {
  final uri = Uri.tryParse(baseUrl.trim());
  if (uri == null ||
      !uri.hasScheme ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final base = uri.toString().replaceFirst(RegExp(r'/+$'), '');
  return '$base/units/$unitId';
}

class UnitShareDialog extends StatefulWidget {
  const UnitShareDialog({
    super.key,
    required this.unit,
    required this.address,
    required this.url,
  });

  final Map<String, dynamic> unit;
  final String address;
  final String url;

  @override
  State<UnitShareDialog> createState() => _UnitShareDialogState();
}

class _UnitShareDialogState extends State<UnitShareDialog> {
  late final TextEditingController _caption;
  String? _message;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    final unit = widget.unit;
    final rent = _formatRent(unit['rentAmount']);
    final type =
        unit['type']?.toString().toLowerCase().replaceAll('_', ' ') ?? 'unit';
    _caption = TextEditingController(
      text:
          '🏠 ${unit['propertyName'] ?? 'Property'} — Unit ${unit['unitNumber'] ?? ''}\n'
          '📍 ${widget.address}\n'
          '🛏️ ${unit['numberOfBedrooms'] ?? 0} bed · '
          '🚿 ${unit['numberOfBathrooms'] ?? 0} bath · $type\n'
          '💰 TZS $rent per month\n\n'
          'For more details or to schedule a viewing, use the link below.',
    );
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _copy(String text, String success) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        setState(() {
          _message = success;
          _isError = false;
        });
      }
    } on PlatformException {
      if (mounted) {
        setState(() {
          _message = 'Unable to copy. Select and copy the text manually.';
          _isError = true;
        });
      }
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          title:
              '${widget.unit['propertyName'] ?? 'Property'} — '
              'Unit ${widget.unit['unitNumber'] ?? ''}',
          text: '${_caption.text}\n\n${widget.url}',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } on PlatformException {
      if (mounted) {
        setState(() {
          _message = 'Unable to open sharing. Copy the post instead.';
          _isError = true;
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _message = 'Sharing is unavailable. Copy the post instead.';
          _isError = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Share rental unit'),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
            iconSize: 24,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _caption,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(labelText: 'Caption'),
              ),
              const SizedBox(height: 12),
              SelectableText(widget.url),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(
                  _message!,
                  style: TextStyle(
                    color: _isError
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.link),
          label: const Text('Copy link'),
          onPressed: () => _copy(widget.url, 'Link copied.'),
        ),
        TextButton.icon(
          icon: const Icon(Icons.content_copy),
          label: const Text('Copy post'),
          onPressed: () =>
              _copy('${_caption.text}\n\n${widget.url}', 'Post copied.'),
        ),
        const SizedBox(width: 24),
        Builder(
          builder: (buttonContext) => FilledButton.icon(
            icon: const Icon(Icons.share),
            label: const Text('Share'),
            onPressed: () => _share(buttonContext),
          ),
        ),
      ],
    );
  }
}
