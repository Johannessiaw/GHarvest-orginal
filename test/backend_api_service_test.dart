import 'package:flutter_test/flutter_test.dart';
import 'package:gharvest/services/backend_api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('migrates the existing client id to the generic preference key', () async {
    SharedPreferences.setMockInitialValues({
      'gharvest_ai_client_id': 'existing-client',
    });
    final api = GHarvestBackendApi(
      client: MockClient((request) async {
        expect(request.headers['X-Client-ID'], 'existing-client');
        return http.Response('{"listings":[]}', 200);
      }),
    );

    await api.listListings();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('gharvest_client_id'), 'existing-client');
    expect(preferences.containsKey('gharvest_ai_client_id'), isFalse);
    api.dispose();
  });
}
