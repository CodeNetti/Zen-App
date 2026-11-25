import 'package:flutter/material.dart';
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
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: StreamBuilder<Map<String, Estadia>>(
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

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Header
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Painel Admin',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Olá, ${widget.usuario.nome}!',
                              style: const TextStyle(
                                  fontSize: 14, color: Colors.black45),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Sair',
                        onPressed: _confirmarSaida,
                        icon: const CircleAvatar(
                          backgroundColor: kOrange,
                          radius: 22,
                          child: Icon(Icons.exit_to_app, color: Colors.white),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // ── Métricas do dia
                  Text(formatarDataExtenso(DateTime.now()),
                      style: const TextStyle(
                          fontSize: 13, color: Colors.black45)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _MetricCard(
                        icon: Icons.pets,
                        label: 'Presentes',
                        valor: snap.hasData ? '$presentes' : '—',
                        cor: kGreen,
                        onTap: () => _abrir(ChamadaPage(usuario: widget.usuario)),
                      ),
                      const SizedBox(width: 12),
                      _MetricCard(
                        icon: Icons.home_outlined,
                        label: 'Já saíram',
                        valor: snap.hasData ? '$sairam' : '—',
                        cor: kAzul,
                        onTap: () => _abrir(ChamadaPage(usuario: widget.usuario)),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  // ── Ações rápidas
                  const Text(
                    'Ações rápidas',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _ActionButton(
                    icon: Icons.fact_check_outlined,
                    label: 'Chamada do dia (Check-in / Check-out)',
                    cor: kGreen,
                    onTap: () => _abrir(ChamadaPage(usuario: widget.usuario)),
                  ),
                  const SizedBox(height: 10),
                  _ActionButton(
                    icon: Icons.person_add,
                    label: 'Cadastro Tutor/Pet',
                    cor: kOrange,
                    onTap: () => _abrir(const CadastroPage()),
                  ),
                  const SizedBox(height: 10),
                  _ActionButton(
                    icon: Icons.list_alt,
                    label: 'Listagem de Pets e Tutores',
                    cor: kAzul,
                    onTap: () => _abrir(const BuscaPage()),
                  ),

                  const SizedBox(height: 28),

                  // ── Atividade recente
                  const Text(
                    'Atividade de hoje',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: snap.hasError
                        ? Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text('Erro: ${snap.error}',
                                style: const TextStyle(color: Colors.redAccent)),
                          )
                        : recentes.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: Center(
                                  child: Text(
                                    'Nenhuma atividade hoje.',
                                    style: TextStyle(
                                        color: Colors.black38, fontSize: 14),
                                  ),
                                ),
                              )
                            : Column(
                                children: [
                                  for (final e in recentes.take(10))
                                    _LinhaAtividade(estadia: e),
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
      'checkout' => (Icons.logout, kAzul, 'saiu'),
      kRefeicaoAlmoco => (
          Icons.restaurant,
          kOrange,
          'almoço: ${kStatusAlimentacaoOpcoes[e.refeicoes[kRefeicaoAlmoco]] ?? '-'}'
        ),
      kRefeicaoJanta => (
          Icons.restaurant,
          kOrange,
          'janta: ${kStatusAlimentacaoOpcoes[e.refeicoes[kRefeicaoJanta]] ?? '-'}'
        ),
      _ => (Icons.login, kGreen, 'chegou'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Icon(icone, color: cor, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(
                text: e.nomePet,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            TextSpan(text: ' $texto'),
            if (e.registradoPor.isNotEmpty)
              TextSpan(
                  text: ' · ${e.registradoPor}',
                  style: const TextStyle(color: Colors.black38)),
          ])),
        ),
        Text(formatarHora(e.atualizadoEm),
            style: const TextStyle(fontSize: 12, color: Colors.black45)),
      ]),
    );
  }
}

// ─────────────────────────────────────────
// Card de métrica (topo)
// ─────────────────────────────────────────

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String valor;
  final Color cor;
  final VoidCallback? onTap;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.valor,
    required this.cor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: cor, size: 22),
              ),
              const SizedBox(height: 8),
              Text(
                valor,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: cor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.black45),
                textAlign: TextAlign.center,
              ),
            ],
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
  final Color cor;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.cor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: cor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                ),
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.black26),
          ],
        ),
      ),
    );
  }
}
