import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/app_theme.dart';
import 'core/auth_service.dart';
import 'models/models.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.instance.init();
  runApp(const IbnMukhtarPosApp());
}

class IbnMukhtarPosApp extends StatelessWidget {
  const IbnMukhtarPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AuthService.instance.darkMode,
      builder: (context, isDark, _) {
        return MaterialApp(
          title: 'ابن المختار POS',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ValueListenableBuilder<UserModel?>(
            valueListenable: AuthService.instance.currentUser,
            builder: (context, user, _) {
              if (user == null) {
                return const LoginScreen();
              }
              return MainShell(user: user);
            },
          ),
        );
      },
    );
  }
}
