import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'auth_service.dart';
import 'chamada_service.dart';
import 'constantes.dart';
import 'pet_service.dart';
import 'voz_comando.dart';

// ─────────────────────────────────────────
// Chamada do dia — check-in, refeições e check-out
//
// Feita para o funcionário usar com uma mão: cards grandes, um botão
// "Chegou" em cada pet e um microfone para falar "Ragnar chegou",
// "Thor comeu metade do almoço", "Mel saiu".
// ─────────────────────────────────────────

enum _Filtro { todos, aguardando, presentes, sairam }

class ChamadaPage extends StatefulWidget {
  final Usuario usuario;

  /// true quando é a tela inicial do funcionário (mostra o botão Sair).
  final bool telaInicial;

  const ChamadaPage({super.key, required this.usuario, this.telaInicial = false});

  @override
  State<ChamadaPage> createState() => _ChamadaPageState();
}

class _ChamadaPageState extends State<ChamadaPage> {
  final _petService = PetService();
  final _chamada = ChamadaService();
  final _busca = TextEditingController();
  final _estadias = ValueNotifier<Map<String, Estadia>>({});

  List<PetInfo> _pets = [];
  bool _carregandoPets = true;
  String? _erroPets;
  _Filtro _filtro = _Filtro.todos;

  late String _hoje;
  StreamSubscription<Map<String, Estadia>>? _sub;
  Timer? _relogio;

  // Voz
  final _speech = SpeechToText();
  bool _vozIniciada = false;
  bool _vozDisponivel = false;
  bool _ouvindo = false;
  String _parcial = '';
  String? _localePt;

