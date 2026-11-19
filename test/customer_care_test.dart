import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/support/index.dart';
import 'package:flutter_test/flutter_test.dart';

/// `GET /customer-care` — the contacts behind the floating customer-care
/// button. Pins the link table from the Customer Care API doc and the cubit's
/// share-and-throttle behaviour.
CustomerCareContactModel _contact(String channel, String value) =>
    CustomerCareContactModel.fromJson({
      'id': 1,
      'label': 'Help',
      'channel': channel,
      'value': value,
    });

String? _link(String channel, String value) =>
    _contact(channel, value).launchUri?.toString();

class _FakeSupportService implements SupportService {
  final responses = <Result<List<CustomerCareContactModel>>>[];
  int calls = 0;

  @override
  Future<Result<List<CustomerCareContactModel>>> fetchCustomerCare() async {
    calls++;
    return responses.removeAt(0);
  }

  @override
  Future<Result<List<FaqModel>>> fetchFaqs() async => const Result.success([]);

  @override
  Future<Result<ContactInfoModel>> fetchContact() async =>
      Result.success(ContactInfoModel.fromJson(const {}));
}

void main() {
  group('parsing', () {
    test('reads the documented row', () {
      final c = CustomerCareContactModel.fromJson({
        'id': 1,
        'label': 'Payments helpline',
        'channel': 'phone',
        'value': '+977 9800000000',
        'description': 'Payment and refund questions',
        'availableHours': 'Sun-Fri, 9:00 AM - 6:00 PM',
      });
      expect(c.id, 1);
      expect(c.label, 'Payments helpline');
      expect(c.channel, CustomerCareChannel.phone);
      expect(c.value, '+977 9800000000');
      expect(c.description, 'Payment and refund questions');
      expect(c.availableHours, 'Sun-Fri, 9:00 AM - 6:00 PM');
    });

    test('blank description and hours read as absent', () {
      // The live row sends `"description": ""`.
      final c = CustomerCareContactModel.fromJson({
        'id': 1,
        'label': 'Customer Care',
        'channel': 'phone',
        'value': '9813497334',
        'description': '',
        'availableHours': null,
      });
      expect(c.description, isNull);
      expect(c.availableHours, isNull);
    });

    test('an unknown channel is treated as other, not dropped', () {
      expect(_contact('signal', 'x').channel, CustomerCareChannel.other);
      expect(_contact(' WhatsApp ', '1').channel, CustomerCareChannel.whatsapp);
    });
  });

  group('links (the doc\'s table)', () {
    test('phone keeps digits and +', () {
      expect(_link('phone', '+977 980-000 0000'), 'tel:+9779800000000');
      expect(_link('phone', '9813497334'), 'tel:9813497334');
    });

    test('email is mailto', () {
      expect(
        _link('email', 'help@coursefisher.com'),
        'mailto:help@coursefisher.com',
      );
    });

    test('whatsapp is wa.me with digits only, or the URL as given', () {
      expect(
        _link('whatsapp', '+977 9800000000'),
        'https://wa.me/9779800000000',
      );
      expect(
        _link('whatsapp', 'https://wa.me/message/ABC'),
        'https://wa.me/message/ABC',
      );
    });

    test('viber is a chat link with an encoded +', () {
      expect(
        _link('viber', '+977 9800000000'),
        'viber://chat?number=%2B9779800000000',
      );
    });

    test('messenger and telegram drop the @, or use the URL', () {
      expect(_link('messenger', '@coursefisher'), 'https://m.me/coursefisher');
      expect(_link('telegram', '@coursefisher'), 'https://t.me/coursefisher');
      expect(_link('telegram', 'https://t.me/cf_help'), 'https://t.me/cf_help');
      // Typed without its scheme: a link, not a handle called "t.me/…".
      expect(_link('telegram', 't.me/cf_help'), 'https://t.me/cf_help');
    });

    test('other opens only http(s) links; anything else is plain text', () {
      expect(
        _link('other', 'https://coursefisher.com/help'),
        'https://coursefisher.com/help',
      );
      expect(_link('other', 'Visit our Putalisadak office'), isNull);
      expect(_link('other', 'javascript:alert(1)'), isNull);
      // An unknown channel behaves exactly like other.
      expect(_link('signal', '+977 9800000000'), isNull);
    });

    test('a value with nothing usable opens nothing', () {
      expect(_link('phone', 'call us'), isNull);
      expect(_link('whatsapp', ''), isNull);
    });
  });

  group('CustomerCareCubit', () {
    final row = _contact('phone', '9813497334');

    test('loads once, then serves the cached list while fresh', () async {
      var now = DateTime(2026, 11, 10, 9);
      final service = _FakeSupportService()
        ..responses.addAll([
          Result.success([row]),
          const Result.success([]),
        ]);
      final cubit = CustomerCareCubit(service, clock: () => now);

      await cubit.ensureLoaded();
      await cubit.ensureLoaded();
      expect(service.calls, 1);
      expect(cubit.state.status, CustomerCareStatus.success);
      expect(cubit.state.contacts, [row]);

      // Past the window it re-checks, and an admin's edit lands.
      now = now.add(CustomerCareCubit.freshFor);
      await cubit.ensureLoaded();
      expect(service.calls, 2);
      expect(cubit.state.contacts, isEmpty);
    });

    test('a failed re-check keeps the contacts already shown', () async {
      final service = _FakeSupportService()
        ..responses.addAll([
          Result.success([row]),
          const Result.failure(Failure.network()),
        ]);
      final cubit = CustomerCareCubit(service);

      await cubit.load();
      await cubit.load();
      expect(cubit.state.status, CustomerCareStatus.success);
      expect(cubit.state.contacts, [row]);
      expect(cubit.state.isLoading, isFalse);
    });

    test('a first load that fails is an error the sheet can retry', () async {
      final service = _FakeSupportService()
        ..responses.addAll([
          const Result.failure(Failure.network()),
          Result.success([row]),
        ]);
      final cubit = CustomerCareCubit(service);

      await cubit.ensureLoaded();
      expect(cubit.state.status, CustomerCareStatus.failure);
      await cubit.ensureLoaded();
      expect(cubit.state.status, CustomerCareStatus.success);
    });
  });
}
