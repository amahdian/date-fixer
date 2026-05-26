import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DateFixerApp());
}

class DateFixerApp extends StatelessWidget {
  const DateFixerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Time Lock',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A), // Slate 900
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8), // Sky 400
          secondary: Color(0xFF818CF8), // Indigo 400
          surface: Color(0xFF1E293B), // Slate 800
          background: Color(0xFF0F172A),
          error: Color(0xFFF87171), // Red 400
        ),
        cardTheme: const CardTheme(
          color: Color(0xFF1E293B),
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with SingleTickerProviderStateMixin {
  static const platform = MethodChannel('com.example.date_fixer/time_fixer');

  // App state variables
  bool _isRootAvailable = false;
  bool _hasWriteSecureSettings = false;
  bool _isRunning = false;
  int _secondsRemaining = 0;
  String _activeMode = 'ADB'; // 'ROOT' or 'ADB'
  bool _wasRunning = false;

  // Logs feed list
  final List<String> _logs = [];

  // Tab controller for manual/adb modes
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() {
        _activeMode = _tabController.index == 0 ? 'ADB' : 'ROOT';
      });
    });

    // Handle callbacks from Native Android Service
    platform.setMethodCallHandler((call) async {
      if (call.method == 'onServiceStateChanged') {
        final Map<dynamic, dynamic> state = call.arguments;
        final bool isRunning = state['isRunning'] ?? false;
        final int secondsRemaining = (state['secondsRemaining'] ?? 0) as int;
        final String mode = state['mode'] ?? 'ADB';

        setState(() {
          _isRunning = isRunning;
          _secondsRemaining = secondsRemaining;
          _activeMode = mode;
          _tabController.index = mode == 'ROOT' ? 1 : 0;

          if (_isRunning && !_wasRunning) {
            _addLog('🚀 Sync session initiated in $_activeMode Mode');
            _addLog('📅 System clock synchronized to network');
            _addLog('🔑 Google Authenticator is now operational');
          } else if (!_isRunning && _wasRunning) {
            _addLog('⏳ Timer expired. Automatic synchronization disabled');
            if (_activeMode == 'ROOT') {
              _addLog('🔄 Root: System clock offset set 1 hour back');
            } else {
              _addLog('📢 ADB: Manual calibration required');
            }
          }
          _wasRunning = _isRunning;
        });
      }
    });

    // Check permissions and service state on startup
    _checkPermissionsAndState();

    // Timer to periodically poll state in case the callback misses
    Timer.periodic(const Duration(seconds: 3), (timer) {
      if (mounted) {
        _checkPermissionsAndState();
      }
    });

    _addLog('📱 System dashboard initialized');
    _addLog('🔍 Detecting device capabilities...');
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _addLog(String message) {
    final now = DateTime.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    setState(() {
      _logs.insert(0, '[$timeStr] $message');
      if (_logs.length > 50) _logs.removeLast();
    });
  }

  Future<void> _checkPermissionsAndState() async {
    try {
      final bool rootAvailable = await platform.invokeMethod('isRootAvailable');
      final bool secureSettings = await platform.invokeMethod('hasWriteSecureSettings');
      final Map<dynamic, dynamic> serviceState = await platform.invokeMethod('getServiceState');

      final bool isRunning = serviceState['isRunning'] ?? false;
      final int secondsRemaining = (serviceState['secondsRemaining'] ?? 0) as int;
      final String mode = serviceState['mode'] ?? 'ADB';

      if (rootAvailable != _isRootAvailable) {
        _addLog(rootAvailable ? '🔓 Root access detected' : '🔒 Root access not available');
      }
      if (secureSettings != _hasWriteSecureSettings) {
        _addLog(secureSettings ? '🛡️ WRITE_SECURE_SETTINGS permission granted' : '⚠️ WRITE_SECURE_SETTINGS permission missing');
      }

      setState(() {
        _isRootAvailable = rootAvailable;
        _hasWriteSecureSettings = secureSettings;
        _isRunning = isRunning;
        _secondsRemaining = secondsRemaining;
        if (_isRunning) {
          _activeMode = mode;
          _tabController.index = mode == 'ROOT' ? 1 : 0;
          _wasRunning = true;
        }
      });
    } on PlatformException catch (e) {
      _addLog('❌ Error checking system state: ${e.message}');
    }
  }

  Future<void> _startSync() async {
    try {
      _addLog('⚡ Requesting automatic synchronization...');
      
      // Request 5 minutes duration (300,000 milliseconds)
      await platform.invokeMethod('startService', {
        'durationMs': 300000,
        'mode': _activeMode,
      });

      _checkPermissionsAndState();
    } on PlatformException catch (e) {
      _addLog('❌ Failed to start sync: ${e.message}');
    }
  }

  Future<void> _stopSync() async {
    try {
      _addLog('⏹️ Requesting early reversion...');
      await platform.invokeMethod('stopService');
      _checkPermissionsAndState();
    } on PlatformException catch (e) {
      _addLog('❌ Failed to stop sync: ${e.message}');
    }
  }

  Future<void> _openSystemSettings() async {
    try {
      await platform.invokeMethod('openDateSettings');
    } on PlatformException catch (e) {
      _addLog('❌ Failed to open system settings: ${e.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final double percentage = _isRunning ? (_secondsRemaining / 300.0) : 0.0;
    final int minutes = _secondsRemaining ~/ 60;
    final int seconds = _secondsRemaining % 60;
    final String timerText = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0F172A), // Slate 900
              Color(0xFF1E1B4B), // Indigo 950 (subtle warm tint)
              Color(0xFF0F172A), // Slate 900
            ],
          ),
        ),
        child: SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // Beautiful Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _isRunning ? Colors.greenAccent : Colors.grey,
                                  shape: BoxShape.circle,
                                  boxShadow: _isRunning
                                      ? [
                                          BoxShadow(
                                            color: Colors.greenAccent.withOpacity(0.6),
                                            blurRadius: 8,
                                            spreadRadius: 2,
                                          )
                                        ]
                                      : [],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isRunning ? 'ACTIVE SYNC' : 'MANUAL SHIFTED',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.5,
                                  color: _isRunning ? Colors.greenAccent : Colors.grey[400],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Time Lock',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined, color: Colors.white70),
                        onPressed: _openSystemSettings,
                        tooltip: 'System Date Settings',
                      ),
                    ],
                  ),
                ),
              ),

              // Countdown / Trigger Panel
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                      side: BorderSide(color: Colors.white.withOpacity(0.08)),
                    ),
                    color: Colors.white.withOpacity(0.03),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withOpacity(0.05),
                            Colors.white.withOpacity(0.01),
                          ],
                        ),
                      ),
                      child: Column(
                        children: [
                          // Timer Ring
                          SizedBox(
                            height: 200,
                            width: 200,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                // Background Ring
                                SizedBox(
                                  height: 180,
                                  width: 180,
                                  child: CircularProgressIndicator(
                                    value: 1.0,
                                    strokeWidth: 8,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white.withOpacity(0.05)),
                                  ),
                                ),
                                // Glowing Progress Ring
                                SizedBox(
                                  height: 180,
                                  width: 180,
                                  child: CircularProgressIndicator(
                                    value: _isRunning ? percentage : 1.0,
                                    strokeWidth: 8,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      _isRunning
                                          ? Theme.of(context).colorScheme.primary
                                          : Colors.white.withOpacity(0.15),
                                    ),
                                  ),
                                ),
                                // Digital Clock Style Numbers
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _isRunning ? timerText : '05:00',
                                      style: TextStyle(
                                        fontSize: 42,
                                        fontWeight: FontWeight.w800,
                                        color: _isRunning ? Colors.white : Colors.white60,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _isRunning ? 'SYNC ACTIVE' : 'READY TO SYNC',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 2,
                                        color: _isRunning ? Theme.of(context).colorScheme.primary : Colors.white38,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Control Buttons
                          AnimatedCrossFade(
                            firstChild: Container(
                              width: double.infinity,
                              height: 58,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                gradient: LinearGradient(
                                  colors: [
                                    Theme.of(context).colorScheme.primary,
                                    Theme.of(context).colorScheme.secondary,
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ElevatedButton(
                                onPressed: (_activeMode == 'ADB' && !_hasWriteSecureSettings)
                                    ? null
                                    : _startSync,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.flash_on_rounded, color: Colors.white),
                                    const SizedBox(width: 10),
                                    Text(
                                      _activeMode == 'ROOT'
                                          ? 'SYNC VIA ROOT'
                                          : (_hasWriteSecureSettings ? 'SYNC VIA ADB' : 'ADB PERMISSION MISSING'),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            secondChild: SizedBox(
                              width: double.infinity,
                              height: 58,
                              child: OutlinedButton(
                                onPressed: _stopSync,
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Color(0xFFF87171), width: 1.5),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.stop_circle_outlined, color: Color(0xFFF87171)),
                                    const SizedBox(width: 10),
                                    Text(
                                      'REVERT & DISCONNECT NOW',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFF87171),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            crossFadeState: _isRunning
                                ? CrossFadeState.showSecond
                                : CrossFadeState.showFirst,
                            duration: const Duration(milliseconds: 300),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Mode Tabs / Setup instructions (Hide tabs and block toggling when timer is running)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: Column(
                    children: [
                      AbsorbPointer(
                        absorbing: _isRunning,
                        child: Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: TabBar(
                            controller: _tabController,
                            indicator: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: LinearGradient(
                                colors: [
                                  Theme.of(context).colorScheme.primary.withOpacity(0.15),
                                  Theme.of(context).colorScheme.secondary.withOpacity(0.15),
                                ],
                              ),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                            labelColor: Colors.white,
                            unselectedLabelColor: Colors.white38,
                            tabs: const [
                              Tab(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.terminal_rounded, size: 18),
                                    SizedBox(width: 8),
                                    Text('ADB Mode', style: TextStyle(fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                              Tab(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.lock_open_rounded, size: 18),
                                    SizedBox(width: 8),
                                    Text('Root Mode', style: TextStyle(fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Configurations Card
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: Colors.white.withOpacity(0.04)),
                        ),
                        color: Colors.white.withOpacity(0.01),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: _activeMode == 'ADB' 
                              ? _buildADBInstructionsPanel() 
                              : _buildRootStatusPanel(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Activity Log Feed Header
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(left: 24, right: 24, top: 12, bottom: 8),
                  child: Text(
                    'SYSTEM FEED LOGS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                      color: Colors.white38,
                    ),
                  ),
                ),
              ),

              // Activity Log Feed
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverFillRemaining(
                  hasScrollBody: false,
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.white.withOpacity(0.04)),
                    ),
                    color: Colors.black.withOpacity(0.2),
                    child: Container(
                      height: 180,
                      padding: const EdgeInsets.all(16),
                      child: _logs.isEmpty
                          ? const Center(
                              child: Text(
                                'No feed activity',
                                style: TextStyle(color: Colors.white24, fontSize: 13),
                              ),
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              itemCount: _logs.length,
                              itemBuilder: (context, index) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Text(
                                    _logs[index],
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      color: Colors.white70,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildADBInstructionsPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'ADB Mode Configuration',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _hasWriteSecureSettings ? Colors.green.withOpacity(0.15) : Colors.red.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _hasWriteSecureSettings ? Colors.greenAccent : Colors.redAccent,
                  width: 0.5,
                ),
              ),
              child: Text(
                _hasWriteSecureSettings ? 'GRANTED' : 'MISSING',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: _hasWriteSecureSettings ? Colors.greenAccent : Colors.redAccent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'This mode automatically handles the network time sync. To allow the app to operate, connect your phone to a PC and run the following command once:',
          style: TextStyle(fontSize: 13, color: Colors.white60, height: 1.4),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'adb shell pm grant com.example.date_fixer android.permission.WRITE_SECURE_SETTINGS',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF38BDF8)),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.bottomRight,
                child: InkWell(
                  onTap: () {
                    Clipboard.setData(const ClipboardData(
                      text: 'adb shell pm grant com.example.date_fixer android.permission.WRITE_SECURE_SETTINGS',
                    ));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('ADB command copied to clipboard!'),
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: Theme.of(context).colorScheme.surface,
                      ),
                    );
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 14, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 4),
                      Text(
                        'COPY COMMAND',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(Icons.info_outline, size: 14, color: Colors.grey[400]),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Note: Upon timer completion, manual Date & Time settings screen will open automatically to offset the clock.',
                style: TextStyle(fontSize: 11, color: Colors.white38),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRootStatusPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Root Mode Configuration',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _isRootAvailable ? Colors.green.withOpacity(0.15) : Colors.red.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _isRootAvailable ? Colors.greenAccent : Colors.redAccent,
                  width: 0.5,
                ),
              ),
              child: Text(
                _isRootAvailable ? 'ROOT READY' : 'NO ROOT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: _isRootAvailable ? Colors.greenAccent : Colors.redAccent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _isRootAvailable
              ? 'Root capabilities are active on this device. The app will fully automate both the network synchronization and the manual 1-hour back time shift. No manual configuration is required!'
              : 'Root access is not detected. Please use ADB Mode instead to gain automatic time sync abilities, or verify your superuser access Manager.',
          style: const TextStyle(fontSize: 13, color: Colors.white60, height: 1.4),
        ),
        if (_isRootAvailable) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.check_circle_outline, size: 16, color: Colors.greenAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Fully automated revert & 1-hour offset.',
                  style: TextStyle(fontSize: 12, color: Colors.grey[300]),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
