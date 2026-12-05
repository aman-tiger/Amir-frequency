"""Static bootstrap contracts; native XCUITest still verifies real startup."""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class StartupContractTest(unittest.TestCase):
    def test_notification_network_cannot_precede_first_flutter_frame(self):
        source = (ROOT / "lib/main.dart").read_text()
        main = source.split("Future<void> main() async {", 1)[1].split(
            "Future<void> _initializeNotifications()", 1,
        )[0]
        before, after = main.split("runApp(MyApp(initialRoute: initialRoute));", 1)
        self.assertNotIn("NotificationService().init()", before)
        self.assertNotIn("getInitialMessage()", before)
        self.assertIn("addPostFrameCallback", after)
        self.assertIn("unawaited(_initializeNotifications())", after)
        optional = source.split("Future<void> _initializeNotifications()", 1)[1].split(
            "String _determineInitialRoute", 1,
        )[0]
        self.assertIn("NotificationService().init()", optional)
        self.assertIn("getInitialMessage()", optional)
        self.assertIn("catch (_)", optional)
        self.assertNotIn("initialMessage.messageId", optional)


if __name__ == "__main__":
    unittest.main()
