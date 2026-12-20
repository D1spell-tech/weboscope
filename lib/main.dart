import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/i18n.dart';
import 'core/models.dart';
import 'core/session.dart';
import 'core/store.dart';
import 'ui/apps.dart';
import 'ui/files.dart';
import 'ui/overview.dart';
import 'ui/remote.dart';
import 'ui/settings.dart';
import 'ui/shell.dart';
import 'ui/update_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Log.init();
  final vault = Vault();
  final registry = Registry();
  await registry.load();
  final manager = SessionManager(registry, vault);
  await manager.init();
  runApp(MultiProvider(providers: [ChangeNotifierProvider.value(value: registry), ChangeNotifierProvider.value(value: manager)], child: const WeboscopeApp()));
}

class WeboscopeApp extends StatefulWidget {
  const WeboscopeApp({super.key});

  @override
  State<WeboscopeApp> createState() => _WeboscopeAppState();
}

class _WeboscopeAppState extends State<WeboscopeApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    final registry = context.read<Registry>();
    final language = resolveUiLanguagePreference(
      registry.localePreference,
      locales?.map((locale) => locale.languageCode),
    );
    if (language != gLocale) {
      setState(() => gLocale = language);
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = context.watch<Registry>();
    final platformLocales = WidgetsBinding.instance.platformDispatcher.locales;
    final language = resolveUiLanguagePreference(
      registry.localePreference,
      platformLocales.map((locale) => locale.languageCode),
    );
    // Keep the legacy translation helper in sync before building the app UI.
    gLocale = language;

    final themeMode = switch (registry.themeModePreference) {
      'system' => ThemeMode.system,
      'light' => ThemeMode.light,
      _ => ThemeMode.dark,
    };

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final seedColor = switch (registry.themeColorPreference) {
          'blue' => Colors.blue,
          'indigo' => Colors.indigo,
          'green' => Colors.green,
          'orange' => Colors.deepOrange,
          'rose' => Colors.pink,
          _ => Colors.teal,
        };

        ThemeData buildTheme(Brightness brightness, ColorScheme? dynamicScheme) {
          final scheme = registry.themeColorPreference == 'dynamic' && dynamicScheme != null
              ? dynamicScheme
              : ColorScheme.fromSeed(seedColor: seedColor, brightness: brightness);
          return ThemeData(colorScheme: scheme, useMaterial3: true);
        }

        return MaterialApp(
          title: 'Weboscope',
          debugShowCheckedModeBanner: false,
          locale: Locale(language),
          theme: buildTheme(Brightness.light, lightDynamic),
          darkTheme: buildTheme(Brightness.dark, darkDynamic),
          themeMode: themeMode,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('ru')],
          home: const RootScreen(),
        );
      },
    );
  }
}

class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      await checkAndPromptForUpdates(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reg = context.watch<Registry>();
    final mgr = context.watch<SessionManager>();
    if (reg.devices.isEmpty) return const AddDeviceScreen(popOnAdd: false);
    final s = mgr.active;
    // RootScreen is the app's home route: adding a device must never pop it.
    if (s == null) return const AddDeviceScreen(popOnAdd: false);
    return HomeScreen(s);
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.s.device.id != widget.s.device.id) {
      _tab = 0;
    }
  }

  void _openRemote(DeviceSession s) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => RemoteFullscreenScreen(s),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reg = context.watch<Registry>();
    final mgr = context.watch<SessionManager>();
    final s = widget.s;
    // Recreate tab state when switching TVs so controllers and cached view
    // state cannot leak from the previously selected device.
    final deviceKey = s.device.id;
    final screens = [
      OverviewScreen(s, key: ValueKey('overview-$deviceKey'), active: _tab == 0),
      AppsScreen(s, key: ValueKey('apps-$deviceKey')),
      FilesScreen(s, key: ValueKey('files-$deviceKey')),
      ShellScreen(s, key: ValueKey('shell-$deviceKey')),
      SettingsScreen(s, key: ValueKey('settings-$deviceKey')),
    ];
    return Scaffold(
      appBar: AppBar(
        title: DropdownButton<String>(
          value: s.device.id, underline: const SizedBox.shrink(),
          dropdownColor: Theme.of(context).colorScheme.surface,
          items: reg.devices.map((d) => DropdownMenuItem(value: d.id, child: Text(d.name))).toList(),
          onChanged: (id) { if (id != null) mgr.switchTo(id); },
        ),
        actions: [
          ListenableBuilder(listenable: s, builder: (_, __) => Icon(Icons.circle, size: 14, color: switch (s.ssap.state) {
            LinkState.ready => Colors.green, LinkState.pairing => Colors.orange, LinkState.standby => Colors.indigo,
            LinkState.connecting => Colors.blueGrey, LinkState.offline => Colors.red,
          })),
          const SizedBox(width: 12),
        ],
      ),
      body: IndexedStack(index: _tab, children: screens),
      bottomNavigationBar: NavigationBar(
        height: 66,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _tab == 0 ? 0 : _tab + 1,
        onDestinationSelected: (index) {
          if (index == 1) {
            _openRemote(s);
            return;
          }
          setState(() => _tab = index == 0 ? 0 : index - 1);
        },
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined, size: 22), label: tr('overview')),
          NavigationDestination(icon: const Icon(Icons.settings_remote, size: 22), label: tr('remote')),
          NavigationDestination(icon: const Icon(Icons.apps, size: 22), label: tr('nav_apps')),
          NavigationDestination(icon: const Icon(Icons.folder, size: 22), label: tr('files')),
          NavigationDestination(icon: const Icon(Icons.terminal, size: 22), label: tr('shell')),
          NavigationDestination(icon: const Icon(Icons.settings, size: 22), label: tr('nav_settings')),
        ],
      ),
    );
  }
}