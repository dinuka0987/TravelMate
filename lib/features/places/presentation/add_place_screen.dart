import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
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

class AddPlaceScreen extends ConsumerWidget {
  const AddPlaceScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AccountGate(
    child: ref.watch(placeUploadsReadyProvider)
        ? const _PlaceForm()
        : const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Photo uploads are not enabled yet. Cloudinary and the secure upload server must finish setup before you can publish places.',
                textAlign: TextAlign.center,
              ),
            ),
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
      maxLines: lines,
      keyboardType: coordinate
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : link
          ? TextInputType.url
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        counterText: '',
      ),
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
  Widget build(BuildContext context) => Form(
    key: _key,
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AtlasPanel(
          child: SizedBox(
            width: double.infinity,
            child: Text(
              'Share a travel place',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: AppColors.white),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Your contributor identity is kept private. Only upload photos you have permission to share.',
        ),
        const SizedBox(height: 20),
        _input('name', 'Place name'),
        _input('description', 'Description', max: 2000, lines: 4),
        DropdownButtonFormField<String>(
          icon: const AppIcon(AppIcons.expand_more),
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
        const SizedBox(height: 16),
        const SectionLabel('Location'),
        _input('address', 'Address', max: 200),
        _input('city', 'City / area', max: 80),
        _input('country', 'Country', max: 80),
        const SectionLabel('Reservations and links'),
        _input('websiteUrl', 'Official website ', max: 2048, link: true),
        _input('bookingUrl', 'Official booking link', max: 2048, link: true),
        const SizedBox(height: 12),
        _input('latitude', 'Latitude', coordinate: true),
        _input('longitude', 'Longitude', coordinate: true),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var index = 0; index < _photos.length; index++)
              SizedBox(
                width: 100,
                child: Column(
                  children: [
                    Image.memory(
                      _photos[index],
                      width: 100,
                      height: 75,
                      fit: BoxFit.cover,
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
        OutlinedButton.icon(
          onPressed: _busy || _requestId != null || _photos.length >= 5
              ? null
              : _pick,
          icon: const AppIcon(AppIcons.add_photo_alternate_outlined),
          label: Text('Choose photos (${_photos.length}/5)'),
        ),
        const Text('JPEG, PNG, or WebP • up to 5 MB each'),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(_error!),
          ),
        if (_busy) ...[
          LinearProgressIndicator(value: _progress),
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
