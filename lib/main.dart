
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb) {
  const accessToken = String.fromEnvironment('ACCESS_TOKEN');
  mapbox.MapboxOptions.setAccessToken(accessToken);
}
  runApp(const AventMapApp());
}

class AventMapApp extends StatelessWidget {
  const AventMapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Avent Map',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101820),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00C9A7),
          brightness: Brightness.dark,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;
  bool isLocating = false;
  bool isSearching = false;
  bool isRouting = false;
 bool isSatellite = false;
 
 final FlutterTts flutterTts = FlutterTts();
 final AudioPlayer audioPlayer = AudioPlayer();
  bool isVoiceEnabled = true;
  String? lastSpokenInstruction;
  final MapController mapController = MapController();
  final TextEditingController searchController = TextEditingController();

  static const LatLng initialLocation = LatLng(35.6892, 51.3890);

  LatLng? currentLocation;
  LatLng? destination;

  List<Map<String, dynamic>> searchResults = [];
  List<LatLng> routePoints = [];
  List<Map<String, dynamic>> routeInstructions = [];

  String? routeSummary;
Future<void> speakInstruction(String text) async {
  if (!isVoiceEnabled) return;
  if (text.trim().isEmpty) return;
  if (text == lastSpokenInstruction) return;
  lastSpokenInstruction = text;

  try {
    final response = await http.post(
      Uri.parse('https://silent-sun-deb6.tslt6768.workers.dev/tts'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'text': text,
        'voice_id': 'Max',
        'language': 'fa',
        'emotion': 'neutral',
        'format': 'wav',
        'speed': 1,
      }),
    ).timeout(const Duration(seconds: 120));

    if (response.statusCode != 200) {
      throw Exception('خطا در ساخت صدای راهنما');
    }

    final data = jsonDecode(response.body);
    final audioUrl = data['audio_url'];
    if (audioUrl == null) {
      throw Exception('آدرس فایل صوتی دریافت نشد');
    }

    await audioPlayer.stop();
    await audioPlayer.play(
      UrlSource(
        Uri.parse('https://silent-sun-deb6.tslt6768.workers.dev/audio')
            .replace(queryParameters: {'url': audioUrl.toString()})
            .toString(),
      ),
    );
  } catch (e) {
    lastSpokenInstruction = null;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('خطای صدای Max: $e')),
    );
  }
}

  Future<void> playMaxSample() async {
  await audioPlayer.play(AssetSource('audio/max-fa.wav'));
}

