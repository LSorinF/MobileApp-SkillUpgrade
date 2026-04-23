import 'package:flutter/material.dart';
import 'package:namer_app/api/firebase_api.dart'; // Make sure this path matches your project
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart'; 
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'firebase_options.dart';
import 'page/notification_screen.dart'; // Make sure this path matches your project
import 'package:geolocator/geolocator.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'dart:io';

final navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  ); 

  await FirebaseApi().initNotifications();
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Skills App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      navigatorKey: navigatorKey,
      home: AuthGate(), 
      routes: {
        '/notification-screen': (context) => const NotificationScreen(),
      },
    );
  }
}

// --- 1. AUTH GATE ---
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const AuthPage(); // User is not signed in
        }
        return const MyHomePage(); // User is signed in
      },
    );
  }
}

// --- 2. LOGIN / REGISTER PAGE ---
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool isLogin = true;
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  Future<void> authenticate() async {
    try {
      if (isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: emailController.text.trim(),
          password: passwordController.text.trim(),
        );
      } else {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: emailController.text.trim(),
          password: passwordController.text.trim(),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return; 

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Authentication failed')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isLogin ? 'Login' : 'Register')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: emailController,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: passwordController,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: authenticate,
              child: Text(isLogin ? 'Login' : 'Register'),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  isLogin = !isLogin;
                });
              },
              child: Text(isLogin 
                  ? 'Need an account? Register' 
                  : 'Already have an account? Login'),
            )
          ],
        ),
      ),
    );
  }
}

// --- 3. MENU DRAWER ---
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        return Drawer(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              UserAccountsDrawerHeader(
                accountName: Text(user?.displayName ?? 'No Name Set'),
                accountEmail: Text(user?.email ?? 'Unknown User'),
                currentAccountPicture: CircleAvatar(
                  backgroundColor: Colors.white,
                  backgroundImage: user?.photoURL != null && user!.photoURL!.isNotEmpty
                      ? NetworkImage(user.photoURL!)
                      : null,
                  child: user?.photoURL == null || user!.photoURL!.isEmpty
                      ? Icon(Icons.person, color: Theme.of(context).primaryColor, size: 40)
                      : null,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Edit Profile'),
                onTap: () {
                  Navigator.pop(context); // Close drawer
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const EditProfilePage()),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Logout'),
                onTap: () async {
                  Navigator.pop(context); // Close drawer
                  await FirebaseAuth.instance.signOut(); // Log out
                },
              ),
            ],
          ),
        );
      }
    );
  }
}

class MyHomePage extends StatelessWidget {
  const MyHomePage({super.key});

  // --- NEW: The System Verification Function ---
  Future<void> _checkRequirementsAndOpenMap(BuildContext context) async {
    // 1. Check Internet Connection
    final connectivityResult = await Connectivity().checkConnectivity();
    
    // Check 1: Is the widget still on screen after checking the internet?
    if (!context.mounted) return; 

    if (connectivityResult.contains(ConnectivityResult.none)) {
      _showErrorDialog(context, 'No Internet', 'Please connect to Wi-Fi or Cellular to view the map.');
      return; 
    }

    // 2. Check if GPS is physically turned on
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    
    // Check 2: Is the widget still on screen after checking the GPS hardware?
    if (!context.mounted) return; 

    if (!serviceEnabled) {
      _showErrorDialog(context, 'GPS Disabled', 'Please turn on your location services in your phone settings.');
      return; 
    }

    // 3. Check Permissions
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      
      // Check 3: Is the widget still on screen after the user clicked "Allow/Deny" on the popup?
      if (!context.mounted) return; 

      if (permission == LocationPermission.denied) {
        _showErrorDialog(context, 'Permission Denied', 'The map requires location permissions to work.');
        return;
      }
    }
    
    // Check 4: Final safety check before the last dialog
    if (!context.mounted) return; 

    if (permission == LocationPermission.deniedForever) {
      _showErrorDialog(context, 'Permission Permanently Denied', 'Please enable location permissions in your Android App Settings.');
      return;
    }

