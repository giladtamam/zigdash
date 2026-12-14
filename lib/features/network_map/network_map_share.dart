import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../shortcuts/shortcut_service.dart' show appChannel;
import 'network_map_layout.dart';
import 'network_map_model.dart';
import 'network_map_painter.dart';

/// The shared picture of a network map (docs/design/network-map.md 4.7).

const sharePictureSize = Size(1080, 1350);

/// Above this many devices on the map, only the hub and the routers get a
/// name: a picture can't be zoomed.
const shareLabelAll = 40;

/// Where the map is drawn in the picture.
const shareMapBox = Rect.fromLTRB(48, 296, 1032, 1198);

/// The least width, in picture pixels, a 20 px name needs to say anything
/// without breaking inside its words. Under it, routers get no name
/// either.
const shareLabelRoom = 60.0;

/// How much the map is scaled to fit [shareMapBox].
double shareMapScale(NetLayout layout) {
  final b = layout.bounds;
  if (b.isEmpty) return 1;
  return math.min(
    2.2,
    math.min(shareMapBox.width / b.width, shareMapBox.height / b.height),
  );
}

/// The file the picture is written to, inside the cache's `share/` folder
/// (the only folder the app's file provider hands out).
const sharePictureFile = 'network-map.png';

/// Where a shared picture leads.
const sharePictureLink =
    'https://zigdash.app/?utm_source=share&utm_campaign=network_map';

enum ShareTileKind { plain, amber, weak }

typedef ShareTile = ({String value, String label, ShareTileKind kind});

/// Everything the picture shows. The painter only draws this, so what a
/// picture can hold is checked here, without comparing pixels.
class SharePictureModel {
  const SharePictureModel({
    required this.kicker,
    required this.title,
    required this.demo,
    required this.tiles,
    required this.map,
    required this.layout,
    required this.labels,
    required this.hubLabel,
    this.footerName = 'ZigDash',
    this.footerLink = 'zigdash.app',
  });

  final String kicker;
  final String title;
  final bool demo;
  final List<ShareTile> tiles;
  final NetMap map;
  final NetLayout layout;

  /// The name drawn under each device, by address; none for a device that
  /// is not in it.
  final Map<String, String> labels;
  final String hubLabel;
  final String footerName;
  final String footerLink;

  /// Every word in the picture.
  Iterable<String> get texts => [
    kicker,
    title,
    for (final t in tiles) ...[t.value, t.label],
    hubLabel,
    ...labels.values,
    footerName,
    footerLink,
  ];
}

final _address = RegExp(r'0x[0-9a-fA-F]{4,}');

/// The name a device gets in the picture. One somebody gave it is kept; a
/// device never renamed (its Zigbee2MQTT name is its address) is drawn as
/// what it is, never with digits of the address.
String shareLabelOf(NetNode n, AppLocalizations l10n) {
  if (n.named && !_address.hasMatch(n.name)) return n.name;
  final what = n.what;
  if (what != null && what.isNotEmpty && !_address.hasMatch(what)) return what;
  return n.kind == NetNodeKind.router
      ? l10n.networkMapRouter
      : l10n.networkMapDevice;
}

SharePictureModel buildSharePicture(
  NetMap map,
  AppLocalizations l10n, {
  required bool demo,
}) {
  final layout = layoutNetworkMap(map);
  final placed = [
    for (final n in map.nodes)
      if (layout.at.containsKey(n.ieee)) n,
  ];
  final all = placed.length <= shareLabelAll;
  // A crowded map drawn small: names would be a few letters each.
  final none = shareMapScale(layout) * (netSlot - 8) < shareLabelRoom;
  final devices = map.nodes.where((n) => n.kind != NetNodeKind.hub).length;
  final routers = map.nodes.where((n) => n.kind == NetNodeKind.router).length;
  final weak = placed.where((n) => n.weak).length;
  return SharePictureModel(
    kicker: demo ? 'ZIGBEE2MQTT · ${l10n.networkMapDemo.toUpperCase()}' : 'ZIGBEE2MQTT',
    title: l10n.networkMapShareTitle,
    demo: demo,
    tiles: [
      (
        value: '$devices',
        label: l10n.networkMapShareDevices(devices),
        kind: ShareTileKind.plain,
      ),
      (
        value: '$routers',
        label: l10n.networkMapShareRouters(routers),
        kind: ShareTileKind.amber,
      ),
      if (weak > 0)
        (
          value: '$weak',
          label: l10n.networkMapShareWeak(weak),
          kind: ShareTileKind.weak,
        ),
    ],
    map: map,
    layout: layout,
    labels: {
      for (final n in placed)
        if (!none &&
            (n.kind == NetNodeKind.router ||
                (n.kind == NetNodeKind.endDevice && all)))
          n.ieee: shareLabelOf(n, l10n),
    },
    hubLabel: l10n.networkMapHub,
  );
}

