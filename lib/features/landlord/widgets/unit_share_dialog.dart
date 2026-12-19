import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

const listingAppUrl = String.fromEnvironment('LISTING_APP_URL');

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
    final rent = unit['rentAmount']?.toString() ?? '';
    final type =
        unit['type']?.toString().toLowerCase().replaceAll('_', ' ') ?? 'unit';
    _caption = TextEditingController(
      text:
          '${unit['propertyName'] ?? 'Property'} - Unit ${unit['unitNumber'] ?? ''}\n'
          '${widget.address}\n'
          '${unit['numberOfBedrooms'] ?? 0} bed - '
          '${unit['numberOfBathrooms'] ?? 0} bath - $type\n'
          'TZS $rent per month\n\n'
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
              '${widget.unit['propertyName'] ?? 'Property'} - '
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
      title: const Text('Share rental unit'),
      content: SingleChildScrollView(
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
                  color: _isError ? Theme.of(context).colorScheme.error : null,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        TextButton(
          onPressed: () => _copy(widget.url, 'Link copied.'),
          child: const Text('Copy link'),
        ),
        TextButton(
          onPressed: () =>
              _copy('${_caption.text}\n\n${widget.url}', 'Post copied.'),
          child: const Text('Copy post'),
        ),
        Builder(
          builder: (buttonContext) => FilledButton(
            onPressed: () => _share(buttonContext),
            child: const Text('Share'),
          ),
        ),
      ],
    );
  }
}