    // 4. Open the map! (We already had this one guarded)
    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const MapScreen()),
      );
    }
  }

  // A simple helper function to show warning popups
  void _showErrorDialog(BuildContext context, String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title, style: const TextStyle(color: Colors.red)),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Character Menu'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      drawer: const AppDrawer(), 
      body: Center(
        child: ElevatedButton.icon(
          icon: const Icon(Icons.map),
          label: const Text('Skill Upgrade (Open Map)'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            textStyle: const TextStyle(fontSize: 18),
          ),
          onPressed: () {
            // Call our new checking function instead of navigating directly!
            _checkRequirementsAndOpenMap(context);
          },
        ),
      ),
    );
  }
}

// --- 5. EDIT PROFILE PAGE ---
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _nameController = TextEditingController();
  final _photoUrlController = TextEditingController(); 
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      if (user.displayName != null) {
        _nameController.text = user.displayName!;
      }
      if (user.photoURL != null) {
        _photoUrlController.text = user.photoURL!;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _photoUrlController.dispose();
    super.dispose();
  }

  Future<void> _updateProfile() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      await user.updateDisplayName(_nameController.text.trim());

      final photoUrl = _photoUrlController.text.trim();
      if (photoUrl.isNotEmpty) {
        await user.updatePhotoURL(photoUrl);
      }

      await user.reload();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully!')),
      );
      Navigator.pop(context);

    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update profile: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentPreviewUrl = _photoUrlController.text;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            CircleAvatar(
              radius: 50,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              backgroundImage: currentPreviewUrl.isNotEmpty
                  ? NetworkImage(currentPreviewUrl)
                  : null,
              child: currentPreviewUrl.isEmpty
                  ? Icon(Icons.person, size: 40, color: Theme.of(context).colorScheme.primary)
                  : null,
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Display Name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _photoUrlController,
              decoration: const InputDecoration(
                labelText: 'Profile Picture URL (Web Link)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.link),
                hintText: 'https://example.com/my-picture.jpg',
              ),
              onChanged: (value) => setState(() {}), 
            ),
            const SizedBox(height: 24),
            _isLoading
                ? const CircularProgressIndicator()
                : ElevatedButton(
                    onPressed: _updateProfile,
                    child: const Text('Save Changes'),
                  ),
          ],
        ),
      ),
    );
  }
}

// --- NEW: The Quest Task Data Structure ---
class QuestTask {
  String name;
  bool isCompleted;
  String aiPrompt;
  String skillReward;

  QuestTask({
    required this.name,
    this.isCompleted = false,
    required this.aiPrompt,
    required this.skillReward,
  });
}

