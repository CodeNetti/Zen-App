import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'auth_service.dart';
import 'Busca_page.dart';
import 'Cadastro_page.dart';
import 'chamada_page.dart';
import 'chamada_service.dart';
import 'constantes.dart';

// ─────────────────────────────────────────
// HomeADM — tela principal do admin
// ─────────────────────────────────────────

class HomeADM extends StatefulWidget {
  final Usuario usuario;
  const HomeADM({super.key, required this.usuario});

  @override
  State<HomeADM> createState() => _HomeADMState();
}

class _HomeADMState extends State<HomeADM> {
  final _chamada = ChamadaService();
  late Stream<Map<String, Estadia>> _hoje;
  late String _dataHoje;

  @override
  void initState() {
    super.initState();
    _assinar();
  }

  void _assinar() {
    _dataHoje = dataId(DateTime.now());
    _hoje = _chamada.estadiasDoDia(_dataHoje);
  }

  void _abrir(Widget tela) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
    // Se virou o dia enquanto estava em outra tela, atualiza.
    if (mounted && dataId(DateTime.now()) != _dataHoje) {
      setState(_assinar);
    }
  }

  Future<void> _confirmarSaida() async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair'),
        content: const Text('Deseja sair da sua conta?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sair')),
        ],
      ),
    );
    if (sair == true) await AuthService().sair();
  }

  @override
  Widget build(BuildContext context) {
    // Cabeçalho escuro → ícones da barra de status em branco.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: StreamBuilder<Map<String, Estadia>>(
          stream: _hoje,
          builder: (context, snap) {
            final estadias = snap.data?.values.toList() ?? [];
            final presentes =
                estadias.where((e) => e.situacao == SituacaoPet.presente).length;
            final sairam =
                estadias.where((e) => e.situacao == SituacaoPet.saiu).length;
            final recentes = [...estadias]
              ..sort((a, b) => (b.atualizadoEm ?? DateTime(0))
                  .compareTo(a.atualizadoEm ?? DateTime(0)));
            void abrirChamada() => _abrir(ChamadaPage(usuario: widget.usuario));

            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Cabeçalho verde com as métricas do dia
                  Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: kVerdeEscuro,
                      borderRadius:
                          BorderRadius.vertical(bottom: Radius.circular(28)),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 12, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Olá, ${widget.usuario.nome}!',
                                        style: const TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Painel Admin · ${formatarDataExtenso(DateTime.now())}',
                                        style: const TextStyle(
                                            fontSize: 14, color: kVerdeClaro),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Sair',
                                  onPressed: _confirmarSaida,
                                  style: IconButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.14),
                                    minimumSize: const Size(48, 48),
                                  ),
                                  icon: const Icon(Icons.logout,
                                      color: Colors.white),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Row(
                                children: [
                                  _MetricCard(
                                    icon: Icons.pets,
                                    label: 'Presentes agora',
                                    valor: snap.hasData ? '$presentes' : '—',
                                    onTap: abrirChamada,
                                  ),
                                  const SizedBox(width: 12),
                                  _MetricCard(
                                    icon: Icons.home_outlined,
                                    label: 'Já saíram',
                                    valor: snap.hasData ? '$sairam' : '—',
                                    onTap: abrirChamada,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 28),
                        const _Titulo('Ações rápidas'),
                        const SizedBox(height: 12),
                        _ActionButton(
                          icon: Icons.fact_check_outlined,
                          label: 'Chamada do dia',
                          descricao: 'Check-in, refeições e check-out',
                          cor: kVerdeTexto,
                          onTap: abrirChamada,
                        ),
                        const SizedBox(height: 12),
                        _ActionButton(
                          icon: Icons.person_add_alt_1,
                          label: 'Cadastro Tutor/Pet',
                          descricao: 'Novo tutor ou novo pet',
                          cor: kLaranjaTexto,
                          onTap: () => _abrir(const CadastroPage()),
                        ),
                        const SizedBox(height: 12),
                        _ActionButton(
                          icon: Icons.list_alt,
                          label: 'Pets e Tutores',
                          descricao: 'Buscar, ver detalhes e editar',
                          cor: kAzulTexto,
                          onTap: () => _abrir(const BuscaPage()),
                        ),
                        const SizedBox(height: 28),
                        const _Titulo('Atividade de hoje'),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: kBorda, width: 1.5),
                          ),
                          child: snap.hasError
                              ? Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text('Erro: ${snap.error}',
                                      style: const TextStyle(color: kVermelho)),
                                )
                              : recentes.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.all(14),
                                      child: Center(
                                        child: Text(
                                          'Nenhuma atividade hoje.',
                                          style: TextStyle(
                                              color: kTextoSec, fontSize: 14),
                                        ),
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (final (i, e)
                                            in recentes.take(10).indexed) ...[
                                          if (i > 0)
                                            const Divider(
                                                height: 1, color: kBorda),
                                          _LinhaAtividade(estadia: e),
                                        ],
                                      ],
                                    ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Text(
        texto,
        style: const TextStyle(
            fontSize: 17, fontWeight: FontWeight.w700, color: kTexto),
      );
}

// ─────────────────────────────────────────
// Linha de atividade
// ─────────────────────────────────────────

class _LinhaAtividade extends StatelessWidget {
  final Estadia estadia;
  const _LinhaAtividade({required this.estadia});

  @override
  Widget build(BuildContext context) {
    final e = estadia;
    final (icone, cor, texto) = switch (e.ultimaAcao) {
      'checkout' => (Icons.logout, kAzulTexto, 'saiu'),
      kRefeicaoAlmoco => (
          Icons.restaurant,
          kLaranjaTexto,
          'almoço: ${kStatusAlimentacaoOpcoes[e.refeicoes[kRefeicaoAlmoco]] ?? '-'}'
        ),
      kRefeicaoJanta => (
          Icons.restaurant,
          kLaranjaTexto,
          'janta: ${kStatusAlimentacaoOpcoes[e.refeicoes[kRefeicaoJanta]] ?? '-'}'
        ),
      _ => (Icons.login, kVerdeTexto, 'chegou'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icone, color: cor, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: e.nomePet,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: ' $texto'),
              if (e.registradoPor.isNotEmpty)
                TextSpan(
                    text: ' · ${e.registradoPor}',
                    style: const TextStyle(color: kTextoSec)),
            ]),
            style: const TextStyle(fontSize: 15, color: kTexto),
          ),
        ),
        Text(formatarHora(e.atualizadoEm),
            style: const TextStyle(
                fontSize: 13,
                color: kTextoSec,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

// ─────────────────────────────────────────
// Card de métrica (dentro do cabeçalho verde)
// ─────────────────────────────────────────

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String valor;
  final VoidCallback? onTap;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.valor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: kVerdeClaro, size: 22),
                const SizedBox(height: 8),
                Text(
                  valor,
                  style: const TextStyle(
                    fontSize: 34,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                      fontSize: 14,
                      color: kVerdeClaro,
                      fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// Botão de ação rápida
// ─────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String descricao;
  final Color cor;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.descricao,
    required this.cor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borda = BorderRadius.circular(16);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: borda,
        side: const BorderSide(color: kBorda, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: borda,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: cor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: kTexto,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      descricao,
                      style: const TextStyle(fontSize: 13.5, color: kTextoSec),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: kTextoSec),
            ],
          ),
        ),
      ),
    );
  }
}
