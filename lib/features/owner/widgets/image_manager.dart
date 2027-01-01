import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tante/services/tante_api.dart';

const int maxImageFileSizeBytes = 10 * 1024 * 1024;

class PickedImageFile {
  const PickedImageFile({
    required this.name,
    required this.bytes,
    this.mimeType,
  });

  final String name;
  final Uint8List bytes;
  final String? mimeType;
}

typedef ImageFilesPicker = Future<List<PickedImageFile>> Function();

Future<List<PickedImageFile>> pickDeviceImages() async {
  final picker = ImagePicker();
  final picked = await picker.pickMultiImage(requestFullMetadata: false);
  if (picked.isEmpty) return const [];
  final files = <PickedImageFile>[];
  for (final xFile in picked) {
    final bytes = await xFile.readAsBytes();
    files.add(
      PickedImageFile(
        name: xFile.name,
        bytes: bytes,
        mimeType: xFile.mimeType ?? _inferImageMimeType(xFile.name, bytes),
      ),
    );
  }
  return files;
}

String? _inferImageMimeType(String fileName, [List<int>? bytes]) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic')) return 'image/heic';
  if (lower.endsWith('.heif')) return 'image/heif';
  if (bytes != null && bytes.length >= 4) {
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
  }
  return null;
}

bool _isValidImageFile(PickedImageFile file) {
  final mime = file.mimeType?.toLowerCase();
  if (mime != null && mime.isNotEmpty) {
    return mime.startsWith('image/');
  }
  return _inferImageMimeType(file.name, file.bytes) != null;
}

