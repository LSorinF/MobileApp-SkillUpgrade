import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:namer_app/main.dart';

Future<void> handleBackgroundMessage(RemoteMessage message) async {
  print('Title: ${message.notification?.title}');
  print('Body: ${message.notification?.body}');
  print('Payload: ${message.data}');
}

class FirebaseApi {
  final _firebaseMessaging = FirebaseMessaging.instance;

  void handleMessage(RemoteMessage? message) {
  if (message == null) return;

  navigatorKey.currentState?.pushNamed(
    '/notification_screen',
    arguments: message, // You can pass the message data to the new page
  );
}

Future<void> initPushNotifications() async {
  FirebaseMessaging.instance.getInitialMessage().then(handleMessage);
  FirebaseMessaging.onMessageOpenedApp.listen(handleMessage);
  FirebaseMessaging.onBackgroundMessage(handleBackgroundMessage);
}

  Future<void> initNotifications() async {
    await _firebaseMessaging.requestPermission();
    final fMCToken = await _firebaseMessaging.getToken();
    print('Token: $fMCToken');
    initPushNotifications();
  }
}