/// Draws [model] at [sharePictureSize], always in the dark look. [icon] is
/// the ZigDash icon; left out, its place stays empty.
void paintSharePicture(Canvas canvas, SharePictureModel model, {ui.Image? icon}) {
  const look = NetMapLook.dark;
  const w = 1080.0, h = 1350.0, side = 72.0;
  canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = look.ground);

  TextPainter text(
    String s, {
    required double size,
    required Color color,
    String family = SignalFonts.body,
    FontWeight weight = FontWeight.w400,
    double? spacing,
    double height = 1.1,
    double maxWidth = double.infinity,
    int maxLines = 1,
  }) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: family,
        fontFamilyFallback: SignalFonts.fallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: height,
      ),
    ),
    textDirection: netTextDirection(s),
    maxLines: maxLines,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);

  // Tiles on the right, the title in what is left.
  // A tile's words get two lines: "schwache Verbindungen".
  const tileW = 150.0, tileH = 134.0, tileGap = 14.0, top = 64.0;
  final tilesW =
      model.tiles.length * tileW + (model.tiles.length - 1) * tileGap;
  var x = w - side - tilesW;
  final titleRoom = x - side - 32;

  final kicker = text(
    model.kicker,
    size: 24,
    color: look.amber,
    weight: FontWeight.w600,
    spacing: 2.9,
    maxWidth: titleRoom,
  );
  kicker.paint(canvas, const Offset(side, top));
  // As large as fits on two lines without being cut ("Mein
  // Zigbee-Netzwerk" needs a smaller size than the English).
  TextPainter titleAt(double size) => text(
    model.title,
    size: size,
    color: look.ink,
    family: SignalFonts.display,
    weight: FontWeight.w700,
    spacing: -1.5,
    height: 1.02,
    maxWidth: titleRoom,
    maxLines: 2,
  );
  var title = titleAt(76);
  for (var size = 70.0; title.didExceedMaxLines && size >= 40; size -= 6) {
    title.dispose();
    title = titleAt(size);
  }
  title.paint(canvas, Offset(side, top + kicker.height + 10));
  final headerBottom = top + kicker.height + 10 + title.height;

  final tileTop = headerBottom - tileH;
  for (final t in model.tiles) {
    final weak = t.kind == ShareTileKind.weak;
    canvas.drawRRect(
      RRect.fromLTRBR(x, tileTop, x + tileW, tileTop + tileH, const Radius.circular(22)),
      Paint()..color = weak ? look.weakFill : look.tile,
    );
    final value = text(
      t.value,
      size: 48,
      color: switch (t.kind) {
        ShareTileKind.plain => look.ink,
        ShareTileKind.amber => look.amber,
        ShareTileKind.weak => look.weak,
      },
      family: SignalFonts.display,
      weight: FontWeight.w700,
    );
    value.paint(canvas, Offset(x + 20, tileTop + 16));
    final label = text(
      t.label,
      size: 18,
      color: weak ? look.weak : look.inkMuted,
      maxWidth: tileW - 32,
      maxLines: 2,
    );
    label.paint(canvas, Offset(x + 20, tileTop + 16 + value.height + 2));
    value.dispose();
    label.dispose();
    x += tileW + tileGap;
  }
  kicker.dispose();
  title.dispose();

  // Footer.
  const footerTop = h - 56 - 48;
  canvas.drawLine(
    const Offset(side, footerTop - 20),
    const Offset(w - side, footerTop - 20),
    Paint()
      ..color = look.ring
      ..strokeWidth = 1,
  );
  const iconBox = Rect.fromLTWH(side, footerTop, 48, 48);
  if (icon != null) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(iconBox, const Radius.circular(12)));
    canvas.drawImageRect(
      icon,
      Rect.fromLTWH(0, 0, icon.width.toDouble(), icon.height.toDouble()),
      iconBox,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }
  final name = text(
    model.footerName,
    size: 32,
    color: look.ink,
    family: SignalFonts.display,
    weight: FontWeight.w700,
  );
  name.paint(canvas, Offset(side + 48 + 14, footerTop + (48 - name.height) / 2));
  final link = text(model.footerLink, size: 24, color: look.inkMuted);
  link.paint(
    canvas,
    Offset(w - side - link.width, footerTop + (48 - link.height) / 2),
  );
  name.dispose();
  link.dispose();

  // The map, scaled to fit what is left.
  const box = shareMapBox;
  final b = model.layout.bounds;
  if (b.isEmpty) return;
  final scale = shareMapScale(model.layout);
  canvas.save();
  // A ring wider than the map's room stays inside it.
  canvas.clipRect(box);
  canvas.translate(
    box.left + (box.width - b.width * scale) / 2,
    box.top + (box.height - b.height * scale) / 2,
  );
  canvas.scale(scale);
  NetMapPainter(
    map: model.map,
    layout: model.layout,
    look: look,
    hubLabel: model.hubLabel,
    labelOf: (n) => model.labels[n.ieee],
    // Names are never under 20 px in the picture.
    labelScale: math.max(1, 20 / (11 * scale)),
  ).paint(canvas, b.size);
  canvas.restore();
}

