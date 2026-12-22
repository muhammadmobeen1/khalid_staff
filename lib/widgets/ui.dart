import 'package:flutter/material.dart';

const navy = Color(0xFF103B80);
const blue = Color(0xFF1767DB);
const purple = Color(0xFF4377C5);
const green = Color(0xFF109B60);
const red = Color(0xFFD44A4A);
const amber = Color(0xFFD68B13);
// Backward-compatible alias used by receipt/history UI.
const orange = amber;

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        gradient: color == null ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, Color(0xFFF6FAFF)]) : null,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4EAF3)),
        boxShadow: const [BoxShadow(color: Color(0x110A1B3A), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: child,
    );
    if (onTap == null) return body;
    return InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: body);
  }
}

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  const StatCard({super.key, required this.label, required this.value, required this.icon, required this.accent});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: accent),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Color(0xFF51647F), fontSize: 13)),
        const SizedBox(height: 5),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(color: navy, fontSize: 23, fontWeight: FontWeight.w800))),
      ]),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  const StatusPill(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      );
}

class EmptyState extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  const EmptyState({super.key, required this.title, required this.message, this.icon = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 52, color: const Color(0xFF9AA8C0)),
        const SizedBox(height: 14),
        Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF51647F), height: 1.4)),
      ]),
    ),
  );
}

InputDecoration fieldDecoration(String label, {String? hint, IconData? icon}) => InputDecoration(
  labelText: label,
  hintText: hint,
  prefixIcon: icon == null ? null : Icon(icon),
  filled: true,
  fillColor: const Color(0xFFF7F9FC),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFDCE4F0))),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFDCE4F0))),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: blue, width: 1.6)),
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
);

/// Lightweight background, no continuous blur or image decoding.
class NetworkBackdrop extends StatelessWidget {
  final Widget child;
  const NetworkBackdrop({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFFE7F0FC), Color(0xFFF1F5FA), Color(0xFFF6F9FC)]))),
    Positioned(top: -76, right: -60, child: IgnorePointer(child: Container(
      width: 220, height: 220, decoration: BoxDecoration(shape: BoxShape.circle,
        color: const Color(0xFFE5EFFC), border: Border.all(color: Colors.white, width: 2))))),
    Positioned(bottom: 24, left: -58, child: IgnorePointer(child: Container(
      width: 155, height: 155, decoration: BoxDecoration(shape: BoxShape.circle,
        color: const Color(0xFFE8F1FD), border: Border.all(color: Colors.white, width: 2))))),
    child,
  ]);
}

class EntryMotion extends StatelessWidget {
  final Widget child;
  final int milliseconds;
  const EntryMotion({super.key, required this.child, this.milliseconds = 380});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.of(context).disableAnimations ? Duration.zero : Duration(milliseconds: milliseconds),
    curve: Curves.easeOutCubic,
    builder: (_, value, content) => Opacity(opacity: value,
      child: Transform.translate(offset: Offset(0, 14 * (1-value)), child: content)),
    child: child,
  );
}

class CustomerAvatar extends StatelessWidget {
  final String name;
  const CustomerAvatar({super.key, required this.name});
  @override
  Widget build(BuildContext context) {
    final display = name.trim();
    return Container(width: 46, height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFFE8F1FF), borderRadius: BorderRadius.circular(14)),
      child: Text(display.isEmpty ? '?' : display[0].toUpperCase(), style: const TextStyle(
        color: blue, fontSize: 20, fontWeight: FontWeight.w800)));
  }
}

class NavyPanel extends StatelessWidget {
  final Widget child;
  const NavyPanel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xFF103B80), Color(0xFF1767DB)]),
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [BoxShadow(color: Color(0x29103B80), blurRadius: 16, offset: Offset(0, 6))]),
    child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
  );
}

class DeveloperReceiptFooter extends StatelessWidget {
  const DeveloperReceiptFooter({super.key});
  @override
  Widget build(BuildContext context) => const Column(children: [
    Divider(height: 24, color: Color(0xFFDCE4EB)),
    Text('Need a similar billing software?', textAlign: TextAlign.center,
      style: TextStyle(color: Color(0xFF51647F), fontSize: 11)),
    SizedBox(height: 3),
    Text('Contact Developer', style: TextStyle(color: navy, fontSize: 12, fontWeight: FontWeight.w700)),
    Text('0307-8929774', style: TextStyle(color: navy, fontSize: 14, fontWeight: FontWeight.w900)),
  ]);
}