  @override
  void initState() {
    super.initState();
    _hoje = dataId(DateTime.now());
    _assinarDia();
    _carregarPets();
    // Se o app ficar aberto depois da meia-noite, troca para o novo dia.
    _relogio = Timer.periodic(const Duration(minutes: 1), (_) {
      final agora = dataId(DateTime.now());
      if (agora != _hoje && mounted) {
        setState(() => _hoje = agora);
        _assinarDia();
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _relogio?.cancel();
    _busca.dispose();
    _estadias.dispose();
    _speech.cancel();
    super.dispose();
  }

  void _assinarDia() {
    _sub?.cancel();
    _estadias.value = {};
    _sub = _chamada.estadiasDoDia(_hoje).listen(
          (mapa) => _estadias.value = mapa,
          onError: (e) {
            if (mounted) mostrarSnack(context, 'Erro na chamada: $e', erro: true);
          },
        );
  }

  Future<void> _carregarPets() async {
    setState(() {
      _carregandoPets = true;
      _erroPets = null;
    });
    try {
      final dados = await _petService.carregarTudo();
      if (!mounted) return;
      setState(() {
        _pets = dados.pets.where((p) => p.isAtivo).toList();
        _carregandoPets = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erroPets = '$e';
        _carregandoPets = false;
      });
    }
  }

  /// Quem entra na chamada: pets com plano + quem já teve entrada hoje
  /// (ex.: avulso que chegou pela busca ou pelo microfone).
  List<PetInfo> _petsDoDia(Map<String, Estadia> mapa) =>
      _pets.where((p) => p.temPlano || mapa.containsKey(p.path)).toList();

  SituacaoPet _situacao(PetInfo pet) =>
      _estadias.value[pet.path]?.situacao ?? SituacaoPet.aguardando;

  // ── Ações ────────────────────────────────

  Future<void> _executar(PetInfo pet, AcaoVoz acao,
      {String? refeicao, String? status}) async {
    final estadia = _estadias.value[pet.path];
    final anterior = estadia?.bruto;
    String msg;

    switch (acao) {
      case AcaoVoz.checkIn:
        if (estadia?.situacao == SituacaoPet.presente) {
          mostrarSnack(context, '${pet.nomePet} já está presente.');
          return;
        }
        msg = '${pet.nomePet}: check-in às ${formatarHora(DateTime.now())}';
        break;
      case AcaoVoz.checkOut:
        if (estadia == null) {
          mostrarSnack(context, '${pet.nomePet} não fez check-in hoje.',
              erro: true);
          return;
        }
        if (estadia.situacao == SituacaoPet.saiu) {
          mostrarSnack(context, '${pet.nomePet} já saiu.');
          return;
        }
        msg = '${pet.nomePet}: check-out às ${formatarHora(DateTime.now())}';
        break;
      case AcaoVoz.refeicao:
        if (estadia == null) {
          mostrarSnack(context,
              'Faça o check-in de ${pet.nomePet} antes de registrar refeição.',
              erro: true);
          return;
        }
        final opcoes = refeicoesDoPet(pet.alimentacao);
        if (refeicao == null) {
          if (opcoes.isEmpty) {
            mostrarSnack(context, '${pet.nomePet} não come na creche.',
                erro: true);
            return;
          }
          refeicao = opcoes.length == 1
              ? opcoes.first
              : (DateTime.now().hour < 15 ? kRefeicaoAlmoco : kRefeicaoJanta);
        }
        msg = '${pet.nomePet}: ${kRefeicaoNomes[refeicao]} — '
            '${kStatusAlimentacaoOpcoes[status]}';
        break;
    }

    try {
      switch (acao) {
        case AcaoVoz.checkIn:
          await _chamada.checkIn(pet, _hoje, widget.usuario);
        case AcaoVoz.checkOut:
          await _chamada.checkOut(pet, _hoje, widget.usuario);
        case AcaoVoz.refeicao:
          await _chamada.registrarRefeicao(
              pet, _hoje, refeicao!, status!, widget.usuario);
      }
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      mostrarSnack(
        context,
        msg,
        acao: SnackBarAction(
          label: 'DESFAZER',
          textColor: Colors.white,
          onPressed: () => _chamada.restaurar(pet, _hoje, anterior),
        ),
      );
    } catch (e) {
      if (mounted) mostrarSnack(context, 'Erro ao registrar: $e', erro: true);
    }
  }

  // ── Voz ──────────────────────────────────

  Future<void> _alternarVoz() async {
    if (_ouvindo) {
      await _speech.stop();
      return;
    }
    if (!_vozIniciada) {
      _vozIniciada = true;
      _vozDisponivel = await _speech.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _ouvindo = false);
          }
        },
        onError: (e) {
          if (!mounted) return;
          setState(() => _ouvindo = false);
          if (e.errorMsg != 'error_no_match' &&
              e.errorMsg != 'error_speech_timeout') {
            mostrarSnack(context, 'Erro no microfone: ${e.errorMsg}', erro: true);
          } else {
            mostrarSnack(context, 'Não ouvi nada. Toque e fale de novo.');
          }
        },
      );
      if (_vozDisponivel) {
        final locales = await _speech.locales();
        final pt = locales.where((l) => l.localeId.toLowerCase().startsWith('pt'));
        _localePt = pt.isEmpty
            ? null
            : pt
                .firstWhere(
                  (l) => l.localeId.toLowerCase().contains('br'),
                  orElse: () => pt.first,
                )
                .localeId;
      }
    }
    if (!mounted) return;
    if (!_vozDisponivel) {
      mostrarSnack(context,
          'Reconhecimento de voz indisponível. Verifique a permissão do microfone.',
          erro: true);
      return;
    }

