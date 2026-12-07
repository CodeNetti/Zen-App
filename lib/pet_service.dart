import 'package:cloud_firestore/cloud_firestore.dart';
import 'constantes.dart';

class TutorInfo {
  final String id;
  final String nome;
  final String ativo;
  final List<String> pets; // nomes dos pets ativos, para diferenciar homônimos

  TutorInfo({
    required this.id,
    required this.nome,
    required this.ativo,
    required this.pets,
  });

  bool get isAtivo => ativo == kAtivo;
}

/// Outro tutor do mesmo pet (ex.: o casal cadastrado separado no SistemaPet).
class TutorExtra {
  final String tutorId;
  final String nome;
  final String telefone;

  const TutorExtra({required this.tutorId, required this.nome, this.telefone = ''});
}

class PetInfo {
  final String petId;
  final String tutorId;
  final String nomePet;
  final String nomeTutor;
  final String foto;
  final String plano;
  final String alimentacao;
  final String ativo;
  final String tutorAtivo;

  // Vindos do SistemaPet (podem estar vazios em pets cadastrados no app)
  final List<String> planos; // todos os planos, ex.: [Plano Creche 2x, Reposição]
  final String raca;
  final String porte;
  final String sexo;
  final String obs; // ex.: alergia alimentar
  final String telefoneTutor;
  final String sistemapetId;
  final List<TutorExtra> outrosTutores;

  PetInfo({
    required this.petId,
    required this.tutorId,
    required this.nomePet,
    required this.nomeTutor,
    required this.foto,
    required this.plano,
    required this.alimentacao,
    required this.ativo,
    required this.tutorAtivo,
    this.planos = const [],
    this.raca = '',
    this.porte = '',
    this.sexo = '',
    this.obs = '',
    this.telefoneTutor = '',
    this.sistemapetId = '',
    this.outrosTutores = const [],
  });

  /// Caminho completo do documento — identifica o pet de forma única.
  String get path => '$kColTutores/$tutorId/$kColPets/$petId';

  bool get isAtivo => ativo == kAtivo && tutorAtivo == kAtivo;

  /// Pets com plano aparecem automaticamente na chamada do dia.
  bool get temPlano => plano.isNotEmpty || planos.isNotEmpty;

  /// Texto do plano para exibir ("Plano Creche 2x Semana + Reposição Creche").
  String get planoTexto => planos.isNotEmpty ? planos.join(' + ') : plano;

  /// "Ana Souza e Rodrigo Lima" quando o pet tem mais de um tutor.
  String get tutoresTexto {
    final nomes = [nomeTutor, ...outrosTutores.map((t) => t.nome)]
        .where((n) => n.isNotEmpty)
        .toList();
    if (nomes.length <= 1) return nomes.join();
    return '${nomes.sublist(0, nomes.length - 1).join(', ')} e ${nomes.last}';
  }

  /// Telefones de todos os tutores, na mesma ordem dos nomes.
  List<String> get telefones => [telefoneTutor, ...outrosTutores.map((t) => t.telefone)]
      .where((t) => t.isNotEmpty)
      .toList();

  bool pertenceA(String idTutor) =>
      tutorId == idTutor || outrosTutores.any((t) => t.tutorId == idTutor);

  String get nomeNormalizado => normalizar(nomePet);

  /// Todos os tutores juntos — serve para a busca por texto.
  String get tutorNormalizado => normalizar(tutoresTexto);

  /// Cada tutor normalizado — serve para o desempate por voz.
  List<String> get tutoresNormalizados => [
        normalizar(nomeTutor),
        ...outrosTutores.map((t) => normalizar(t.nome)),
      ].where((t) => t.isNotEmpty).toList();
}

class PetService {
  final _db = FirebaseFirestore.instance;