// --- MAP SCREEN ---
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final Set<Marker> _markers = {};
  
  // 1. Updated definition to hold a List of QuestTasks
  final Map<String, List<QuestTask>> _markerChecklists = {};

  LatLng? _currentLocation;

  @override
  void initState() {
    super.initState();
    _getUserLocation();
  }

  Future<void> _getUserLocation() async {
    Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );

    if (mounted) {
      setState(() {
        _currentLocation = LatLng(position.latitude, position.longitude);
      });
    }
  }

  // 2. Moved inside the State class!
  bool _isNearMarker(LatLng userLocation, LatLng markerLocation) {
    double distanceInMeters = Geolocator.distanceBetween(
      userLocation.latitude,
      userLocation.longitude,
      markerLocation.latitude,
      markerLocation.longitude,
    );
    return distanceInMeters <= 50; 
  }

  // --- The AI Evaluation Logic ---
  Future<void> _attemptQuest(QuestTask task, LatLng markerLocation, StateSetter setDialogState) async {
    if (_currentLocation == null) return;
    if (!_isNearMarker(_currentLocation!, markerLocation)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are too far away! Get closer to the location.')),
      );
      return;
    }

    final picker = ImagePicker();
    final XFile? photo = await picker.pickImage(source: ImageSource.gallery); 
    if (photo == null) return; 

    if (!mounted) return;

    showDialog(
      context: context, 
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final model = GenerativeModel(
        model: 'gemini-2.5-flash', 
        apiKey: 'AIzaSyCItoAcUBCC5fX_RnoDFmXBHFUxA-r3yEs', // MAKE SURE YOUR REAL KEY IS HERE!
      );

      final bytes = await File(photo.path).readAsBytes();
      final prompt = TextPart(task.aiPrompt);
      final imageParts = [DataPart('image/jpeg', bytes)];

      String aiAnswer = '';
      int maxRetries = 3;
      
      for (int i = 0; i < maxRetries; i++) {
        try {
          final response = await model.generateContent([
            Content.multi([prompt, ...imageParts])
          ]);
          
          aiAnswer = response.text?.trim().toUpperCase() ?? '';
          break; 
          
        } catch (e) {
          if (e.toString().contains('503') && i < maxRetries - 1) {
            print("Server busy. Retrying... (Attempt ${i + 1})");
            await Future.delayed(const Duration(seconds: 2)); 
          } else {
            // --- FIX: RETHROW THE ACTUAL ERROR ---
            rethrow; 
          }
        }
      }

      print('🤖 GEMINI EXACT ANSWER: $aiAnswer');

      if (mounted) Navigator.pop(context); 

      if (aiAnswer.contains('YES')) {
        setDialogState(() => task.isCompleted = true);
        setState(() {}); 

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Quest Complete! Earned: ${task.skillReward}'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Quest Failed. AI did not recognize the correct action. Try again!'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      // --- SHOW THE RAW ERROR TO THE USER ---
      if (mounted) {
        Navigator.pop(context); 
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()), 
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5), 
          ),
        );
      }
      print("REAL AI ERROR: $e"); // Print to VS Code console
    }
  }

 void _onMapTapped(LatLng position) {
    final String markerIdVal = 'marker_${DateTime.now().millisecondsSinceEpoch}';
    final MarkerId markerId = MarkerId(markerIdVal);

    // --- NEW: Horticulture Specific Quests ---
    _markerChecklists[markerIdVal] = [
      QuestTask(
        name: 'Touch Grass', 
        aiPrompt: 'Look closely at this image. Is common green grass OR wheat prominently featured and clearly visible as a major element in this photo? Answer strictly YES or NO.',
        skillReward: '+10 Horticulture',
      ),
    ];

    final Marker newMarker = Marker(
      markerId: markerId,
      position: position,
      infoWindow: const InfoWindow(title: 'Botany Quest'), // Updated the title!
      onTap: () {
        _showChecklistDialog(markerIdVal);
      },
    );

    setState(() {
      _markers.add(newMarker);
    });
  }

  void _showChecklistDialog(String markerId) {
    // Grab the list of QuestTasks
    final List<QuestTask> tasks = _markerChecklists[markerId] ?? [];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Location Tasks'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: tasks.length,
                  itemBuilder: (context, index) {
                    final QuestTask task = tasks[index];

                    // 4. Upgraded UI to use a Camera button instead of a simple checkbox
                    return ListTile(
                      leading: Icon(
                        task.isCompleted ? Icons.check_circle : Icons.camera_alt,
                        color: task.isCompleted ? Colors.green : Colors.blue,
                      ),
                      title: Text(
                        task.name,
                        style: TextStyle(
                          decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Text(task.skillReward, style: const TextStyle(color: Colors.amber)),
                      onTap: task.isCompleted 
                        ? null // Do nothing if already completed
                        : () {
                            // Find the marker's location to check proximity
                            final marker = _markers.firstWhere((m) => m.markerId.value == markerId);
                            // Trigger the AI check!
                            _attemptQuest(task, marker.position, setDialogState);
                          },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    setState(() {
                      _markers.removeWhere((marker) => marker.markerId.value == markerId);
                      _markerChecklists.remove(markerId);
                    });
                  },
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: const Text('Abandon Quest'), 
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('World Map')),
      body: _currentLocation == null
          ? const Center(child: CircularProgressIndicator())
          : GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _currentLocation!,
                zoom: 16.0, 
              ),
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              markers: _markers,
              onTap: _onMapTapped,
            ),
    );
  }
}