    setState(() {
      _ouvindo = true;
      _parcial = '';
    });
    await _speech.listen(
      onResult: (r) {
        if (!mounted) return;
        setState(() => _parcial = r.recognizedWords);
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
          _processarFala(r.recognizedWords);
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: _localePt,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
        // Ajuda o reconhecedor a acertar os nomes dos pets.
        contextualPhrases: _pets.map((p) => p.nomePet).toList(),
      ),
    );
  }

  Future<void> _processarFala(String fala) async {
    if (!mounted) return;
    final cmd = interpretarComando(fala, _pets);

    if (cmd.candidatos.isEmpty) {
      mostrarSnack(context, 'Não encontrei o pet em: "$fala"', erro: true);
      return;
    }

    var pet = cmd.pet;
    pet ??= await _escolherPet(cmd.candidatos, fala);
    if (pet == null || !mounted) return;

    if (cmd.acao == null) {
      _abrirAcoes(pet);
    } else {
      await _executar(pet, cmd.acao!,
          refeicao: cmd.refeicao, status: cmd.statusRefeicao);
    }
  }

  Future<PetInfo?> _escolherPet(List<PetInfo> candidatos, String fala) {
    return showDialog<PetInfo>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Qual pet?\n"$fala"', style: const TextStyle(fontSize: 17)),
        children: [
          for (final p in candidatos)
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              onPressed: () => Navigator.pop(ctx, p),
              child: Row(children: [
                _FotoPet(url: p.foto, tamanho: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${p.nomePet}\nTutor: ${p.tutoresTexto}',
                      style: const TextStyle(fontSize: 15)),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  // ── Folha de ações do pet ────────────────

  void _abrirAcoes(PetInfo pet) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => ValueListenableBuilder<Map<String, Estadia>>(
        valueListenable: _estadias,
        builder: (ctx, mapa, _) {
          final e = mapa[pet.path];
          final situacao = e?.situacao ?? SituacaoPet.aguardando;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: Colors.black12,
                          borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    _FotoPet(url: pet.foto, tamanho: 64),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(pet.nomePet,
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.bold)),
                          Text('Tutor: ${pet.tutoresTexto}',
                              style: const TextStyle(
                                  fontSize: 14, color: Colors.black54)),
                          if (pet.plano.isNotEmpty)
                            Text('Plano: ${pet.planoTexto}',
                                style: const TextStyle(
                                    fontSize: 13, color: Colors.black45)),
                          if (pet.obs.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('⚠ ${pet.obs}',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: kVermelho,
                                      fontWeight: FontWeight.w600)),
                            ),
                        ],
                      ),
                    ),
                    _ChipSituacao(situacao: situacao, estadia: e),
                  ]),
                  const SizedBox(height: 20),

                  if (situacao != SituacaoPet.presente)
                    _BotaoGrande(
                      icone: Icons.login,
                      texto: situacao == SituacaoPet.saiu
                          ? 'VOLTOU — NOVA ENTRADA'
                          : 'CHEGOU — CHECK-IN',
                      cor: kGreen,
                      onTap: () {
                        Navigator.pop(ctx);
                        _executar(pet, AcaoVoz.checkIn);
                      },
                    ),

                  if (e != null) ...[
                    for (final r in refeicoesDoPet(pet.alimentacao)) ...[
                      const SizedBox(height: 14),
                      Text(kRefeicaoNomes[r]!,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Row(children: [
                        for (final op in const [
                          ('1', 'Comeu', kGreen, Icons.check_circle),
                          ('3', 'Parcial', kOrange, Icons.timelapse),
                          ('2', 'Não comeu', kVermelho, Icons.cancel),
                        ]) ...[
                          Expanded(
                            child: _BotaoRefeicao(
                              texto: op.$2,
                              cor: op.$3,
                              icone: op.$4,
                              selecionado: e.refeicoes[r] == op.$1,
                              onTap: () => _executar(pet, AcaoVoz.refeicao,
                                  refeicao: r, status: op.$1),
                            ),
                          ),
                          if (op.$1 != '2') const SizedBox(width: 8),
                        ],
                      ]),
                    ],
                    if (pet.alimentacao == '4') ...[
                      const SizedBox(height: 14),
                      const Text('Não come na creche.',
                          style: TextStyle(color: Colors.black45)),
                    ],
                  ],

                  if (situacao == SituacaoPet.presente) ...[
                    const SizedBox(height: 22),
                    _BotaoGrande(
                      icone: Icons.logout,
                      texto: 'SAIU — CHECK-OUT',
                      cor: kVermelho,
                      onTap: () {
                        Navigator.pop(ctx);
                        _executar(pet, AcaoVoz.checkOut);
                      },
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Exportar (integração com o outro sistema) ──

  Future<void> _copiarCsv() async {
    final mapa = _estadias.value;
    String ref(Estadia? e, String r) =>
        kStatusAlimentacaoOpcoes[e?.refeicoes[r]] ?? '';
    final linhas = <String>[
      'data;cod_sistemapet;pet;tutor;plano;situacao;entrada;saida;almoco;janta;registrado_por',
      for (final p in _petsDoDia(mapa))
        () {
          final e = mapa[p.path];
          final sit = switch (e?.situacao) {
            SituacaoPet.presente => 'Presente',
            SituacaoPet.saiu => 'Saiu',
            _ => 'Ausente',
          };
          return [
            formatarData(DateTime.parse(_hoje)),
            p.sistemapetId,
            p.nomePet,
            p.tutoresTexto,
            p.planoTexto,
            sit,
            e == null ? '' : formatarHora(e.entrada),
            e?.saida == null ? '' : formatarHora(e!.saida),
            ref(e, kRefeicaoAlmoco),
            ref(e, kRefeicaoJanta),
            e?.registradoPor ?? '',
          ].map((c) => c.replaceAll(';', ',')).join(';');
        }(),
    ];
    await Clipboard.setData(ClipboardData(text: linhas.join('\n')));
    if (mounted) {
      mostrarSnack(context, 'Chamada copiada (CSV). Cole na planilha ou no sistema.');
    }
  }

  // ── Tela ─────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: !widget.telaInicial,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chamada do dia',
                style: TextStyle(
                    color: Colors.black87, fontWeight: FontWeight.w600)),
            Text(formatarDataExtenso(DateTime.parse(_hoje)),
                style: const TextStyle(fontSize: 13, color: Colors.black45)),
          ],
        ),
        actions: [
          if (widget.usuario.isAdmin)
            IconButton(
              tooltip: 'Copiar chamada (CSV)',
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: _copiarCsv,
            ),
          IconButton(
            tooltip: 'Atualizar lista de pets',
            icon: const Icon(Icons.refresh),
            onPressed: _carregarPets,
          ),
          if (widget.telaInicial)
            IconButton(
              tooltip: 'Sair',
              icon: const Icon(Icons.exit_to_app),
              onPressed: () => AuthService().sair(),
            ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _BotaoMicrofone(
        ouvindo: _ouvindo,
        onTap: _carregandoPets ? null : _alternarVoz,
      ),
      body: Stack(
        children: [
          ValueListenableBuilder<Map<String, Estadia>>(
            valueListenable: _estadias,
            builder: (context, mapa, _) => _conteudo(mapa),
          ),
          if (_ouvindo)
            Positioned(
              left: 16,
              right: 16,
              bottom: 120,
              child: _PainelVoz(texto: _parcial),
            ),
        ],
      ),
    );
  }

  Widget _conteudo(Map<String, Estadia> mapa) {
    if (_carregandoPets) {
      return const Center(child: CircularProgressIndicator(color: kGreen));
    }
    if (_erroPets != null) {
      return _Mensagem(
        icone: Icons.cloud_off,
        texto: 'Não foi possível carregar os pets.\n$_erroPets',
        acao: TextButton(onPressed: _carregarPets, child: const Text('Tentar de novo')),
      );
    }

    final doDia = _petsDoDia(mapa);
    final aguardando = doDia.where((p) => _situacao(p) == SituacaoPet.aguardando).length;
    final presentes = doDia.where((p) => _situacao(p) == SituacaoPet.presente).length;
    final sairam = doDia.where((p) => _situacao(p) == SituacaoPet.saiu).length;

    // Sem busca: só os pets do dia (com plano). Buscando: todos os ativos,
    // para dar entrada em quem veio sem plano (avulso).
    final termo = normalizar(_busca.text);
    final lista = (termo.isEmpty ? doDia : _pets).where((p) {
      final s = _situacao(p);
      final passaFiltro = switch (_filtro) {
        _Filtro.todos => true,
        _Filtro.aguardando => s == SituacaoPet.aguardando,
        _Filtro.presentes => s == SituacaoPet.presente,
        _Filtro.sairam => s == SituacaoPet.saiu,
      };
      return passaFiltro &&
          (termo.isEmpty ||
              p.nomeNormalizado.contains(termo) ||
              p.tutorNormalizado.contains(termo));
    }).toList();

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(children: [
            Row(children: [
              _Contador(
                  rotulo: 'Do dia',
                  valor: doDia.length,
                  cor: Colors.black54,
                  ativo: _filtro == _Filtro.todos,
                  onTap: () => setState(() => _filtro = _Filtro.todos)),
              _Contador(
                  rotulo: 'Aguardando',
                  valor: aguardando,
                  cor: kOrange,
                  ativo: _filtro == _Filtro.aguardando,
                  onTap: () => setState(() => _filtro = _Filtro.aguardando)),
              _Contador(
                  rotulo: 'Presentes',
                  valor: presentes,
                  cor: kGreen,
                  ativo: _filtro == _Filtro.presentes,
                  onTap: () => setState(() => _filtro = _Filtro.presentes)),
              _Contador(
                  rotulo: 'Saíram',
                  valor: sairam,
                  cor: kAzul,
                  ativo: _filtro == _Filtro.sairam,
                  onTap: () => setState(() => _filtro = _Filtro.sairam)),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _busca,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar pet ou tutor',
                prefixIcon: const Icon(Icons.search, color: Colors.black38),
                suffixIcon: _busca.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, color: Colors.black38),
                        onPressed: () => setState(_busca.clear),
                      ),
                filled: true,
                fillColor: kBg,
                isDense: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _carregarPets,
            child: lista.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 80),
                    _Mensagem(icone: Icons.pets, texto: 'Nenhum pet aqui.'),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 140),
                    itemCount: lista.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final pet = lista[i];
                      return _CardChamada(
                        pet: pet,
                        estadia: mapa[pet.path],
                        onTap: () => _abrirAcoes(pet),
                        onCheckIn: () => _executar(pet, AcaoVoz.checkIn),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
// Widgets
// ─────────────────────────────────────────

class _CardChamada extends StatelessWidget {
  final PetInfo pet;
  final Estadia? estadia;
  final VoidCallback onTap;
  final VoidCallback onCheckIn;

  const _CardChamada({
    required this.pet,
    required this.estadia,
    required this.onTap,
    required this.onCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final situacao = estadia?.situacao ?? SituacaoPet.aguardando;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 1,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            _FotoPet(url: pet.foto, tamanho: 60),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(pet.nomePet,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                  Text(pet.tutoresTexto,
                      style: const TextStyle(fontSize: 13, color: Colors.black54)),
                  if (pet.obs.isNotEmpty)
                    const Row(children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 14, color: kVermelho),
                      SizedBox(width: 3),
                      Text('Ver observação',
                          style: TextStyle(
                              fontSize: 12,
                              color: kVermelho,
                              fontWeight: FontWeight.w600)),
                    ]),
                  if (estadia != null && refeicoesDoPet(pet.alimentacao).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(spacing: 6, children: [
                        for (final r in refeicoesDoPet(pet.alimentacao))
                          _MiniRefeicao(
                              refeicao: r, codigo: estadia!.refeicoes[r]),
                      ]),
                    ),
                ],
              ),
            ),
            if (situacao == SituacaoPet.aguardando)
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: onCheckIn,
                  style: FilledButton.styleFrom(
                    backgroundColor: kGreen,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.login),
                  label: const Text('Chegou',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              )
            else
              _ChipSituacao(situacao: situacao, estadia: estadia),
          ]),
        ),
      ),
    );
  }
}

