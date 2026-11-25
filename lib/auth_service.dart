import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'constantes.dart';

/// Perfil do usuário logado — documento Usuarios/{uid}.
class Usuario {
  final String uid;
  final String nome;
  final String nivel;
  final String ativo;

  const Usuario({
    required this.uid,
    required this.nome,
    required this.nivel,
    required this.ativo,
  });

  bool get isAdmin => nivel == kNivelAdmin;
  bool get isAtivo => ativo != kInativo;
}

/// Login pelo Firebase Auth. A senha nunca passa pelo Firestore:
/// o app só lê o perfil (nome e nível) do próprio usuário.
class AuthService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  Stream<User?> get mudancas => _auth.authStateChanges();

  /// "ana" vira "ana@casapetzen.app"; quem digitar um e-mail completo
  /// também consegue entrar.
  static String emailDoUsuario(String usuario) {
    final u = usuario.trim().toLowerCase();
    return u.contains('@') ? u : '$u@$kDominioLogin';
  }

  /// Retorna null se deu certo, ou a mensagem de erro em português.
  Future<String?> entrar(String usuario, String senha) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: emailDoUsuario(usuario),
        password: senha,
      );
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
        case 'invalid-email':
          return 'Usuário ou senha inválidos.';
        case 'user-disabled':
          return 'Este usuário foi desativado.';
        case 'too-many-requests':
          return 'Muitas tentativas. Aguarde um pouco e tente de novo.';
        case 'network-request-failed':
          return 'Sem conexão com a internet.';
        default:
          return 'Não foi possível entrar (${e.code}).';
      }
    } catch (e) {
      return 'Não foi possível entrar: $e';
    }
  }

  Future<Usuario?> carregarPerfil(User user) async {
    final doc = await _db.collection(kColUsuarios).doc(user.uid).get();
    final d = doc.data();
    if (d == null) return null;
    return Usuario(
      uid: user.uid,
      nome: (d['Nome'] ?? user.email ?? '').toString(),
      nivel: (d['Nivel'] ?? kNivelFuncionario).toString(),
      ativo: (d['Ativo'] ?? kAtivo).toString(),
    );
  }

  Future<void> sair() => _auth.signOut();
}
