import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:reel_counter/photo.dart';
import 'package:reel_counter/photo_editor.dart';

Uint8List fakeJpeg(int seed) =>
    img.encodeJpg(img.Image(width: 8, height: 8)..clear(img.ColorRgb8(seed, 0, 0)));

void main() {
  group('letter fallback', () {
    test('uses the first letter, upper case', () {
      expect(photoInitial('alice'), 'A');
      expect(photoInitial('_bob'), 'B');
      expect(photoInitial('42x'), '4');
      expect(photoInitial(''), '?');
    });

    test('colour is stable per name', () {
      expect(photoColor('alice'), photoColor('alice'));
      final colours = {for (final n in ['a', 'bb', 'ccc', 'dddd', 'eeeee', 'zz']) photoColor(n)};
      expect(colours.length, greaterThan(1));
    });
  });

  group('PhotoCache', () {
    late Directory dir;
    late List<int> fetched;
    late PhotoCache cache;
    Uint8List? Function(int) answer = (id) => fakeJpeg(id);

    setUp(() {
      dir = Directory.systemTemp.createTempSync('photos');
      fetched = [];
      answer = (id) => fakeJpeg(id);
      cache = PhotoCache(
        directory: () async => dir,
        fetch: (id) async {
          fetched.add(id);
          await Future<void>.microtask(() {}); // answer later, like a network call
          return answer(id);
        },
      );
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('downloads once, then serves from disk', () async {
      final a = await cache.file(7, 100);
      final b = await cache.file(7, 100);
      expect(a, isNotNull);
      expect(a!.path, b!.path);
      expect(fetched, [7]);
      expect(a.readAsBytesSync(), fakeJpeg(7));
    });

    test('asking twice at the same time downloads once', () async {
      await Future.wait([cache.file(3, 1), cache.file(3, 1), cache.file(3, 1)]);
      expect(fetched, [3]);
    });

    test('a new version replaces the old file', () async {
      final old = await cache.file(5, 1);
      final fresh = await cache.file(5, 2);
      expect(fresh, isNotNull);
      expect(old!.existsSync(), isFalse);
      expect(fetched, [5, 5]);
    });

    test('is known synchronously once loaded', () async {
      expect(cache.cached(9, 4), isNull);
      await cache.file(9, 4);
      expect(cache.cached(9, 4), isNotNull);
      expect(cache.cached(9, 5), isNull); // a different version is not the same photo
    });

    test('no photo on the server gives null and nothing on disk', () async {
      answer = (_) => null;
      expect(await cache.file(4, 1), isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('put stores your own upload without downloading it', () async {
      await cache.put(1, 10, fakeJpeg(1));
      expect((await cache.file(1, 10))!.readAsBytesSync(), fakeJpeg(1));
      expect(fetched, isEmpty);
    });

    test('clear removes everything (used on log out)', () async {
      await cache.file(2, 1);
      await cache.clear();
      expect(cache.cached(2, 1), isNull);
      expect(dir.existsSync() ? dir.listSync() : [], isEmpty);
    });
  });

  group('ProfilePhoto', () {
    testWidgets('shows the first letter when there is no photo', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Center(child: ProfilePhoto(userId: 1, version: null, name: 'maya')),
      ));
      expect(find.text('M'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('shows a cached photo straight away', (tester) async {
      final dir = Directory.systemTemp.createTempSync('photos');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cache = PhotoCache(directory: () async => dir, fetch: (_) async => null);
      await tester.runAsync(() => cache.put(1, 3, fakeJpeg(1)));
      PhotoCache.instance = cache;

      await tester.pumpWidget(const MaterialApp(
        home: Center(child: ProfilePhoto(userId: 1, version: 3, name: 'maya')),
      ));
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('a just-picked photo shows before it is uploaded', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: ProfilePhoto(userId: 1, version: null, name: 'maya', preview: fakeJpeg(9)),
        ),
      ));
      expect(find.byType(Image), findsOneWidget);
    });
  });

  group('cropping', () {
    const viewport = 300.0;
    const imageSize = Size(1200, 800); // landscape
    // The picture is laid out so its short side fills the square: 800 -> 300.
    const k = viewport / 800;

    test('the starting view is the centre square', () {
      final start = initialCropTransform(imageSize, viewport);
      final r = cropRectFor(start, viewport, k, imageSize);
      expect(r.left, closeTo(200, 0.01));
      expect(r.top, closeTo(0, 0.01));
      expect(r.width, closeTo(800, 0.01));
      expect(r.height, closeTo(800, 0.01));
    });

    test('zooming in picks a smaller square', () {
      final m = initialCropTransform(imageSize, viewport)
        ..scaleByDouble(2.0, 2.0, 1.0, 1.0);
      final r = cropRectFor(m, viewport, k, imageSize);
      expect(r.width, closeTo(400, 0.01));
      expect(r.height, closeTo(400, 0.01));
    });

    test('never reaches outside the picture', () {
      final m = Matrix4.identity()..translateByDouble(500.0, 500.0, 0.0, 1.0);
      final r = cropRectFor(m, viewport, k, imageSize);
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(imageSize.width));
      expect(r.bottom, lessThanOrEqualTo(imageSize.height));
      expect(r.width, closeTo(r.height, 0.01)); // still square
    });

    test('pixels become a small JPEG', () {
      final rgba = Uint8List(256 * 256 * 4)..fillRange(0, 256 * 256 * 4, 200);
      final jpeg = encodeJpegRgba(rgba, 256, 256);
      expect(jpeg.length, lessThan(30000));
      final back = img.decodeJpg(jpeg)!;
      expect(back.width, 256);
      expect(back.height, 256);
    });
  });
}