class _ChipSituacao extends StatelessWidget {
  final SituacaoPet situacao;
  final Estadia? estadia;
  const _ChipSituacao({required this.situacao, required this.estadia});

  @override
  Widget build(BuildContext context) {
    final (texto, cor) = switch (situacao) {
      SituacaoPet.aguardando => ('Aguardando', kOrange),
      SituacaoPet.presente => ('Entrou ${formatarHora(estadia?.entrada)}', kGreen),
      SituacaoPet.saiu => ('Saiu ${formatarHora(estadia?.saida)}', kAzul),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(texto,
          style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600, color: cor)),
    );
  }
}

class _MiniRefeicao extends StatelessWidget {
  final String refeicao;
  final String? codigo;
  const _MiniRefeicao({required this.refeicao, required this.codigo});

  @override
  Widget build(BuildContext context) {
    final (icone, cor) = switch (codigo) {
      '1' => (Icons.check_circle, kGreen),
      '2' => (Icons.cancel, kVermelho),
      '3' => (Icons.timelapse, kOrange),
      _ => (Icons.radio_button_unchecked, Colors.black26),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icone, size: 15, color: cor),
      const SizedBox(width: 3),
      Text(kRefeicaoNomes[refeicao]!,
          style: TextStyle(fontSize: 12, color: cor == Colors.black26 ? Colors.black38 : cor)),
    ]);
  }
}

