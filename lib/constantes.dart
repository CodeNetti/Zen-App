import 'package:flutter/material.dart';

// ─────────────────────────────────────────
// Cores
// ─────────────────────────────────────────

const kVerdeEscuro = Color(0xFF335D39);
const kOrange = Color(0xFFFA8B47);
const kGreen = Color(0xFF00D659);
const kAzul = Color(0xFF5B8DEF);
const kVermelho = Color(0xFFEF5B5B);
const kBg = Color(0xFFF5F5F6);

// Cores com contraste para TEXTO e ícones sobre branco (WCAG AA, ≥ 4,5:1).
// kGreen/kOrange/kAzul continuam para fundos de botões e destaques grandes.
const kTexto = Color(0xFF1C2B1F); // 15,6:1
const kTextoSec = Color(0xFF4B5A4E); // 7,3:1
const kVerdeTexto = Color(0xFF0E7A3C); // 5,4:1
const kLaranjaTexto = Color(0xFFB4500F); // 5,1:1
const kAzulTexto = Color(0xFF2F5DC2); // 6,1:1
const kVerdeClaro = Color(0xFFCFE3D2); // texto secundário sobre kVerdeEscuro (5,6:1)
const kBorda = Color(0xFFCAD5CC);

// ─────────────────────────────────────────
// Coleções do Firestore
// ─────────────────────────────────────────

const kColUsuarios = 'Usuarios';
const kColTutores = 'Tutores';
const kColPets = 'Pets';
const kColEstadias = 'Estadias';

/// Domínio usado para transformar o "usuário" do login em e-mail do
/// Firebase Auth. Ex.: "ana" → "ana@casapetzen.app".
const kDominioLogin = 'casapetzen.app';

// ─────────────────────────────────────────
// Níveis de acesso e status (padrão do diagrama: 1 = sim, 2 = não)
// ─────────────────────────────────────────

const kNivelAdmin = '1';
const kNivelFuncionario = '2';

const kAtivo = '1';
const kInativo = '2';

// ─────────────────────────────────────────
// Opções de seleção
// ─────────────────────────────────────────

/// Planos do SistemaPet (a importação usa estes mesmos nomes).
/// Pets com plano aparecem automaticamente na chamada do dia.
const kPlanos = [
  'Plano Creche 1x Semana',
  'Plano Creche 1x Semana (FLEX)',
  'Plano Creche 2x Semana',
  'Plano Creche 3x Semana',
  'Plano Creche 4x Semana',
  'Plano Creche 5x Semana',
  'Plano 2x Sky',
  'Reposição Creche',
];

const kAlimentacaoOpcoes = {
  '1': 'Almoça',
  '2': 'Janta',
  '3': 'Almoça e Janta',
  '4': 'Não come',
};

const kStatusAlimentacaoOpcoes = {
  '1': 'Comeu',
  '2': 'Não comeu',
  '3': 'Parcial',
};

/// Refeições registradas na estadia do dia.
const kRefeicaoAlmoco = 'almoco';
const kRefeicaoJanta = 'janta';
const kRefeicaoNomes = {kRefeicaoAlmoco: 'Almoço', kRefeicaoJanta: 'Janta'};

/// Quais refeições o pet faz, a partir do código de alimentação.
/// Sem alimentação informada, mostra as duas para não travar a equipe.
List<String> refeicoesDoPet(String alimentacao) {
  switch (alimentacao) {
    case '1':
      return const [kRefeicaoAlmoco];
    case '2':
      return const [kRefeicaoJanta];
    case '4':
      return const [];
    default:
      return const [kRefeicaoAlmoco, kRefeicaoJanta];
  }
}

// ─────────────────────────────────────────
// Utilitários
// ─────────────────────────────────────────

const _comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
const _semAcento = 'aaaaaeeeeiiiiooooouuuucn';

/// Minúsculas, sem acento e sem pontuação — usado nas buscas e no comando
/// de voz para "Rosângela" achar "rosangela".
String normalizar(String texto) {
  final buffer = StringBuffer();
  for (final ch in texto.toLowerCase().split('')) {
    final i = _comAcento.indexOf(ch);
    buffer.write(i >= 0 ? _semAcento[i] : ch);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String _dois(int n) => n.toString().padLeft(2, '0');

/// Data no formato do documento de estadia: 2026-11-25.
String dataId(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';

String formatarHora(DateTime? d) =>
    d == null ? '--:--' : '${_dois(d.hour)}:${_dois(d.minute)}';

String formatarData(DateTime d) =>
    '${_dois(d.day)}/${_dois(d.month)}/${d.year}';

const _diasSemana = [
  'Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'
];

String formatarDataExtenso(DateTime d) =>
    '${_diasSemana[d.weekday - 1]}, ${formatarData(d)}';

void mostrarSnack(BuildContext context, String msg,
    {bool erro = false, SnackBarAction? acao}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: erro ? Colors.redAccent : kVerdeEscuro,
    action: acao,
    duration: Duration(seconds: acao != null ? 6 : 3),
  ));
}
