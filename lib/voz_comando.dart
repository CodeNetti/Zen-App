import 'dart:math';
import 'constantes.dart';
import 'pet_service.dart';

/// O que o funcionário pediu por voz.
enum AcaoVoz { checkIn, checkOut, refeicao }

class ComandoVoz {
  final String fala;
  final AcaoVoz? acao;
  final String? refeicao; // almoco | janta | null (decidir pelo horário)
  final String? statusRefeicao; // 1 Comeu | 2 Não comeu | 3 Parcial
  final List<PetInfo> candidatos; // vazio = não achou; >1 = perguntar

  const ComandoVoz({
    required this.fala,
    required this.acao,
    required this.refeicao,
    required this.statusRefeicao,
    required this.candidatos,
  });

  PetInfo? get pet => candidatos.length == 1 ? candidatos.first : null;
}

// Palavras de comando — não entram na comparação aproximada de nomes
// (senão "comeu" casaria com um pet chamado "Romeu").
const _palavrasComando = {
  'o', 'a', 'os', 'as', 'do', 'da', 'dos', 'das', 'de', 'e', 'ja', 'agora',
  'foi', 'embora', 'saiu', 'saida', 'chegou', 'chegada', 'entrou', 'entrada',
  'check', 'checkin', 'checkout', 'checking', 'in', 'out', 'presente', 'veio',
  'buscou', 'buscaram', 'buscar', 'comeu', 'almocou', 'jantou', 'nao', 'quis',
  'recusou', 'metade', 'parcial', 'pouco', 'pouquinho', 'um', 'uma', 'tudo',
  'almoco', 'janta', 'jantar', 'no', 'na', 'ele', 'ela', 'pet', 'cachorro',
};

bool _tem(String texto, String padrao) => RegExp(padrao).hasMatch(texto);

ComandoVoz interpretarComando(String fala, List<PetInfo> pets) {
  final t = normalizar(fala);

  // ── Ação
  AcaoVoz? acao;
  String? status;
  String? refeicao;

  if (_tem(t, r'\bnao (comeu|quis|almocou|jantou|tocou)\b|\brecusou\b')) {
    status = '2';
  } else if (_tem(t, r'\b(metade|parcial|pouco|pouquinho)\b')) {
    status = '3';
  } else if (_tem(t, r'\b(comeu|almocou|jantou)\b')) {
    status = '1';
  }

  if (status != null) {
    acao = AcaoVoz.refeicao;
    if (_tem(t, r'\b(almoco|almocou|almocar)\b')) {
      refeicao = kRefeicaoAlmoco;
    } else if (_tem(t, r'\b(janta|jantar|jantou)\b')) {
      refeicao = kRefeicaoJanta;
    }
  } else if (_tem(t,
      r'\b(saiu|saida|embora|buscou|buscaram|checkout)\b|\bcheck out\b')) {
    acao = AcaoVoz.checkOut;
  } else if (_tem(t,
      r'\b(chegou|chegada|entrou|entrada|presente|veio|checkin|checking)\b|\bcheck in\b')) {
    acao = AcaoVoz.checkIn;
  }

  return ComandoVoz(
    fala: fala,
    acao: acao,
    refeicao: refeicao,
    statusRefeicao: status,
    candidatos: encontrarPets(t, pets),
  );
}

/// Acha o(s) pet(s) citado(s) na fala já normalizada. Tolera pequenos erros
/// do reconhecimento de voz ("Ragná" → "Ragnar") e usa o nome do tutor para
/// desempatar homônimos ("Thor da Rosângela").
List<PetInfo> encontrarPets(String falaNormalizada, List<PetInfo> pets) {
  final frase = ' $falaNormalizada ';
  final palavras = falaNormalizada
      .split(' ')
      .where((p) => p.isNotEmpty && !_palavrasComando.contains(p))
      .toList();
  if (palavras.isEmpty && falaNormalizada.isEmpty) return [];

  final pontos = <PetInfo, double>{};
  for (final pet in pets) {
    final nome = pet.nomeNormalizado;
    if (nome.isEmpty) continue;

    double score;
    if (frase.contains(' $nome ')) {
      score = 1.0;
    } else {
      final partes = nome.split(' ');
      final sims = [for (final p in partes) _melhorSimilaridade(p, palavras)];
      final media = sims.reduce((a, b) => a + b) / sims.length;
      score = max(media, sims.first * 0.9);
    }
    if (score >= 0.75) pontos[pet] = score;
  }
  if (pontos.isEmpty) return [];

  // Desempate pelo tutor citado na fala.
  // Pet com mais de um tutor (casal) aceita o nome de qualquer um.
  for (final pet in pontos.keys.toList()) {
    final citado = pet.tutoresNormalizados.any((tutor) =>
        frase.contains(' $tutor ') ||
        _melhorSimilaridade(tutor.split(' ').first, palavras) >= 0.8);
    if (citado) pontos[pet] = pontos[pet]! + 0.2;
  }

  final melhor = pontos.values.reduce(max);
  final topo = pontos.entries
      .where((e) => e.value >= melhor - 0.05)
      .map((e) => e.key)
      .toList()
    ..sort((a, b) => a.nomePet.compareTo(b.nomePet));
  return topo;
}

double _melhorSimilaridade(String alvo, List<String> palavras) {
  var melhor = 0.0;
  for (final p in palavras) {
    final s = similaridade(alvo, p);
    if (s > melhor) melhor = s;
  }
  return melhor;
}

/// 1.0 = igual. Nomes curtos (até 3 letras: Bob, Lua) precisam ser exatos.
double similaridade(String a, String b) {
  if (a == b) return 1.0;
  if (a.length <= 3 || b.length <= 3) return 0.0;
  final d = _levenshtein(a, b);
  return 1.0 - d / max(a.length, b.length);
}

int _levenshtein(String a, String b) {
  var anterior = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final atual = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final custo = a[i - 1] == b[j - 1] ? 0 : 1;
      atual[j] = min(min(atual[j - 1] + 1, anterior[j] + 1),
          anterior[j - 1] + custo);
    }
    anterior = atual;
  }
  return anterior[b.length];
}
