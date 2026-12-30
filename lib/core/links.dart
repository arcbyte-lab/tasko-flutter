/// The code in a read-only link's address, `/s/tasko-web-…` (v2-B51); null
/// for any other address.
String? linkCode(Uri address) => switch (address.pathSegments) {
  ['s', final code] when code.isNotEmpty => code,
  _ => null,
};
