import 'package:flutter/services.dart';

typedef PhoneContact = ({String name, String number});

const _contacts = MethodChannel('travelmate/contacts');

Future<PhoneContact?> pickPhoneContact() async {
  try {
    final contact = await _contacts.invokeMapMethod<String, String>(
      'pickPhoneContact',
    );
    if (contact == null) return null;
    return (
      name: contact['name']?.trim() ?? '',
      number: contact['number'] ?? '',
    );
  } on PlatformException {
    throw const FormatException(
      'Could not open this contact. Enter the number manually.',
    );
  } on MissingPluginException {
    throw const FormatException(
      'Contacts are unavailable here. Enter the number manually.',
    );
  }
}
