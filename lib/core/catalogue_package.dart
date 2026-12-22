/// Active package from the server snapshot. Fees are stored as integer paisa.
class CataloguePackage {
  final int id;
  final String name;
  final String speed;
  final int feeCents;

  const CataloguePackage({
    required this.id,
    required this.name,
    required this.speed,
    required this.feeCents,
  });

  static CataloguePackage? fromMap(Map<String, dynamic> raw) {
    final id = int.tryParse('${raw['id'] ?? ''}');
    final cents = int.tryParse('${raw['fee'] ?? ''}');
    final name = '${raw['name'] ?? ''}'.trim();
    final speed = '${raw['speed'] ?? ''}'.trim();
    final active = '${raw['active'] ?? '1'}'.toLowerCase();
    if (id == null || id <= 0 || cents == null || cents <= 0 ||
        cents > 1000000000 || (name.isEmpty && speed.isEmpty) ||
        (active != '1' && active != 'true')) {
      return null;
    }
    return CataloguePackage(id: id, name: name, speed: speed, feeCents: cents);
  }

  String get billingName => speed.isNotEmpty ? speed : name;
  String get label => name.isEmpty || name == speed || speed.isEmpty
      ? billingName : '$name · $speed';
  String get feeInput =>
      '${feeCents ~/ 100}.${(feeCents % 100).toString().padLeft(2, '0')}';

  bool matches(CataloguePackage other) =>
      id == other.id && feeCents == other.feeCents &&
      billingName == other.billingName;
}
