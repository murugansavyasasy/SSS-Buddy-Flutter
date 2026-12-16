import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/model/ExhibitionModel.dart' show normalizeIndianMobile, isValidIndianMobile;
import '../viewModel/exhibition_viewmodel.dart' show isWhatsAppInstalled;
import 'open_in_browser.dart';

/// WhatsApp brand green.
const whatsAppGreen = Color(0xFF25D366);

/// True when [number] is a 10-digit Indian mobile (with or without +91 / 0),
/// i.e. starting 6–9; landlines get no WhatsApp button.
bool canWhatsAppChat(String number) {
  final n = normalizeIndianMobile(number);
  return isValidIndianMobile(n) && RegExp(r'^[6-9]').hasMatch(n);
}

/// Chat with [number] (no message): `whatsapp://send?phone=91…` for the app,
/// `https://wa.me/91…` for WhatsApp Web.
Uri whatsAppChatUri(String number, {bool web = false}) {
  final n = '91${normalizeIndianMobile(number)}';
  return web
      ? Uri.https('wa.me', '/$n')
      : Uri(scheme: 'whatsapp', host: 'send', queryParameters: {'phone': n});
}

/// Opens [number]'s WhatsApp chat: in the app when installed, else
/// WhatsApp Web in the browser. Returns true when it opened.
Future<bool> openWhatsAppChat(String number) async {
  if (!canWhatsAppChat(number)) return false;
  HapticFeedback.selectionClick();
  final hasApp = await isWhatsAppInstalled();
  if (hasApp) {
    try {
      if (await launchUrl(whatsAppChatUri(number), mode: LaunchMode.externalApplication)) return true;
    } catch (_) {
      // Fall through to WhatsApp Web.
    }
  }
  return openInBrowser(whatsAppChatUri(number, web: true));
}

/// A simple WhatsApp-style mark: round speech bubble with a tail and a
/// handset inside, drawn in [color] (Material Icons has no WhatsApp glyph).
class WhatsAppGlyph extends StatelessWidget {
  final double size;
  final Color color;

  const WhatsAppGlyph({super.key, this.size = 20, this.color = Colors.white});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _BubblePainter(color),
          child: Center(child: Icon(Icons.call_rounded, size: size * 0.5, color: color)),
        ),
      );
}

class _BubblePainter extends CustomPainter {
  final Color color;
  const _BubblePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.09;
    final c = Offset(s / 2, s / 2);
    final r = s / 2 - stroke;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Circle with a gap at the bottom-left where the tail sits.
    const gapStart = math.pi * 0.62, gap = math.pi * 0.22;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), gapStart + gap, math.pi * 2 - gap, false, paint);
    final a = Offset(c.dx + r * math.cos(gapStart), c.dy + r * math.sin(gapStart));
    final b = Offset(c.dx + r * math.cos(gapStart + gap), c.dy + r * math.sin(gapStart + gap));
    final tip = Offset(stroke * 0.9, s - stroke * 0.9);
    canvas.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(b.dx, b.dy),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.color != color;
}
