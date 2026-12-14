import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/background_access.dart';

void main() {
  test(
    'explicit scope only, no free text, late response ignored after revocation',
    () async {
      final access = BackgroundAccess();
      final calls = <Map<String, String>>[];
      final pending = Completer<Map<String, dynamic>>();
      Future<Map<String, dynamic>> post(
        String path,
        Map<String, String> input,
      ) async {
        calls.add(input);
        if (path.endsWith('grant')) return {'grant': 'example'};
        if (path.endsWith('revoke')) return {};
        return pending.future;
      }

      expect(await access.decide('a', Evidence.sameName), isNull);
      expect(calls, isEmpty);
      await access.allow('a', post);
      expect(await access.decide('b', Evidence.sameName), isNull);
      final result = access.decide('a', Evidence.sameName);
      await access.revoke();
      pending.complete({'evidence': 'sameName', 'action': 'observe'});
      expect(await result, isNull);
      expect(await access.decide('a', Evidence.duplicate), isNull);
      expect(calls, [
        {'condition': 'photoImport'},
        {'grant': 'example', 'evidence': 'sameName'},
        {'grant': 'example'},
      ]);
    },
  );
}
