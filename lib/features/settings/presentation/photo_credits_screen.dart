import '../../../core/widgets/atlas_surfaces.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/bundled_photos.dart';

class PhotoCreditsScreen extends StatefulWidget {
  const PhotoCreditsScreen({super.key});
  @override
  State<PhotoCreditsScreen> createState() => _PhotoCreditsScreenState();
}

class _PhotoCreditsScreenState extends State<PhotoCreditsScreen> {
  late final _credits = Future.wait(
    bundledPhotoNames.entries.map((entry) async {
      final path = entry.key.replaceFirst(RegExp(r'\.jpg$'), '.credit.json');
      final data =
          jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>;
      return {'title': entry.value, ...data};
    }),
  );
  @override
  Widget build(BuildContext context) => AtlasPage(
    appBar: AtlasAppBar(title: const Text('Photo credits')),
    body: FutureBuilder(
      future: _credits,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text(
              'Photo credits could not load. Please reopen this page.',
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AtlasPanel(
              radius: 26,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Behind the lens',
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: 'Instrument Serif',
                      fontSize: 39,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bundled destination photographs are shared under the licenses below. Sources and any changes are recorded for each image.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: const Color(0xffe5ece8)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final (index, credit) in snapshot.data!.indexed)
              Card(
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: Image.asset(
                          bundledPhotoNames.keys.elementAt(index),
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        credit['title'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text((credit['artist'] as String).trim()),
                      Text(credit['license'] as String),
                      Text(credit['changes'] as String),
                      const SizedBox(height: 8),
                      SelectableText(credit['source'] as String),
                      SelectableText(credit['licenseUrl'] as String),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
