import 'package:cloud_firestore/cloud_firestore.dart';
import 'auth_service.dart';
import 'constantes.dart';
import 'pet_service.dart';

/// Situação do pet na chamada do dia.
enum SituacaoPet { aguardando, presente, saiu }

/// Uma estadia = um pet em um dia. Documento Estadias/{data}_{tutorId}_{petId}.
///
/// Fica numa coleção própria (e não como campo no pet) para guardar o
/// histórico diário — é o que substitui a chamada em papel e o que pode ser
/// exportado para o outro sistema de gerenciamento.
class Estadia {
  final String id;
  final String data;
  final String petPath;
  final String nomePet;
  final String nomeTutor;
  final String status; // 'presente' | 'saiu'
  final DateTime? entrada;
  final DateTime? saida;
  final Map<String, String> refeicoes; // almoco/janta → 1 Comeu, 2 Não, 3 Parcial
  final String registradoPor;
  final DateTime? atualizadoEm;
  final String ultimaAcao;
  final Map<String, dynamic> bruto; // usado para "Desfazer"

  Estadia({
    required this.id,
    required this.data,
    required this.petPath,
    required this.nomePet,
    required this.nomeTutor,
    required this.status,
    required this.entrada,
    required this.saida,
    required this.refeicoes,
    required this.registradoPor,
    required this.atualizadoEm,
    required this.ultimaAcao,
    required this.bruto,
  });

  SituacaoPet get situacao =>
      status == 'saiu' ? SituacaoPet.saiu : SituacaoPet.presente;

  factory Estadia.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    // Enquanto o servidor não confirma a gravação, os campos com
    // serverTimestamp chegam null — usa o horário local como estimativa
    // para a hora aparecer na tela imediatamente.
    final d = Map<String, dynamic>.from(doc.data() ?? {});
    if (doc.metadata.hasPendingWrites) {
      for (final campo in const ['entrada', 'saida', 'atualizadoEm']) {
        if (d.containsKey(campo) && d[campo] == null) d[campo] = Timestamp.now();
      }
    }
    DateTime? ts(dynamic v) => v is Timestamp ? v.toDate() : null;
    final ref = <String, String>{};
    for (final r in [kRefeicaoAlmoco, kRefeicaoJanta]) {
      final v = d[r];
      if (v != null && v.toString().isNotEmpty) ref[r] = v.toString();
    }
    return Estadia(
      id: doc.id,
      data: (d['data'] ?? '').toString(),
      petPath: (d['petPath'] ?? '').toString(),
      nomePet: (d['nomePet'] ?? '').toString(),
      nomeTutor: (d['nomeTutor'] ?? '').toString(),
      status: (d['status'] ?? 'presente').toString(),
      entrada: ts(d['entrada']),
      saida: ts(d['saida']),
      refeicoes: ref,
      registradoPor: (d['atualizadoPor'] ?? d['registradoPor'] ?? '').toString(),
      atualizadoEm: ts(d['atualizadoEm']),
      ultimaAcao: (d['ultimaAcao'] ?? '').toString(),
      bruto: Map<String, dynamic>.from(d),
    );
  }
}

class ChamadaService {
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(kColEstadias);

  static String idEstadia(String data, PetInfo pet) =>
      '${data}_${pet.tutorId}_${pet.petId}';

  /// Estadias do dia, em tempo real (vários celulares veem a mesma chamada).
  /// Chave: petPath.
  Stream<Map<String, Estadia>> estadiasDoDia(String data) {
    return _col.where('data', isEqualTo: data).snapshots().map((snap) => {
          for (final doc in snap.docs)
            (doc.data()['petPath'] ?? '').toString(): Estadia.fromDoc(doc),
        });
  }

  /// Histórico de um pet (mais recentes primeiro).
  Future<List<Estadia>> historicoDoPet(String petPath, {int limite = 15}) async {
    final snap = await _col.where('petPath', isEqualTo: petPath).get();
    final lista = snap.docs.map(Estadia.fromDoc).toList()
      ..sort((a, b) => b.data.compareTo(a.data));
    return lista.take(limite).toList();
  }

  Map<String, dynamic> _carimbo(Usuario usuario, String acao) => {
        'atualizadoEm': FieldValue.serverTimestamp(),
        'atualizadoPor': usuario.nome,
        'atualizadoPorUid': usuario.uid,
        'ultimaAcao': acao,
      };

  Future<void> checkIn(PetInfo pet, String data, Usuario usuario) async {
    final ref = _col.doc(idEstadia(data, pet));
    await _db.runTransaction((tx) async {
      final atual = await tx.get(ref);
      if (atual.exists) {
        // Já tinha vindo hoje (ex.: saiu e voltou) — volta a ficar presente.
        tx.update(ref, {
          'status': 'presente',
          'saida': FieldValue.delete(),
          ..._carimbo(usuario, 'checkin'),
        });
      } else {
        tx.set(ref, {
          'data': data,
          'petPath': pet.path,
          'petId': pet.petId,
          'tutorId': pet.tutorId,
          'nomePet': pet.nomePet,
          'nomeTutor': pet.tutoresTexto,
          'foto': pet.foto,
          'plano': pet.plano,
          'alimentacao': pet.alimentacao,
          'status': 'presente',
          'entrada': FieldValue.serverTimestamp(),
          'registradoPor': usuario.nome,
          ..._carimbo(usuario, 'checkin'),
        });
      }
    });
  }

  Future<void> checkOut(PetInfo pet, String data, Usuario usuario) async {
    await _col.doc(idEstadia(data, pet)).update({
      'status': 'saiu',
      'saida': FieldValue.serverTimestamp(),
      ..._carimbo(usuario, 'checkout'),
    });
  }

  Future<void> registrarRefeicao(PetInfo pet, String data, String refeicao,
      String codigo, Usuario usuario) async {
    await _col.doc(idEstadia(data, pet)).update({
      refeicao: codigo,
      ..._carimbo(usuario, refeicao),
    });
  }

  /// Volta o documento ao estado anterior (null = não existia).
  Future<void> restaurar(
      PetInfo pet, String data, Map<String, dynamic>? anterior) async {
    final ref = _col.doc(idEstadia(data, pet));
    if (anterior == null) {
      await ref.delete();
    } else {
      await ref.set(anterior);
    }
  }
}
