import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacy_pos/core/utils/url_launcher_utils.dart';

void main() {
  group('UrlLauncherUtils Tests', () {
    test('formatWhatsAppNumber يحوّل أرقام مصر إلى كود دولي 20', () {
      expect(
        UrlLauncherUtils.formatWhatsAppNumber('01201395243'),
        '201201395243',
      );
      expect(
        UrlLauncherUtils.formatWhatsAppNumber('01012345678'),
        '201012345678',
      );
      expect(
        UrlLauncherUtils.formatWhatsAppNumber('+201201395243'),
        '201201395243',
      );
      expect(
        UrlLauncherUtils.formatWhatsAppNumber('00201201395243'),
        '201201395243',
      );
    });

    test('buildActivationRequestMessage يبني رسالة منسقة بكود الجهاز', () {
      final msg = UrlLauncherUtils.buildActivationRequestMessage(
        machineId: 'PH-F496-344D-5FA3',
        pharmacyName: 'صيدلية النور',
      );

      expect(msg, contains('م/ عبد الله جميل'));
      expect(msg, contains('PH-F496-344D-5FA3'));
      expect(msg, contains('صيدلية النور'));
    });
  });
}
