/// Accepts international numbers and adds Sri Lanka's code to local mobiles.
String? normalizeMobileNumber(String value) {
  var number = value.trim().replaceAll(RegExp(r'[ ()-]'), '');
  if (number.startsWith('00')) number = '+${number.substring(2)}';
  if (RegExp(r'^0?7[0-9]{8}$').hasMatch(number)) {
    number = '+94${number.substring(number.length - 9)}';
  }
  return RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(number) ? number : null;
}
