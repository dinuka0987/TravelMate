import 'expedition_surfaces.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/services/external_links.dart';
import '../../../core/utils/friendly_error.dart';
import '../../places/data/places_repository.dart';
import '../../places/domain/place.dart';
import '../data/trip_services.dart';
import '../domain/travel_plan.dart';

class StopEditor extends ConsumerStatefulWidget {
  const StopEditor({
    super.key,
    required this.id,
    this.stop,
    this.initialStayMinutes = 60,
  });
  final String id;
  final TripStop? stop;
  final int initialStayMinutes;
  @override
  ConsumerState<StopEditor> createState() => _StopEditorState();
}

class _StopEditorState extends ConsumerState<StopEditor> {
  final _form = GlobalKey<FormState>();
  final _query = TextEditingController();
  late final _name = TextEditingController(text: widget.stop?.name ?? '');
  late final _address = TextEditingController(text: widget.stop?.address ?? '');
  late final _latitude = TextEditingController(
    text: widget.stop?.latitude?.toString() ?? '',
  );
  late final _longitude = TextEditingController(
    text: widget.stop?.longitude?.toString() ?? '',
  );
  late final _stay = TextEditingController(
    text: (widget.stop?.stayMinutes ?? widget.initialStayMinutes).toString(),
  );
  late final _notes = TextEditingController(text: widget.stop?.notes ?? '');
  late String _placeId = widget.stop?.placeId ?? '';
  List<LocationResult>? _results;
  bool _looking = false;
  bool _coordinatesExpanded = false;
  String? _error;
  @override
  void dispose() {
    for (final field in [
      _query,
      _name,
      _address,
      _latitude,
      _longitude,
      _stay,
      _notes,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  void _select(
    String name,
    String address,
    double? lat,
    double? lng, {
    String placeId = '',
  }) {
    setState(() {
      _name.text = name;
      _address.text = address;
      _latitude.text = lat?.toString() ?? '';
      _longitude.text = lng?.toString() ?? '';
      _placeId = placeId;
      _results = null;
      _error = null;
    });
  }

  Future<void> _lookup() async {
    if (_looking) return;
    setState(() {
      _looking = true;
      _error = null;
      _results = null;
    });
    try {
      final results = await ref
          .read(tripServicesProvider)
          .findLocations(_query.text);
      if (mounted) setState(() => _results = results);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final lat = _latitude.text.trim(), lng = _longitude.text.trim();
    Navigator.pop(
      context,
      TripStop(
        id: widget.id,
        name: _name.text.trim(),
        address: _address.text.trim(),
        latitude: lat.isEmpty ? null : double.parse(lat),
        longitude: lng.isEmpty ? null : double.parse(lng),
        stayMinutes: int.parse(_stay.text),
        notes: _notes.text.trim(),
        placeId: _placeId,
        visited: widget.stop?.visited ?? false,
      ),
    );
  }

  String? _coordinate(String? value, bool latitude) {
    final text = value?.trim() ?? '';
    final other = latitude ? _longitude.text.trim() : _latitude.text.trim();
    if (text.isEmpty && other.isEmpty) return null;
    final number = double.tryParse(text);
    return number == null ||
            !number.isFinite ||
            number.abs() > (latitude ? 90 : 180)
        ? 'Enter a valid ${latitude ? 'latitude' : 'longitude'}.'
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final places = ref.watch(placesProvider).asData?.value ?? <Place>[];
    return AtlasPage(
      appBar: AtlasAppBar(
        title: Text(widget.stop == null ? 'Add trip stop' : 'Edit trip stop'),
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ExpeditionNote(
                icon: AppIcons.map_outlined,
                title: 'Pin a destination',
                copy:
                    'Choose a TravelMate place or find a location of your own.',
              ),
              const SizedBox(height: 18),
              if (places.isNotEmpty)
                DropdownButtonFormField<int>(
                  icon: const AppIcon(AppIcons.expand_more),
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Choose a TravelMate place',
                  ),
                  items: [
                    for (var i = 0; i < places.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          places[i].name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (i) {
                    if (i != null) {
                      final p = places[i];
                      _select(
                        p.name,
                        p.location,
                        p.latitude,
                        p.longitude,
                        placeId: p.id,
                      );
                    }
                  },
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  labelText: 'Find another location',
                  hintText: 'City, attraction, or landmark',
                ),
                onSubmitted: (_) => _lookup(),
              ),
              OutlinedButton.icon(
                onPressed: _looking ? null : _lookup,
                icon: const AppIcon(AppIcons.search),
                label: Text(_looking ? 'Finding locations…' : 'Find location'),
              ),
              const Text('Lookup sends the location text to a map service.'),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_results != null && _results!.isEmpty)
                const Text('No locations found.'),
              for (final result in _results ?? <LocationResult>[])
                Card(
                  child: ListTile(
                    title: Text(result.name),
                    subtitle: Text(result.address),
                    trailing: const AppIcon(AppIcons.add_location_alt_outlined),
                    onTap: () => _select(
                      result.name,
                      result.address,
                      result.latitude,
                      result.longitude,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              TextFormField(
                key: const Key('stop_name'),
                controller: _name,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Location name'),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Enter a location name.'
                    : null,
              ),
              TextFormField(
                key: const Key('stop_address'),
                controller: _address,
                onChanged: (_) => setState(() {
                  _latitude.clear();
                  _longitude.clear();
                  _placeId = '';
                }),
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Area or address (optional)',
                ),
              ),
              ExpansionTile(
                maintainState: true,
                onExpansionChanged: (value) =>
                    setState(() => _coordinatesExpanded = value),
                trailing: AppIcon(
                  _coordinatesExpanded
                      ? AppIcons.expand_less
                      : AppIcons.expand_more,
                ),
                title: const Text('Map coordinates'),
                subtitle: Text(
                  _latitude.text.isEmpty
                      ? 'Not set'
                      : '${_latitude.text}, ${_longitude.text}',
                ),
                children: [
                  TextFormField(
                    key: const Key('stop_latitude'),
                    controller: _latitude,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Latitude'),
                    validator: (v) => _coordinate(v, true),
                  ),
                  TextFormField(
                    key: const Key('stop_longitude'),
                    controller: _longitude,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Longitude'),
                    validator: (v) => _coordinate(v, false),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('stop_stay'),
                controller: _stay,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Time at this stop (minutes)',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 0 || n > 10080
                      ? 'Enter 0–10080 minutes.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('stop_notes'),
                controller: _notes,
                maxLength: 1000,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Stop notes (optional)',
                  hintText: 'Parking, booking details, things to do…',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _save, child: const Text('Save stop')),
              TextButton(
                onPressed: () => ref
                    .read(externalLinksProvider)
                    .open(Uri.parse('https://www.openstreetmap.org/copyright')),
                child: const Text('Location data © OpenStreetMap contributors'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
