import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';

import 'package:image_picker/image_picker.dart';

import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/services/cloudinary_uploads.dart';
import '../../../core/services/external_links.dart';
import '../../../core/widgets/account_gate.dart';
import '../../profile/data/profile_repository.dart';
import '../data/places_repository.dart';
import '../domain/place_categories.dart';
import 'destination_row.dart';

class AddPlaceScreen extends ConsumerWidget {
  const AddPlaceScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AccountGate(
    child: ref.watch(placeUploadsReadyProvider)
        ? const _PlaceForm()
        : ListView(
            padding: const EdgeInsets.all(20),
            children: const [
              DestinationStatus(
                icon: AppIcons.photo_library_outlined,
                title: 'Place publishing unavailable',
                description: 'Photo uploads are not enabled yet. Cloudinary and the secure upload server must finish setup before you can publish places.',
              ),
            ],
          ),
  );
}

class _PlaceForm extends ConsumerStatefulWidget {
  const _PlaceForm();
  @override
  ConsumerState<_PlaceForm> createState() => _PlaceFormState();
}

class _PlaceFormState extends ConsumerState<_PlaceForm> {
  final _key = GlobalKey<FormState>();
  final _fields = {
    for (final key in [
      'name',
      'description',
      'address',
      'city',
      'country',
      'latitude',
      'longitude',
      'websiteUrl',
      'bookingUrl',
    ])
      key: TextEditingController(),
  };
  final _photos = <Uint8List>[];
  String _category = 'Nature';
  String? _requestId;
  String? _error;
  bool _busy = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _fields['country']!.text = 'Sri Lanka';
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final files = await ImagePicker().pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (files.isEmpty) return;
      if (_photos.length + files.length > 5) {
        throw const FormatException('Choose up to five photos in total.');
      }
      final photos = <Uint8List>[];
      for (final file in files) {
        final bytes = await file.readAsBytes();
        imageContentType(bytes);
        if (bytes.length > 5 * 1024 * 1024) {
          throw const FormatException('Each photo must be smaller than 5 MB.');
        }
        photos.add(bytes);
      }
      if (mounted) {
        setState(() {
          _photos.addAll(photos);
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    }
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    final website = httpsWebsite(_fields['websiteUrl']!.text);
    final booking = httpsWebsite(_fields['bookingUrl']!.text);
    if (booking != null &&
        (website == null || !sameWebsite(website, booking))) {
      setState(
        () => _error = 'Add the official website and use a booking link on the same domain.',
      );
      return;
    }
    if (_photos.isEmpty) {
      setState(() => _error = 'Choose at least one photo.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _progress = 0;
    });
    try {
      final repository = ref.read(placesRepositoryProvider);
      _requestId ??= repository.newRequestId();
      await repository.submit(
        requestId: _requestId!,
        fields: {
          for (final key in [
            'name',
            'description',
            'address',
            'city',
            'country',
            'websiteUrl',
            'bookingUrl',
          ])
            key: _fields[key]!.text.trim(),
          'category': _category,
          'latitude': double.parse(_fields['latitude']!.text),
          'longitude': double.parse(_fields['longitude']!.text),
        },
        images: _photos,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      _reset();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your place is now available on Home.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reset() => setState(() {
    _requestId = null;
    _photos.clear();
    _error = null;
    for (final field in _fields.values) {
      field.clear();
    }
    _fields['country']!.text = 'Sri Lanka';
  });

  Widget _input(
    String key,
    String label, {
    int max = 100,
    int lines = 1,
    bool coordinate = false,
    bool link = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _fields[key],
      enabled: !_busy && _requestId == null,
      maxLength: max,
      minLines: lines > 1 ? 3 : 1,
      maxLines: lines,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      keyboardType: coordinate
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : link
          ? TextInputType.url
          : TextInputType.text,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator: (value) {
        if (link && (value == null || value.trim().isEmpty)) return null;
        if (value == null || value.trim().isEmpty) return 'Enter $label';
        if (link && httpsWebsite(value) == null) {
          return 'Use a full https:// website address.';
        }
        if (key == 'description' && value.trim().length < 10) {
          return 'Use at least 10 characters.';
        }
        if (coordinate) {
          final number = double.tryParse(value);
          if (number == null ||
              !number.isFinite ||
              number.abs() > (key == 'latitude' ? 90 : 180)) {
            return 'Enter a valid $label';
          }
        }
        return null;
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Form(
      key: _key,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          AtlasPanel(
            radius: 30,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
            photo: Image.asset(
              'assets/images/sigiriya-view.jpg',
              fit: BoxFit.cover,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'FROM THE COMMUNITY',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.citron,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Semantics(
                  header: true,
                  child: Text(
                    'Share a travel place',
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your contributor identity is kept private. Only upload photos you have permission to share.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _FormSection(
            icon: AppIcons.edit_outlined,
            title: 'Place details',
            children: [
              _input('name', 'Place name'),
              _input('description', 'Description', max: 2000, lines: 4),
              DropdownButtonFormField<String>(
                icon: const AppIcon(AppIcons.expand_more),
                isExpanded: true,
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: placeCategories.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: _busy || _requestId != null
                    ? null
                    : (value) => setState(() => _category = value!),
              ),
            ],
          ),
          _FormSection(
            icon: AppIcons.add_location_alt_outlined,
            title: 'Location',
            children: [
              _input('address', 'Address', max: 200),
              _input('city', 'City / area', max: 80),
              _input('country', 'Country', max: 80),
              LayoutBuilder(
                builder: (context, constraints) {
                  final latitude = _input(
                    'latitude',
                    'Latitude',
                    coordinate: true,
                  );
                  final longitude = _input(
                    'longitude',
                    'Longitude',
                    coordinate: true,
                  );
                  final scale = MediaQuery.textScalerOf(context).scale(16);
                  if (constraints.maxWidth < 300 || scale > 20) {
                    return Column(children: [latitude, longitude]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: latitude),
                      const SizedBox(width: 10),
                      Expanded(child: longitude),
                    ],
                  );
                },
              ),
            ],
          ),
          _FormSection(
            icon: AppIcons.language,
            title: 'Reservations and links',
            description: 'Optional. A booking link must use the official website domain.',
            children: [
              _input('websiteUrl', 'Official website', max: 2048, link: true),
              _input(
                'bookingUrl',
                'Official booking link',
                max: 2048,
                link: true,
              ),
            ],
          ),
          _FormSection(
            icon: AppIcons.photo_library_outlined,
            title: 'Destination photos',
            description: 'JPEG, PNG, or WebP • up to 5 MB each',
            children: [
              if (_photos.isNotEmpty) ...[
                Wrap(
                  spacing: 9,
                  runSpacing: 8,
                  children: [
                    for (var index = 0; index < _photos.length; index++)
                      SizedBox(
                        width: 92,
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.memory(
                                _photos[index],
                                width: 92,
                                height: 74,
                                fit: BoxFit.cover,
                                semanticLabel: 'Selected photo ${index + 1}',
                              ),
                            ),
                            if (!_busy && _requestId == null)
                              TextButton(
                                onPressed: () =>
                                    setState(() => _photos.removeAt(index)),
                                child: const Text('Remove'),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                onPressed: _busy || _requestId != null || _photos.length >= 5
                    ? null
                    : _pick,
                icon: const AppIcon(AppIcons.add_photo_alternate_outlined),
                label: Text('Choose photos (${_photos.length}/5)'),
              ),
            ],
          ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    _error!,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                ),
              ),
            ),
          if (_busy) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _progress,
              semanticsLabel: 'Publishing progress',
            ),
            const SizedBox(height: 8),
            const Text('Uploading and preparing photos…'),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy
                  ? 'Publishing…'
                  : _requestId == null
                  ? 'Publish place'
                  : 'Retry publishing',
            ),
          ),
          if (_requestId != null && !_busy)
            TextButton(
              onPressed: _reset,
              child: const Text('Start a new submission'),
            ),
        ],
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.icon,
    required this.title,
    required this.children,
    this.description,
  });
  final AppIconData icon;
  final String title;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIcon(icon, size: 19, color: colors.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                  ),
                ],
              ),
              if (description != null) ...[
                const SizedBox(height: 4),
                Text(
                  description!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 13),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}