class _BotaoGrande extends StatelessWidget {
  final IconData icone;
  final String texto;
  final Color cor;
  final VoidCallback onTap;
  const _BotaoGrande(
      {required this.icone,
      required this.texto,
      required this.cor,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: FilledButton.icon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: cor,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        icon: Icon(icone, size: 26),
        label: Text(texto,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

class _BotaoRefeicao extends StatelessWidget {
  final String texto;
  final Color cor;
  final IconData icone;
  final bool selecionado;
  final VoidCallback onTap;
  const _BotaoRefeicao({
    required this.texto,
    required this.cor,
    required this.icone,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selecionado ? cor : cor.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, color: selecionado ? Colors.white : cor),
              const SizedBox(height: 2),
              Text(texto,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selecionado ? Colors.white : cor)),
            ],
          ),
        ),
      ),
    );
  }
}

class _BotaoMicrofone extends StatelessWidget {
  final bool ouvindo;
  final VoidCallback? onTap;
  const _BotaoMicrofone({required this.ouvindo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 88,
      height: 88,
      child: FloatingActionButton(
        heroTag: 'microfone',
        onPressed: onTap,
        shape: const CircleBorder(),
        backgroundColor: ouvindo ? kVermelho : kVerdeEscuro,
        foregroundColor: Colors.white,
        tooltip: 'Falar: "Ragnar chegou", "Thor comeu", "Mel saiu"',
        child: Icon(ouvindo ? Icons.stop : Icons.mic, size: 42),
      ),
    );
  }
}

