const placeCategories = <String, String>{
  'Hotel': 'Hotels',
  'Mountain': 'Mountains',
  'River': 'Rivers',
  'Beach': 'Beaches',
  'Waterfall': 'Waterfalls',
  'Nature': 'Nature',
  'Historic': 'Historic sites',
  'Temple': 'Temples',
  'Park': 'Parks',
  'Adventure': 'Adventure',
  'City': 'Cities',
  'Food': 'Food',
  'Other': 'Other',
};

String normalizeCategory(String value) {
  for (final entry in placeCategories.entries) {
    if (entry.key.toLowerCase() == value.trim().toLowerCase() ||
        entry.value.toLowerCase() == value.trim().toLowerCase()) {
      return entry.key;
    }
  }
  return 'Other';
}
