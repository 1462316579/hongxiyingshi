import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/utils/sniff_webview.dart';

void main() {
  test('accepts clean absolute HTTP(S) playback URLs', () {
    expect(
      isValidPlayUrl(
        'http://111.170.141.203:9090/nby/m3u8/getM3u8?name=jx.91by.top&time=1796766552040&url=NBY-a2481b9bb134ca5e667420fd832b450d.m3u8',
      ),
      isTrue,
    );
    expect(isValidPlayUrl('https://cdn.example.com/signed'), isTrue);
  });

  test('rejects HTML-error payloads and dirty URLs', () {
    const bad =
        'http://111.170.141.203:9090/nby/m3u8/<pre>.(http://111.170.141.203:9090/nby/m3u8/getM3u8?name=jx.91by.top&time=1796766552040&url=NBY-a2481b9bb134ca5e667420fd832b450d.m3u8)';
    expect(isValidPlayUrl(bad), isFalse);
    expect(isValidPlayUrl('http://example.com/<pre>x</pre>'), isFalse);
    expect(isValidPlayUrl('http://example.com/a b.m3u8'), isFalse);
    expect(isValidPlayUrl('http://example.com/a\nb.m3u8'), isFalse);
    expect(isValidPlayUrl('http://example.com/%'), isFalse);
    expect(isValidPlayUrl('http://example.com/%zz'), isFalse);
    expect(isValidPlayUrl('http://example.com/%3'), isFalse);
    expect(isValidPlayUrl('http://example.com/%25'), isTrue);
  });

  test('rejects empty, relative, malformed, and non-HTTP URLs', () {
    expect(isValidPlayUrl(null), isFalse);
    expect(isValidPlayUrl(''), isFalse);
    expect(isValidPlayUrl('m3u8'), isFalse);
    expect(isValidPlayUrl('/a.m3u8'), isFalse);
    expect(isValidPlayUrl('javascript:alert(1)'), isFalse);
    expect(isValidPlayUrl('http://'), isFalse);
  });
}