String translateInstruction(String instruction) {
  const exitNumbers = {
    '1': 'اول',
    '2': 'دوم',
    '3': 'سوم',
    '4': 'چهارم',
    '5': 'پنجم',
    '6': 'ششم',
    '7': 'هفتم',
    '8': 'هشتم',
    '9': 'نهم',
    '10': 'دهم',
  };

  String translated = instruction;

  translated = translated.replaceAllMapped(
    RegExp(
      r'Enter (.+?) and take the (\d+)(?:st|nd|rd|th) exit\.?',
      caseSensitive: false,
    ),
    (match) {
      final number = exitNumbers[match[2]] ?? match[2]!;
      return 'وارد میدان ${match[1]} شوید و از خروجی $number خارج شوید';
    },
  );

  return translated
      .replaceAll('Head north', 'به سمت شمال حرکت کنید')
      .replaceAll('Head south', 'به سمت جنوب حرکت کنید')
      .replaceAll('Head east', 'به سمت شرق حرکت کنید')
      .replaceAll('Head west', 'به سمت غرب حرکت کنید')
      .replaceAll('Turn sharp right', 'به شدت به راست بپیچید')
      .replaceAll('Turn sharp left', 'به شدت به چپ بپیچید')
      .replaceAll('Turn slight right', 'کمی به راست بپیچید')
      .replaceAll('Turn slight left', 'کمی به چپ بپیچید')
      .replaceAll('Turn right', 'به راست بپیچید')
      .replaceAll('Turn left', 'به چپ بپیچید')
      .replaceAll('Keep right', 'در سمت راست بمانید')
      .replaceAll('Keep left', 'در سمت چپ بمانید')
      .replaceAll('Continue straight', 'مستقیم ادامه دهید')
      .replaceAll('Continue', 'به مسیر ادامه دهید')
      .replaceAll('Make a U-turn', 'دور بزنید')
      .replaceAll('U-turn', 'دور بزنید')
      .replaceAll(
        'You have arrived at your destination',
        'به مقصد رسیدید',
      )
      .replaceAll('You have arrived', 'به مقصد رسیدید')
      .replaceAll('Take the exit', 'از خروجی خارج شوید')
      .replaceAll('Merge', 'وارد مسیر شوید')
      .replaceAll('Roundabout', 'میدان')
      .replaceAll(' onto ', ' به مسیر ')
      .replaceAll(' toward ', ' به سمت ')
      .replaceAll(' on ', ' در مسیر ');
}

  Future<void> searchPlaces(String value) async {
    final query = value.trim();

    if (query.isEmpty) {
      setState(() {
        searchResults = [];
        isSearching = false;
      });
      return;
    }

    setState(() {
      isSearching = true;
      searchResults = [];
    });

    try {
      final uri = Uri.https(
        'photon.komoot.io',
        '/api/',
        {'q': query, 'limit': '8'},
      );

      final response = await http.get(
        uri,
        headers: {
          'User-Agent': 'AventMap/1.0',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('خطا در دریافت نتایج جست‌وجو');
      }

      final data = jsonDecode(
        utf8.decode(response.bodyBytes),
      ) as Map<String, dynamic>;

      final features = data['features'] as List<dynamic>? ?? [];
      final results = features
          .whereType<Map<String, dynamic>>()
          .toList();

      if (!mounted) return;

      setState(() {
        searchResults = results;
        isSearching = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSearching = false;
        searchResults = [];
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'جست‌وجو ناموفق بود. اتصال اینترنت را بررسی کنید.',
            textAlign: TextAlign.right,
          ),
        ),
      );
    }
  }

  String getPlaceName(Map<String, dynamic> properties) {
    final name = properties['name']?.toString() ?? 'مکان بدون نام';

    final parts = [
      properties['city'],
      properties['state'],
      properties['country'],
    ]
        .where((item) => item != null && item.toString().isNotEmpty)
        .map((item) => item.toString())
        .toSet()
        .toList();

    if (parts.isEmpty) return name;

    return '$name - ${parts.join('، ')}';
  }

  void selectPlace(Map<String, dynamic> feature) {
    final geometry = feature['geometry'];
    final coordinates = geometry?['coordinates'];

    if (coordinates == null || coordinates.length < 2) return;

    final longitude = (coordinates[0] as num).toDouble();
    final latitude = (coordinates[1] as num).toDouble();

    final location = LatLng(latitude, longitude);

    setState(() {
      destination = location;
      searchResults = [];
      routePoints = [];
      routeSummary = null;
      searchController.text =
          feature['properties']?['name']?.toString() ?? '';
    });

    mapController.move(location, 16);
    FocusScope.of(context).unfocus();
  }

  Future<LatLng> getDeviceLocation() async {
    final serviceEnabled =
        await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      throw Exception('لطفاً GPS گوشی را روشن کنید.');
    }

    LocationPermission permission =
        await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw Exception('اجازه دسترسی به موقعیت داده نشد.');
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('دسترسی GPS را از تنظیمات برنامه فعال کنید.');
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );

    return LatLng(position.latitude, position.longitude);
  }

  Future<void> goToMyLocation() async {
    if (isLocating) return;

    setState(() {
      isLocating = true;
    });

    try {
      final location = await getDeviceLocation();

      if (!mounted) return;

      setState(() {
        currentLocation = location;
      });

      mapController.move(location, 16);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
            textAlign: TextAlign.right,
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLocating = false;
        });
      }
    }
  }

  String formatDuration(double seconds) {
    final totalMinutes = (seconds / 60).round();

    if (totalMinutes < 60) {
      return '$totalMinutes دقیقه';
    }

    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;

    if (minutes == 0) return '$hours ساعت';

    return '$hours ساعت و $minutes دقیقه';
  }

  Future<void> buildRoute() async {
    if (destination == null || isRouting) return;
    lastSpokenInstruction = null;

    setState(() {
      isRouting = true;
      routeSummary = null;
      routePoints = [];
    });

    try {
      LatLng start;

      if (currentLocation == null) {
        start = await getDeviceLocation();

        if (!mounted) return;

        setState(() {
          currentLocation = start;
        });
      } else {
        start = currentLocation!;
      }

      final end = destination!;

      final requestData = {
        'locations': [
          {'lat': start.latitude, 'lon': start.longitude},
          {'lat': end.latitude, 'lon': end.longitude},
        ],
        'costing': 'auto',
        'units': 'kilometers',
        'format': 'osrm',
       'shape_format': 'geojson',
    'banner_instructions': true,
'voice_instructions': true, 
 };

      final uri = Uri.https(
        'valhalla1.openstreetmap.de',
        '/route',
        {'json': jsonEncode(requestData)},
      );

      final response = await http.get(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 35));

      if (response.statusCode != 200) {
        throw Exception('سرور مسیریابی پاسخ مناسبی نداد.');
      }

      final data = jsonDecode(
        utf8.decode(response.bodyBytes),
      ) as Map<String, dynamic>;

      final routes = data['routes'] as List<dynamic>? ?? [];

      if (routes.isEmpty) {
        throw Exception('مسیر مناسبی پیدا نشد.');
      }

      final route = routes.first as Map<String, dynamic>;
    final legs = route['legs'] as List<dynamic>? ?? [];
final List<Map<String, dynamic>> instructions = [];

for (final leg in legs) {
  final legData = leg as Map<String, dynamic>;
  final steps = legData['steps'] as List<dynamic>? ?? [];

  for (final step in steps) {
    final stepData = step as Map<String, dynamic>;
    final banners =
        stepData['bannerInstructions'] as List<dynamic>? ?? [];

    if (banners.isNotEmpty) {
      final banner = banners.first as Map<String, dynamic>;
      final primary =
          banner['primary'] as Map<String, dynamic>?;

      final instruction = primary?['text']?.toString();

      if (instruction != null && instruction.trim().isNotEmpty) {
        instructions.add({
          'instruction': translateInstruction(instruction),
        });
      }
    }
  }
}
  final geometry = route['geometry'] as Map<String, dynamic>?;

      if (geometry == null) {
        throw Exception('اطلاعات خط مسیر دریافت نشد.');
      }

      final coordinates =
          geometry['coordinates'] as List<dynamic>? ?? [];

      final decodedPoints = coordinates.map((coordinate) {
        final pair = coordinate as List<dynamic>;

        final longitude = (pair[0] as num).toDouble();
        final latitude = (pair[1] as num).toDouble();

        return LatLng(latitude, longitude);
      }).toList();

      if (decodedPoints.length < 2) {
        throw Exception('نقاط مسیر کافی نیستند.');
      }

      final distance = (route['distance'] as num).toDouble();
      final duration = (route['duration'] as num).toDouble();

      if (!mounted) return;

     setState(() {
  routePoints = decodedPoints;
  routeInstructions = instructions;
  routeSummary =
      '${(distance / 1000).toStringAsFixed(1)} کیلومتر  •  ${formatDuration(duration)}';
  isRouting = false;
});
if (routeInstructions.isNotEmpty) {
  speakInstruction(
    routeInstructions.first['instruction'].toString(),
  );
}
      final bounds = LatLngBounds.fromPoints(decodedPoints);

      mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(45, 180, 45, 210),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isRouting = false;
        routePoints = [];
        routeSummary = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'مسیریابی انجام نشد: ${e.toString().replaceFirst('Exception: ', '')}',
            textAlign: TextAlign.right,
          ),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void toggleMapStyle() {
    setState(() {
      isSatellite = !isSatellite;
    });
  }

  @override
  void dispose() {
    searchController.dispose();
    audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: FlutterMap(
                mapController: mapController,
                options: const MapOptions(
                  initialCenter: initialLocation,
                  initialZoom: 12,
                  minZoom: 3,
                  maxZoom: 18,
                ),
                children: [
                  TileLayer(
                    urlTemplate: isSatellite
                        ? 'https://services.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.ding',
                  
                    panBuffer: 0,
                    ),
              if (isSatellite)
                TileLayer(
                  urlTemplate: 'https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
                  userAgentPackageName: 'com.example.ding',
                ),
              if (isSatellite)
                TileLayer(
                  urlTemplate: 'https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
                  userAgentPackageName: 'com.example.ding',
                ),
                  if (routePoints.isNotEmpty)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: routePoints,
                          strokeWidth: 6,
                          color: const Color(0xFF00C9A7),
                        ),
                      ],
                    ),

                  if (currentLocation != null)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: currentLocation!,
                          radius: 10,
                          color: const Color(0xFF00C9A7),
                          borderColor: Colors.white,
                          borderStrokeWidth: 3,
                        ),
                      ],
                    ),

                  if (destination != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: destination!,
                          width: 50,
                          height: 60,
                          child: const Icon(
                            Icons.location_pin,
                            color: Colors.redAccent,
                            size: 48,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),

            Positioned(
              top: 18,
              left: 20,
              right: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: isSatellite
                            ? 'نمایش نقشه معمولی'
                            : 'نمایش نقشه ماهواره‌ای',
                        onPressed: toggleMapStyle,
                        icon: Icon(
                          isSatellite
                              ? Icons.map_outlined
                              : Icons.satellite_alt,
                          color: const Color(0xFF00C9A7),
                          size: 30,
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        'Avent Map',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF00C9A7),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  TextField(
                    controller: searchController,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    onSubmitted: searchPlaces,
                    onChanged: (value) {
                      if (value.trim().isEmpty) {
                        setState(() {
                          searchResults = [];
                        });
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'کجا می‌خوای بری؟',
                      prefixIcon: IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () {
                          searchPlaces(searchController.text);
                        },
                      ),
                      filled: true,
                      fillColor: const Color(0xFF24343D),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),

                  if (isSearching)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF00C9A7),
                        ),
                      ),
                    ),

                                   if (!isSearching && searchResults.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      constraints: const BoxConstraints(maxHeight: 280),
                      decoration: BoxDecoration(
                        color: const Color(0xFF24343D),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: searchResults.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final feature = searchResults[index];

                          final properties =
                              feature['properties'] as Map<String, dynamic>? ?? {};

                          return Material(
                            color: Colors.transparent,
                            child: ListTile(
                              leading: const Icon(
                                Icons.location_on,
                                color: Color(0xFF00C9A7),
                              ),
                              title: Text(
                                getPlaceName(properties),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 13),
                              ),
                                                           onTap: () {
                                selectPlace(feature);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

            if (routeSummary != null)
              Positioned(
                bottom: 165,
                left: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF17252D),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF00C9A7),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.route,
                        color: Color(0xFF00C9A7),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          routeSummary!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

if (routeInstructions.isNotEmpty)
  Positioned(
    bottom: 235,
    left: 20,
    right: 20,
    child: Container(
      height: 125,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF17252D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF00C9A7),
        ),
      ),
      child: ListView.separated(
        itemCount: routeInstructions.length,
        separatorBuilder: (context, index) =>
            const Divider(color: Colors.white24),
        itemBuilder: (context, index) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                const Icon(
                  Icons.turn_right,
                  color: Color(0xFF00C9A7),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    routeInstructions[index]['instruction']?.toString() ?? '',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  ),

   Positioned(
  bottom: 175,
  left: 20,
  child: FloatingActionButton(
    mini: true,
    backgroundColor: isVoiceEnabled
        ? const Color(0xFF00C9A7)
        : Colors.grey,
    foregroundColor: Colors.black,
    onPressed: () {
      setState(() {
        isVoiceEnabled = !isVoiceEnabled;
      });

      if (isVoiceEnabled && routeInstructions.isNotEmpty) {
        speakInstruction(
          routeInstructions.first['instruction'].toString(),
        );
      }
    },
    child: Icon(
      isVoiceEnabled ? Icons.volume_up : Icons.volume_off,
    ),
  ),
),
 Positioned(
  bottom: 175,
  left: 85,
  child: FloatingActionButton(
    mini: true,
    backgroundColor: const Color(0xFF24343D),
    foregroundColor: Colors.white,
    onPressed: playMaxSample,
    child: const Icon(Icons.play_arrow),
  ),
), 
Positioned(
  bottom: 175,
  right: 20,
  child: FloatingActionButton(
    backgroundColor: const Color(0xFF00C9A7),
    onPressed: destination == null || isRouting
        ? null
        : buildRoute,
    child: isRouting
        ? const CircularProgressIndicator(color: Colors.black)
        : const Icon(Icons.directions, color: Colors.black),
  ),
),    
   Positioned(
              bottom: 105,
              left: 20,
              child: FloatingActionButton(
                backgroundColor: const Color(0xFF00C9A7),
                foregroundColor: Colors.black,
                onPressed: isLocating ? null : goToMyLocation,
                child: isLocating
                    ? const CircularProgressIndicator(
                        color: Colors.black,
                      )
                    : const Icon(Icons.my_location),
              ),
            ),

            Positioned(
              bottom: 85,
              right: 10,
              child: Text(
                isSatellite
                    ? 'Imagery © Esri, Maxar, Earthstar Geographics'
                    : '© OpenStreetMap contributors',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  backgroundColor: Color(0x99000000),
                ),
              ),
            ),

            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFF17252D),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    navItem(Icons.map_outlined, 'نقشه', 0),
                    navItem(Icons.bookmark_outline, 'ذخیره‌ها', 1),
                    navItem(Icons.history, 'تاریخچه', 2),
                    navItem(Icons.person_outline, 'حساب من', 3),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget navItem(IconData icon, String label, int index) {
    final selected = selectedIndex == index;

    return InkWell(
      onTap: () {
        setState(() {
          selectedIndex = index;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: selected
                ? const Color(0xFF00C9A7)
                : Colors.white60,
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: selected
                  ? const Color(0xFF00C9A7)
                  : Colors.white60,
            ),
          ),
        ],
      ),
    );
  }
}
