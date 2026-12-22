import 'package:flutter/material.dart';
import '../core/helpers.dart';
import 'ui.dart';

/// Receipt-paper reveal on successful collection submission. This is a
/// preview, independent of Bluetooth and never sends a printer command.
class ReceiptFeedReveal extends StatelessWidget {
  final Widget child;
  static const duration = Duration(milliseconds: 3500);
  const ReceiptFeedReveal({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ClipRect(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: MediaQuery.of(context).disableAnimations ? Duration.zero : duration,
      curve: Curves.linear,
      builder: (_, value, content) => Align(
        key: const ValueKey('receipt-paper-feed'),
        alignment: Alignment.topCenter, heightFactor: value, child: content,
      ),
      child: child,
    ),
  );
}

/// This is a visual feed animation, not a hardware paper-position sensor.
class PrintingAnimationDialog extends StatefulWidget {
  final Future<void> Function(VoidCallback onSending) send;
  final Map<String, dynamic> receipt;
  final String printerName;
  static const duration = Duration(milliseconds: 3500);
  const PrintingAnimationDialog({super.key, required this.send, required this.receipt, required this.printerName});
  @override State<PrintingAnimationDialog> createState() => _PrintingAnimationDialogState();
}
class _PrintingAnimationDialogState extends State<PrintingAnimationDialog> with SingleTickerProviderStateMixin {
  late final AnimationController feed = AnimationController(vsync: this, duration: PrintingAnimationDialog.duration);
  bool connected = false;
  bool sent = false;
  String? error;
  bool get complete => sent && feed.isCompleted;

  @override void initState() {
    super.initState();
    feed.addStatusListener((_) { if (mounted) setState(() {}); });
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _send(); });
  }
  Future<void> _send() async {
    try {
      await widget.send(() {
        if (!mounted) return;
        setState(() => connected = true);
        if (MediaQuery.of(context).disableAnimations) {
          feed.value = 1;
        } else {
          feed.forward();
        }
      });
      if (mounted) setState(() => sent = true);
    } catch (e) {
      if (!mounted) return;
      feed.stop();
      setState(() => error = e.toString());
    }
  }
  @override void dispose() { feed.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) {
    final r = widget.receipt;
    final p = r['payload'] is Map ? Map<String, dynamic>.from(r['payload']) : <String, dynamic>{};
    final status = error != null ? 'Printer error' : complete ? 'Receipt sent' : connected ?
        (feed.isCompleted ? 'Waiting for printer response…' : 'Sending receipt…') : 'Connecting to printer…';
    return PopScope(canPop: complete || error != null, child: Dialog(
      backgroundColor: Colors.transparent, insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF091B33), Color(0xFF183B69)])),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text(widget.printerName, style: const TextStyle(color: Color(0xFFC5D8F4))),
          const SizedBox(height: 22),
          AnimatedBuilder(animation: feed, builder: (_, __) => Column(children: [
            Container(width: double.infinity, constraints: const BoxConstraints(maxWidth: 290),
              padding: const EdgeInsets.fromLTRB(15, 16, 15, 13),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF707B87), Color(0xFF29313D)]),
                border: Border.all(color: const Color(0xFF8993A0)), boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 13, offset: Offset(0, 6))]),
              child: Column(children: [
                Row(children: [
                  const Icon(Icons.power_settings_new, color: Color(0xFFC7D1DE), size: 19),
                  const Spacer(),
                  Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle,
                    color: error != null ? red : connected ? const Color(0xFF60ED8B) : amber,
                    boxShadow: connected && error == null ? const [BoxShadow(color: Color(0xFF37E983), blurRadius: 10, spreadRadius: 2)] : [])),
                ]),
                const SizedBox(height: 10),
                const Text('KHALID NETWORKS', style: TextStyle(letterSpacing: 1.6, fontWeight: FontWeight.w900, color: Colors.white, fontSize: 14)),
                const SizedBox(height: 12),
                Container(height: 13, decoration: BoxDecoration(color: const Color(0xFF070B12), borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: const Color(0xFF111A27), width: 2))),
              ])),
            ClipRect(child: Align(alignment: Alignment.topCenter, heightFactor: feed.value, child:
              ClipPath(clipper: _TearEdge(), child: Container(width: 230, color: Colors.white,
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 18), child: Column(children: [
                  Image.asset('assets/khalid-networks-logo.png', height: 37),
                  const SizedBox(height: 5),
                  const Text('INTERNET BILL COLLECTION RECEIPT', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: navy)),
                  Text('${r['receipt_no'] ?? ''}', style: const TextStyle(fontSize: 10, color: navy)),
                  const Divider(height: 16),
                  Text('${r['customer_name'] ?? p['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, color: navy)),
                  const SizedBox(height: 6),
                  Text(money(p['amount']), style: const TextStyle(fontSize: 23, color: navy, fontWeight: FontWeight.w900)),
                  const Text('AMOUNT PAID', style: TextStyle(fontSize: 10, color: navy)),
                  const DeveloperReceiptFooter(),
                ]))))),
            const SizedBox(height: 20),
            ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(
              minHeight: 6, value: connected ? feed.value : null,
              backgroundColor: const Color(0xFF395777), color: const Color(0xFF60ED8B))),
          ])),
          const SizedBox(height: 12),
          if (error != null) Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFB3B3)))
          else Text(complete ? 'Printer accepted the data. Check the printed paper.' : 'Please keep Bluetooth connected.',
              textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFC5D8F4), fontSize: 12)),
          if (complete || error != null) ...[
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: FilledButton(
              onPressed: () => Navigator.pop(context, complete), child: Text(complete ? 'Done' : 'Close'))),
          ],
        ])),
      )),
    ));
  }
}
class _TearEdge extends CustomClipper<Path> {
  @override Path getClip(Size size) {
    final path = Path()..moveTo(0, 0)..lineTo(size.width, 0)..lineTo(size.width, size.height-6);
    for (var x = size.width; x > 0; x -= 10) {
      path.lineTo((x-5).clamp(0.0, size.width).toDouble(), size.height);
      path.lineTo((x-10).clamp(0.0, size.width).toDouble(), size.height-6);
    }
    return path..lineTo(0, 0)..close();
  }
  @override bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