class _PainelVoz extends StatelessWidget {
  final String texto;
  const _PainelVoz({required this.texto});

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Row(children: [
            Icon(Icons.graphic_eq, color: kVermelho),
            SizedBox(width: 8),
            Text('Ouvindo…',
                style: TextStyle(fontWeight: FontWeight.w700, color: kVermelho)),
          ]),
          const SizedBox(height: 8),
          Text(
            texto.isEmpty
                ? 'Ex.: "Ragnar chegou", "Thor comeu metade do almoço", "Mel saiu"'
                : texto,
            style: TextStyle(
                fontSize: texto.isEmpty ? 14 : 20,
                color: texto.isEmpty ? Colors.black45 : Colors.black87),
          ),
        ]),
      ),
    );
  }
}

class _Contador extends StatelessWidget {
  final String rotulo;
  final int valor;
  final Color cor;
  final bool ativo;
  final VoidCallback onTap;
  const _Contador({
    required this.rotulo,
    required this.valor,
    required this.cor,
    required this.ativo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: ativo ? cor.withValues(alpha: 0.14) : kBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ativo ? cor : Colors.transparent, width: 1.5),
          ),
          child: Column(children: [
            Text('$valor',
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: cor)),
            Text(rotulo,
                style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ]),
        ),
      ),
    );
  }
}

class _FotoPet extends StatelessWidget {
  final String url;
  final double tamanho;
  const _FotoPet({required this.url, required this.tamanho});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: tamanho,
      height: tamanho,
      color: kBg,
      child: Icon(Icons.pets, color: Colors.black26, size: tamanho * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(tamanho * 0.22),
      child: url.isEmpty
          ? placeholder
          : Image.network(url,
              width: tamanho,
              height: tamanho,
              fit: BoxFit.cover,
              cacheWidth: (tamanho * 3).round(),
              errorBuilder: (_, _, _) => placeholder),
    );
  }
}

class _Mensagem extends StatelessWidget {
  final IconData icone;
  final String texto;
  final Widget? acao;
  const _Mensagem({required this.icone, required this.texto, this.acao});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 48, color: Colors.black12),
          const SizedBox(height: 12),
          Text(texto,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.black45)),
          ?acao,
        ]),
      ),
    );
  }
}
