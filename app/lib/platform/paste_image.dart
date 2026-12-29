import 'dart:typed_data';
import 'dart:ui' as ui;

export 'paste_image_io.dart' if (dart.library.js_interop) 'paste_image_web.dart';

/// [bytes] as an image a model can take (D94): a PNG, JPEG or GIF as it is,
/// and any other image Flutter can decode, such as the BMP the Windows
/// clipboard gives, as a PNG. Null when [bytes] is not an image.
Future<(String, Uint8List)?> pastedImage(Uint8List bytes, String name) async {
  bool starts(List<int> magic) =>
      bytes.length >= magic.length && Iterable.generate(magic.length).every((i) => bytes[i] == magic[i]);
  final ext = starts([0x89, 0x50, 0x4e, 0x47])
      ? 'png'
      : starts([0xff, 0xd8, 0xff])
      ? 'jpg'
      : starts([0x47, 0x49, 0x46, 0x38])
      ? 'gif'
      : null;
  if (ext != null) return ('$name.$ext', bytes);
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    return png == null ? null : ('$name.png', png.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

/// A name for an image pasted now: `Pasted image 14.05.09`, with `-2`, `-3`
/// … after the first when one paste holds several.
String pastedImageName(DateTime now, [int index = 0]) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'Pasted image ${two(now.hour)}.${two(now.minute)}.${two(now.second)}${index == 0 ? '' : '-${index + 1}'}';
}