  /// Carrega todos os tutores e pets com 2 consultas (em vez de uma por
  /// tutor). Para o tamanho de uma creche isso é rápido, e permite busca
  /// sem diferenciar maiúsculas nem acentos.
  Future<({List<TutorInfo> tutores, List<PetInfo> pets})> carregarTudo() async {
    final resultados = await Future.wait([
      _db.collection(kColTutores).get(),
      _db.collectionGroup(kColPets).get(),
    ]);
    final tutoresSnap = resultados[0];
    final petsSnap = resultados[1];

    final tutoresPorId = <String, Map<String, dynamic>>{
      for (final t in tutoresSnap.docs) t.id: t.data(),
    };
    final nomesPetsPorTutor = <String, List<String>>{};

    final pets = <PetInfo>[];
    for (final p in petsSnap.docs) {
      final tutorRef = p.reference.parent.parent;
      // Só considera pets que estão em Tutores/{id}/Pets.
      if (tutorRef == null || tutorRef.parent.id != kColTutores) continue;
      final tutor = tutoresPorId[tutorRef.id];
      if (tutor == null) continue;

      final d = p.data();
      // Pet que era o mesmo cachorro de outro cadastro (casal): já aparece
      // no registro principal, como outro tutor.
      if ((d['mesclado_em'] ?? '').toString().isNotEmpty) continue;

      final outros = <TutorExtra>[];
      if (d['outros_tutores'] is List) {
        for (final o in d['outros_tutores'] as List) {
          if (o is! Map) continue;
          final id = (o['tutorId'] ?? '').toString();
          final t = tutoresPorId[id];
          outros.add(TutorExtra(
            tutorId: id,
            nome: (t?['nome'] ?? o['nome'] ?? '').toString(),
            telefone: (t?['telefone'] ?? o['telefone'] ?? '').toString(),
          ));
        }
      }

      final pet = PetInfo(
        petId: p.id,
        tutorId: tutorRef.id,
        nomePet: (d['nome_pet'] ?? '').toString(),
        nomeTutor: (tutor['nome'] ?? '').toString(),
        foto: (d['foto'] ?? '').toString(),
        plano: (d['plano'] ?? '').toString(),
        alimentacao: (d['alimentacao'] ?? '').toString(),
        ativo: (d['Ativo'] ?? kAtivo).toString(),
        tutorAtivo: (tutor['Ativo'] ?? kAtivo).toString(),
        planos: (d['planos'] is List)
            ? (d['planos'] as List).map((e) => e.toString()).toList()
            : const [],
        raca: (d['raca'] ?? '').toString(),
        porte: (d['porte'] ?? '').toString(),
        sexo: (d['sexo'] ?? '').toString(),
        obs: (d['obs'] ?? '').toString(),
        telefoneTutor: (tutor['telefone'] ?? '').toString(),
        sistemapetId: (d['sistemapet_id'] ?? '').toString(),
        outrosTutores: outros,
      );
      pets.add(pet);
      if (pet.ativo == kAtivo) {
        for (final id in [pet.tutorId, ...outros.map((o) => o.tutorId)]) {
          nomesPetsPorTutor.putIfAbsent(id, () => []).add(pet.nomePet);
        }
      }
    }

    final tutores = [
      for (final t in tutoresSnap.docs)
        TutorInfo(
          id: t.id,
          nome: (t.data()['nome'] ?? '').toString(),
          ativo: (t.data()['Ativo'] ?? kAtivo).toString(),
          pets: nomesPetsPorTutor[t.id] ?? const [],
        ),
    ];

    int porNome(String a, String b) => normalizar(a).compareTo(normalizar(b));
    pets.sort((a, b) => porNome(a.nomePet, b.nomePet));
    tutores.sort((a, b) => porNome(a.nome, b.nome));
    return (tutores: tutores, pets: pets);
  }

  Future<String> salvarTutor(String nome) async {
    final ref = await _db.collection(kColTutores).add({
      'nome': nome,
      'Ativo': kAtivo,
    });
    return ref.id;
  }

  Future<void> salvarPet({
    required String tutorId,
    required String nomePet,
    required String fotoUrl,
    required String plano,
    required String alimentacao,
  }) async {
    await _db
        .collection(kColTutores)
        .doc(tutorId)
        .collection(kColPets)
        .add({
      'nome_pet': nomePet,
      'foto': fotoUrl,
      'Ativo': kAtivo,
      'plano': plano,
      'alimentacao': alimentacao,
    });
  }

  /// Tutor e pet juntos em um batch: ou grava os dois, ou nenhum.
  Future<void> salvarTutorEPet({
    required String nomeTutor,
    required String nomePet,
    required String fotoUrl,
    required String plano,
    required String alimentacao,
  }) async {
    final tutorRef = _db.collection(kColTutores).doc();
    final petRef = tutorRef.collection(kColPets).doc();
    final batch = _db.batch()
      ..set(tutorRef, {'nome': nomeTutor, 'Ativo': kAtivo})
      ..set(petRef, {
        'nome_pet': nomePet,
        'foto': fotoUrl,
        'Ativo': kAtivo,
        'plano': plano,
        'alimentacao': alimentacao,
      });
    await batch.commit();
  }

  Future<void> atualizarPet({
    required String petPath,
    required String plano,
    required String alimentacao,
    required String ativo,
    bool planoMudou = false,
  }) async {
    await _db.doc(petPath).update({
      'plano': plano,
      // Plano trocado no app substitui a lista que veio do SistemaPet.
      if (planoMudou) 'planos': plano.isEmpty ? <String>[] : [plano],
      'alimentacao': alimentacao,
      'Ativo': ativo,
    });
  }

  /// Foto trocada pelo app (câmera/galeria). O importador do SistemaPet
  /// nunca sobrescreve `foto`, então ela fica valendo.
  Future<void> atualizarFoto({
    required String petPath,
    required String fotoUrl,
  }) async {
    await _db.doc(petPath).update({
      'foto': fotoUrl,
      'foto_origem': 'app',
      'foto_atualizadaEm': FieldValue.serverTimestamp(),
    });
  }
}