/// [model] as a PNG.
Future<Uint8List> renderSharePicture(SharePictureModel model, {ui.Image? icon}) async {
  final recorder = ui.PictureRecorder();
  paintSharePicture(Canvas(recorder), model, icon: icon);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    sharePictureSize.width.toInt(),
    sharePictureSize.height.toInt(),
  );
  picture.dispose();
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// The ZigDash icon for the picture's footer; null when it can't be read.
Future<ui.Image?> loadShareIcon() async {
  try {
    final data = await rootBundle.load('assets/share/icon.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

/// Writes [png] where the app's file provider can hand it out, and opens
/// the system share sheet with it and [text]. False when there is no share
/// sheet or it could not be opened. Replaced in tests.
Future<bool> Function(Uint8List png, String text) shareNetworkPicture =
    (png, text) async {
      final dir = Directory('${(await getTemporaryDirectory()).path}/share');
      await dir.create(recursive: true);
      await File('${dir.path}/$sharePictureFile').writeAsBytes(png, flush: true);
      return await appChannel.invokeMethod<bool>('shareImage', {
            'name': sharePictureFile,
            'text': text,
          }) ??
          false;
    };

/// Empties the folder shared pictures are written to (a home was deleted:
/// the picture holds its device names).
Future<void> clearSharedPictures() async {
  try {
    final dir = Directory('${(await getTemporaryDirectory()).path}/share');
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {}
}

/// Whether this platform can share a picture: Android, and iPhone since
/// 3.16.0 (AppChannel.swift's `shareImage`).
bool Function() canShareNetworkPicture =
    () => Platform.isAndroid || Platform.isIOS;

/// Whether the star ask may follow a share. Not on iPhone: its share sheet
/// opens inside the app, so the app doesn't leave the front and the ask
/// would come later, out of place.
bool Function() starAfterShare = () => !Platform.isIOS;

/// Where the star ask leads (docs/design/network-map.md 4.8).
final starPage = Uri.parse('https://github.com/giladtamam/zigdash');

/// The local-settings flag: the star ask was shown on this install.
const starAskedKey = 'network_map_star_asked';

/// Opens [starPage] in the browser; a test swaps it.
Future<void> Function() openStarPage = () async {
  await launchUrl(starPage, mode: LaunchMode.externalApplication);
};
