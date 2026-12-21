import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/call_log_provider.dart';
import 'providers/call_provider.dart';
import 'providers/lead_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home_shell.dart';

class UserApp extends StatelessWidget {
  const UserApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..start()),
        ChangeNotifierProxyProvider<AuthProvider, LeadProvider>(
          create: (_) => LeadProvider(),
          update: (_, auth, leads) => leads!..bindAgent(auth.agent),
        ),
        ChangeNotifierProxyProvider<AuthProvider, CallLogProvider>(
          create: (_) => CallLogProvider(),
          update: (_, auth, logs) => logs!..bind(auth.uid),
        ),
        ChangeNotifierProxyProvider<AuthProvider, CallProvider>(
          create: (_) => CallProvider(),
          update: (_, auth, calls) => calls!..bindAgent(auth.agent),
        ),
      ],
      child: MaterialApp(
        title: 'CRM',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthProvider, AuthStatus>((a) => a.status);
    return switch (status) {
      AuthStatus.unknown => const Scaffold(body: LoadingView()),
      AuthStatus.signedOut => const LoginScreen(),
      AuthStatus.signedIn => const HomeShell(),
    };
  }
}
