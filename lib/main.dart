import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'auth_service.dart';
import 'chamada_page.dart';
import 'constantes.dart';
import 'firebase_options.dart';
import 'HomeADM.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const CasaPetZenApp());
}

class CasaPetZenApp extends StatelessWidget {
  const CasaPetZenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CasaPetZen',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: kVerdeEscuro),
        scaffoldBackgroundColor: kBg,
      ),
      home: const AuthGate(),
    );
  }
}

// ─────────────────────────────────────────
// AuthGate — decide a tela pelo login e pelo nível
// ─────────────────────────────────────────

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthService();
    return StreamBuilder<User?>(
      stream: auth.mudancas,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const _Carregando();
        }
        final user = snap.data;
        if (user == null) return const ZenLogin();

        return FutureBuilder<Usuario?>(
          key: ValueKey(user.uid),
          future: auth.carregarPerfil(user),
          builder: (context, perfil) {
            if (perfil.connectionState != ConnectionState.done) {
              return const _Carregando();
            }
            final u = perfil.data;
            if (perfil.hasError || u == null || !u.isAtivo) {
              return _SemAcesso(
                mensagem: perfil.hasError
                    ? 'Erro ao carregar seu perfil:\n${perfil.error}'
                    : u == null
                        ? 'Seu usuário ainda não tem perfil cadastrado.\nPeça ao administrador.'
                        : 'Seu usuário está desativado.',
              );
            }
            return u.isAdmin
                ? HomeADM(usuario: u)
                : ChamadaPage(usuario: u, telaInicial: true);
          },
        );
      },
    );
  }
}

class _Carregando extends StatelessWidget {
  const _Carregando();

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: kVerdeEscuro,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
}

class _SemAcesso extends StatelessWidget {
  final String mensagem;
  const _SemAcesso({required this.mensagem});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline, size: 48, color: Colors.black26),
              const SizedBox(height: 12),
              Text(mensagem, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => AuthService().sair(),
                child: const Text('Voltar ao login'),
              ),
            ]),
          ),
        ),
      );
}

// ─────────────────────────────────────────
// Tela de Login
// ─────────────────────────────────────────

class ZenLogin extends StatelessWidget {
  const ZenLogin({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kVerdeEscuro,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/infos/Logo.png', width: 215, height: 225),
                const SizedBox(height: 24),
                const LoginForm(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// Formulário de Login
// ─────────────────────────────────────────

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _loginController = TextEditingController();
  final _senhaController = TextEditingController();
  final _authService = AuthService();

  bool _obscureText = true;
  bool _carregando = false;

  void _toggleSenha() => setState(() => _obscureText = !_obscureText);

  Future<void> _handleLogin() async {
    final user = _loginController.text.trim();
    final pw = _senhaController.text;

    if (user.isEmpty || pw.isEmpty) {
      _mostrarErro('Preencha o login e a senha.');
      return;
    }

    setState(() => _carregando = true);
    final erro = await _authService.entrar(user, pw);
    if (!mounted) return;
    setState(() => _carregando = false);

    // Deu certo: o AuthGate troca de tela sozinho.
    if (erro != null) _mostrarErro(erro);
  }

  void _mostrarErro(String mensagem) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Erro'),
        content: Text(mensagem),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _loginController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _LoginCard(
      subtitle: 'Insira seu Login e Senha',
      fields: [
        _FieldConfig(
          label: 'Login',
          controller: _loginController,
          obscure: false,
        ),
        _FieldConfig(
          label: 'Senha',
          controller: _senhaController,
          obscure: _obscureText,
          onToggle: _toggleSenha,
          onSubmitted: (_) => _handleLogin(),
        ),
      ],
      onLogin: _handleLogin,
      carregando: _carregando,
    );
  }
}

// ─────────────────────────────────────────
// Componentes reutilizáveis
// ─────────────────────────────────────────

class _FieldConfig {
  final String label;
  final TextEditingController controller;
  final bool obscure;
  final VoidCallback? onToggle;
  final ValueChanged<String>? onSubmitted;

  _FieldConfig({
    required this.label,
    required this.controller,
    required this.obscure,
    this.onToggle,
    this.onSubmitted,
  });
}

class _LoginCard extends StatelessWidget {
  final String subtitle;
  final List<_FieldConfig> fields;
  final Future<void> Function() onLogin;
  final bool carregando;

  const _LoginCard({
    required this.subtitle,
    required this.fields,
    required this.onLogin,
    required this.carregando,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      width: 320,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Seja bem-vindo',
            style: TextStyle(
              fontSize: 24,
              color: kVerdeEscuro,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 16, color: kVerdeEscuro),
          ),
          const SizedBox(height: 28),
          for (final field in fields) ...[
            Text(field.label,
                style: const TextStyle(fontSize: 15, color: Colors.black)),
            const SizedBox(height: 8),
            TextField(
              controller: field.controller,
              obscureText: field.obscure,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: field.onSubmitted,
              textInputAction: field.onSubmitted != null
                  ? TextInputAction.done
                  : TextInputAction.next,
              decoration: InputDecoration(
                filled: true,
                fillColor: kBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: field.onToggle != null
                    ? IconButton(
                        icon: Icon(
                          field.obscure ? Icons.visibility : Icons.visibility_off,
                          color: Colors.grey,
                        ),
                        onPressed: field.onToggle,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 20),
          ],
          ElevatedButton(
            onPressed: carregando ? null : onLogin,
            style: ElevatedButton.styleFrom(
              backgroundColor: kVerdeEscuro,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 50),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            child: carregando
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('Entrar'),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () {},
            child: const Text(
              'Fale conosco!',
              style: TextStyle(
                fontSize: 13,
                color: Colors.black,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
