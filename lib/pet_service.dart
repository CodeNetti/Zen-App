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
  });

  /// Caminho completo do documento — identifica o pet de forma única.
  String get path => '$kColTutores/$tutorId/$kColPets/$petId';

  bool get isAtivo => ativo == kAtivo && tutorAtivo == kAtivo;

  /// Pets com plano aparecem automaticamente na chamada do dia.
  bool get temPlano => plano.isNotEmpty || planos.isNotEmpty;

  /// Texto do plano para exibir ("Plano Creche 2x Semana + Reposição Creche").
  String get planoTexto => planos.isNotEmpty ? planos.join(' + ') : plano;

  String get nomeNormalizado => normalizar(nomePet);
  String get tutorNormalizado => normalizar(nomeTutor);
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
      );
      pets.add(pet);
      if (pet.ativo == kAtivo) {
        nomesPetsPorTutor.putIfAbsent(pet.tutorId, () => []).add(pet.nomePet);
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
}
