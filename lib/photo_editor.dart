import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Stored photos are this many pixels square (about 15-25 KB as JPEG).
const photoPixels = 256;

// ---------------- Pick, then crop ----------------

/// Lets the user pick a picture and frame it in a circle.
/// Returns a small square JPEG, or null if they backed out.
Future<Uint8List?> pickAndCropPhoto(BuildContext context, ImageSource source) async {
  final XFile? picked;
  try {
    // The picker shrinks big camera photos before they reach us, so the
    // crop screen never holds a full 50 MP picture in memory.
    picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
      requestFullMetadata: false,
    );
  } on PlatformException catch (e) {
    debugPrint('pickImage failed: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(source == ImageSource.camera
            ? "Couldn't open the camera"
            : "Couldn't open your photos"),
      ));
    }
    return null;
  }
  if (picked == null || !context.mounted) return null;
  final bytes = await picked.readAsBytes();
  if (!context.mounted) return null;
  return Navigator.of(context).push<Uint8List>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PhotoCropPage(bytes: bytes),
  ));
}

// ---------------- Crop maths (pure, tested) ----------------

/// Starting view: the picture fills the square and is centred.
Matrix4 initialCropTransform(Size image, double viewport) {
  final k = viewport / image.shortestSide;
  return Matrix4.identity()
    ..translateByDouble(
      -(image.width * k - viewport) / 2,
      -(image.height * k - viewport) / 2,
      0,
      1,
    );
}

/// The square of the picture (in its own pixels) that is visible in the
/// viewport, given the viewer's transform. [scale] is how much the picture
/// was shrunk to lay it out (viewport / short side). Always square and
/// always inside the picture.
Rect cropRectFor(Matrix4 transform, double viewport, double scale, Size image) {
  final inv = Matrix4.inverted(transform);
  final a = MatrixUtils.transformPoint(inv, Offset.zero);
  final b = MatrixUtils.transformPoint(inv, Offset(viewport, viewport));
  final side = ((b.dx - a.dx).abs() / scale)
      .clamp(1.0, image.shortestSide)
      .toDouble();
  final left = (math.min(a.dx, b.dx) / scale)
      .clamp(0.0, image.width - side)
      .toDouble();
  final top = (math.min(a.dy, b.dy) / scale)
      .clamp(0.0, image.height - side)
      .toDouble();
  return Rect.fromLTWH(left, top, side, side);
}

/// RGBA pixels to JPEG. JPEG keeps no location or camera details.
Uint8List encodeJpegRgba(Uint8List rgba, int width, int height,
    {int quality = 85}) {
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return img.encodeJpg(image, quality: quality);
}

Uint8List _encode(({Uint8List rgba, int size}) job) =>
    encodeJpegRgba(job.rgba, job.size, job.size);

/// Draws [crop] of [source] into a [photoPixels] square and encodes it.
Future<Uint8List> renderSquareJpeg(ui.Image source, Rect crop) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    source,
    crop,
    const Rect.fromLTWH(0, 0, photoPixels + 0.0, photoPixels + 0.0),
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final small = await picture.toImage(photoPixels, photoPixels);
  picture.dispose();
  final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
  small.dispose();
  // Encoding runs off the UI thread so the screen stays smooth.
  return compute(_encode, (rgba: data!.buffer.asUint8List(), size: photoPixels));
}

// ---------------- Crop screen ----------------

class PhotoCropPage extends StatefulWidget {
  final Uint8List bytes;
  const PhotoCropPage({super.key, required this.bytes});

  @override
  State<PhotoCropPage> createState() => _PhotoCropPageState();
}

class _PhotoCropPageState extends State<PhotoCropPage> {
  ui.Image? _image;
  TransformationController? _tc;
  double? _viewport;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (e) {
      debugPrint('decode failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _tc?.dispose();
    _image?.dispose();
    super.dispose();
  }

  Size get _imageSize =>
      Size(_image!.width.toDouble(), _image!.height.toDouble());

  TransformationController _controllerFor(double viewport) {
    if (_tc == null || _viewport != viewport) {
      final old = _tc;
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
      _viewport = viewport;
      _tc = TransformationController(initialCropTransform(_imageSize, viewport));
    }
    return _tc!;
  }

  Future<void> _use() async {
    final image = _image, tc = _tc, viewport = _viewport;
    if (image == null || tc == null || viewport == null) return;
    setState(() => _saving = true);
    final k = viewport / _imageSize.shortestSide;
    final crop = cropRectFor(tc.value, viewport, k, _imageSize);
    final jpeg = await renderSquareJpeg(image, crop);
    if (mounted) Navigator.of(context).pop(jpeg);
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final image = _image;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: white,
        title: const Text('Move and zoom'),
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                if (_failed) {
                  return const Center(
                    child: Text("Couldn't open that picture",
                        style: TextStyle(color: white)),
                  );
                }
                if (image == null) {
                  return const Center(
                      child: CircularProgressIndicator(color: white));
                }
                final viewport =
                    math.min(box.maxWidth - 32, box.maxHeight - 32).clamp(120.0, 480.0).toDouble();
                final k = viewport / _imageSize.shortestSide;
                return Center(
                  child: SizedBox.square(
                    dimension: viewport,
                    child: Stack(
                      children: [
                        ClipRect(
                          child: InteractiveViewer(
                            transformationController: _controllerFor(viewport),
                            constrained: false,
                            minScale: 1,
                            maxScale: 5,
                            boundaryMargin: EdgeInsets.zero,
                            child: SizedBox(
                              width: _imageSize.width * k,
                              height: _imageSize.height * k,
                              child: RawImage(image: image, fit: BoxFit.fill),
                            ),
                          ),
                        ),
                        const IgnorePointer(
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: _CircleMask(),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
            const Text('Pinch to zoom, drag to move',
                style: TextStyle(color: Colors.white70)),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: image == null || _saving ? null : _use,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: _saving
                          ? const SizedBox.square(
                              key: ValueKey('saving'),
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Use photo', key: ValueKey('use')),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Darkens the corners so the circle that becomes the photo stands out.
class _CircleMask extends CustomPainter {
  const _CircleMask();

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final circle = Path()..addOval(r.deflate(1));
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(r)
      ..addPath(circle, Offset.zero);
    canvas.drawPath(shade, Paint()..color = Colors.black.withValues(alpha: 0.55));
    canvas.drawPath(
      circle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_CircleMask oldDelegate) => false;
}