String? imageUrlFromMap(Map<String, dynamic> image) {
  final raw = image['url'] ?? image['imageUrl'];
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? imageIdFromMap(Map<String, dynamic> image) {
  final id = image['id'];
  return id is num ? id.toInt() : int.tryParse(id?.toString() ?? '');
}

Future<void> showImagePreviewDialog(
  BuildContext context, {
  required List<Map<String, dynamic>> images,
  int initialIndex = 0,
}) async {
  final validImages = images
      .where((image) => imageUrlFromMap(image) != null)
      .toList();
  if (validImages.isEmpty) return;

  final safeInitialIndex = initialIndex.clamp(0, validImages.length - 1);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      var currentIndex = safeInitialIndex;
      return StatefulBuilder(
        builder: (context, setDialogState) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              PageView.builder(
                controller: PageController(initialPage: safeInitialIndex),
                itemCount: validImages.length,
                onPageChanged: (index) =>
                    setDialogState(() => currentIndex = index),
                itemBuilder: (context, index) => InteractiveViewer(
                  child: Center(
                    child: Image.network(
                      imageUrlFromMap(validImages[index])!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white54,
                        size: 56,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: IconButton.filled(
                  tooltip: 'Close preview',
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
              Positioned(
                bottom: 24,
                left: 16,
                right: 16,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Text(
                        '${currentIndex + 1} / ${validImages.length}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class ImageFilePickerSection extends StatefulWidget {
  const ImageFilePickerSection({
    super.key,
    required this.files,
    required this.onChanged,
    this.disabled = false,
    this.pickImages,
    this.label = 'Images',
  });

  final List<PickedImageFile> files;
  final ValueChanged<List<PickedImageFile>> onChanged;
  final bool disabled;
  final ImageFilesPicker? pickImages;
  final String label;

  @override
  State<ImageFilePickerSection> createState() => _ImageFilePickerSectionState();
}

class _ImageFilePickerSectionState extends State<ImageFilePickerSection> {
  String? _pickError;

  Future<void> _handlePick() async {
    setState(() => _pickError = null);
    final picker = widget.pickImages ?? pickDeviceImages;
    late final List<PickedImageFile> selected;
    try {
      selected = await picker();
    } on PlatformException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'photo_access_denied' =>
          'Photo library access denied. Enable Photos access for Tante in Settings.',
        'invalid_image' =>
          'Could not load that image from Photos (${error.message ?? error.code}). Try another photo or drag a JPEG/PNG into the Simulator.',
        'multiple_request' => 'Image picker is already open.',
        'channel-error' =>
          'Image picker is not built into the app yet. Press q to stop flutter run and start it again to rebuild.',
        _ =>
          'Could not open image picker (${error.code}): ${error.message ?? 'Unknown error'}',
      };
      setState(() => _pickError = message);
      return;
    } catch (error) {
      if (!mounted) return;
      final text = error.toString();
      setState(() {
        _pickError = text.contains('MissingPluginException')
            ? 'Image picker is not initialized. Stop the app and run flutter run again.'
            : 'Could not open image picker: $text';
      });
      return;
    }
    if (!mounted || selected.isEmpty) return;

    final accepted = <PickedImageFile>[];
    final errors = <String>[];
    for (final file in selected) {
      if (!_isValidImageFile(file)) {
        errors.add('${file.name} is not an image file.');
        continue;
      }
      if (file.bytes.length > maxImageFileSizeBytes) {
        errors.add('${file.name} is larger than 10 MB.');
        continue;
      }
      accepted.add(file);
    }

    if (errors.isNotEmpty) {
      setState(() => _pickError = errors.first);
    }
    if (accepted.isNotEmpty) {
      widget.onChanged([...widget.files, ...accepted]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
            color: const Color(0xFFF8FAFC),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: widget.disabled ? null : _handlePick,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Select images'),
              ),
              const SizedBox(height: 6),
              Text(
                'Image files only, up to 10 MB each.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (_pickError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _pickError!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ],
              if (widget.files.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...widget.files.asMap().entries.map((entry) {
                  final index = entry.key;
                  final file = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Image.memory(
                                file.bytes,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: const Color(0xFFE2E8F0),
                                  child: const Icon(
                                    Icons.image_outlined,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove ${file.name}',
                            onPressed: widget.disabled
                                ? null
                                : () {
                                    final next = [...widget.files]
                                      ..removeAt(index);
                                    widget.onChanged(next);
                                  },
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class ImageManagerDialog extends StatefulWidget {
  const ImageManagerDialog({
    super.key,
    required this.title,
    required this.images,
    required this.onUpload,
    required this.onDelete,
    required this.onImagesChanged,
    this.pickImages,
  });

  final String title;
  final List<Map<String, dynamic>> images;
  final Future<Map<String, dynamic>> Function(PickedImageFile file) onUpload;
  final Future<void> Function(int imageId) onDelete;
  final ValueChanged<List<Map<String, dynamic>>> onImagesChanged;
  final ImageFilesPicker? pickImages;

  @override
  State<ImageManagerDialog> createState() => _ImageManagerDialogState();
}

class _ImageManagerDialogState extends State<ImageManagerDialog> {
  late List<Map<String, dynamic>> _images = [...widget.images];
  List<PickedImageFile> _selectedFiles = const [];
  bool _uploading = false;
  int? _deletingId;
  String? _actionError;

  Future<void> _uploadSelected() async {
    if (_selectedFiles.isEmpty || _uploading) return;
    setState(() {
      _uploading = true;
      _actionError = null;
    });

    final uploaded = <Map<String, dynamic>>[];
    final failed = <PickedImageFile>[];
    String? errorMessage;

    for (final file in _selectedFiles) {
      try {
        final image = await widget.onUpload(file);
        uploaded.add(image);
      } on TanteApiException catch (error) {
        errorMessage = error.message;
        failed.add(file);
      } catch (error) {
        errorMessage = 'Could not upload ${file.name}: $error';
        failed.add(file);
      }
    }

    if (!mounted) return;
    final nextImages = [..._images, ...uploaded];
    setState(() {
      _images = nextImages;
      _selectedFiles = failed;
      _uploading = false;
      _actionError = errorMessage;
    });
    if (uploaded.isNotEmpty) {
      widget.onImagesChanged(nextImages);
    }
  }

  Future<void> _confirmAndDelete(int imageId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this image?'),
        content: const Text('This image will be permanently removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _deletingId = imageId;
      _actionError = null;
    });
    try {
      await widget.onDelete(imageId);
      if (!mounted) return;
      final nextImages = _images
          .where((image) => imageIdFromMap(image) != imageId)
          .toList();
      setState(() {
        _images = nextImages;
        _deletingId = null;
      });
      widget.onImagesChanged(nextImages);
    } on TanteApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _deletingId = null;
        _actionError = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleImages = _images
        .where((image) => imageUrlFromMap(image) != null)
        .toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _uploading ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ImageFilePickerSection(
                        files: _selectedFiles,
                        onChanged: (next) =>
                            setState(() => _selectedFiles = next),
                        disabled: _uploading,
                        pickImages: widget.pickImages,
                        label: 'Upload new images',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _selectedFiles.isEmpty || _uploading
                            ? null
                            : _uploadSelected,
                        icon: _uploading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.upload_outlined),
                        label: Text(
                          _selectedFiles.isEmpty
                              ? 'Upload images'
                              : 'Upload ${_selectedFiles.length} image${_selectedFiles.length == 1 ? '' : 's'}',
                        ),
                      ),
                      if (_actionError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _actionError!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      if (visibleImages.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('No images uploaded yet.'),
                        )
                      else
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: visibleImages.asMap().entries.map((entry) {
                            final index = entry.key;
                            final image = entry.value;
                            final id = imageIdFromMap(image);
                            final url = imageUrlFromMap(image)!;
                            final fileName =
                                image['fileName']?.toString() ?? 'Image';
                            final isPrimary = image['primaryImage'] == true;
                            final isDeleting = id != null && _deletingId == id;

                            return Container(
                              width: 146,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  GestureDetector(
                                    onTap: () => showImagePreviewDialog(
                                      context,
                                      images: visibleImages,
                                      initialIndex: index,
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: SizedBox(
                                        height: 92,
                                        child: Image.network(
                                          url,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Container(
                                            color: const Color(0xFFE2E8F0),
                                            child: const Icon(
                                              Icons.broken_image_outlined,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  if (isPrimary) ...[
                                    const SizedBox(height: 4),
                                    const Chip(
                                      label: Text('Primary'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                    ),
                                    onPressed: id == null || isDeleting
                                        ? null
                                        : () => _confirmAndDelete(id),
                                    child: isDeleting
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UnitAdvertisementPreviewDialog extends StatelessWidget {
  const UnitAdvertisementPreviewDialog({
    super.key,
    required this.unit,
    required this.propertyName,
    required this.address,
  });

  final Map<String, dynamic> unit;
  final String propertyName;
  final String address;

  @override
  Widget build(BuildContext context) {
    final rawImages = unit['images'];
    final images = rawImages is List
        ? rawImages
              .whereType<Map>()
              .map((img) => Map<String, dynamic>.from(img))
              .where((img) => imageUrlFromMap(img) != null)
              .toList()
        : const <Map<String, dynamic>>[];

    return AlertDialog(
      title: const Text('Unit advertisement preview'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unit ${unit['unitNumber'] ?? ''}',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (propertyName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(propertyName),
            ],
            if (address.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(address, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                Text('${unit['numberOfBedrooms'] ?? 0} bed'),
                Text('${unit['numberOfBathrooms'] ?? 0} bath'),
                Text('${unit['numberParkingSpots'] ?? 0} parking'),
                if (unit['rentAmount'] != null)
                  Text('TSh ${unit['rentAmount']} / month'),
              ],
            ),
            const SizedBox(height: 12),
            if (images.isEmpty)
              const Text('No unit images uploaded yet.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: images.asMap().entries.map((entry) {
                  final index = entry.key;
                  final img = entry.value;
                  final url = imageUrlFromMap(img)!;
                  return GestureDetector(
                    onTap: () => showImagePreviewDialog(
                      context,
                      images: images,
                      initialIndex: index,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 110,
                        height: 82,
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: const Color(0xFFE2E8F0),
                            child: const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
