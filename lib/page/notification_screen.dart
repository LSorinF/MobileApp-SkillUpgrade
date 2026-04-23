import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart'; // 1. Added this import!

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key});

  static const route = '/notification-screen';

  @override
  Widget build(BuildContext context) {
    // 2. Explicitly cast the arguments as a RemoteMessage
    final message = ModalRoute.of(context)!.settings.arguments as RemoteMessage?;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Push Notifications'), // (Fixed a tiny typo in 'Notifications' here)
      ),
      // 3. Removed 'const' from Center and Column
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 4. Added safe null checks just in case the message is empty
            Text(message?.notification?.title ?? "No Title"),
            Text(message?.notification?.body ?? "No Body"),
            Text(message?.data.toString() ?? "No Data"),
          ],
        ),
      ),
    );
  }
}