// Runs integration tests in a browser: `flutter drive -d chrome
// --driver=test_driver/integration_test.dart --target=integration_test/<test>.dart`.
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
