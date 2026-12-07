import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'chamada_service.dart';
import 'cloudinary_service.dart';
import 'constantes.dart';
import 'pet_service.dart';

// ─────────────────────────────────────────
// Listagem — 2 tipos (diagrama):
//   • Por pet   (1/1): cada pet com seu tutor
//   • Por tutor (1/N): cada tutor com todos os seus pets
// A busca ignora maiúsculas e acentos e acha no meio do nome.
// ─────────────────────────────────────────

enum _Modo { porPet, porTutor }

class BuscaPage extends StatefulWidget {
  const BuscaPage({super.key});

  @override
  State<BuscaPage> createState() => _BuscaPageState();
}

class _BuscaPageState extends State<BuscaPage> {
  final _service = PetService();
  final _controller = TextEditingController();

  List<PetInfo> _pets = [];
  List<TutorInfo> _tutores = [];
  bool _carregando = true;
  String? _erro;
  _Modo _modo = _Modo.porPet;
  bool _mostrarInativos = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final dados = await _service.carregarTudo();
      if (!mounted) return;
      setState(() {
        _pets = dados.pets;
        _tutores = dados.tutores;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = '$e';
        _carregando = false;
      });
    }
  }

  Future<void> _abrirPet(PetInfo pet) async {
    final mudou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PetDetalhePage(pet: pet)),
    );
    if (mudou == true) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final termo = normalizar(_controller.text);
    final pets = _pets
        .where((p) => _mostrarInativos || p.isAtivo)
        .where((p) =>
            termo.isEmpty ||
            p.nomeNormalizado.contains(termo) ||
            p.tutorNormalizado.contains(termo))
        .toList();

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text('Listagem',
            style:
                TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _carregar,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(children: [
              TextField(
                controller: _controller,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Buscar por tutor ou pet...',
                  hintStyle: const TextStyle(color: Colors.black38),
                  filled: true,
                  fillColor: kBg,
                  prefixIcon: const Icon(Icons.search, color: Colors.black38),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, color: Colors.black38),
                          onPressed: () => setState(_controller.clear),
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: SegmentedButton<_Modo>(
                    segments: const [
                      ButtonSegment(
                          value: _Modo.porPet,
                          icon: Icon(Icons.pets),
                          label: Text('Por pet')),
                      ButtonSegment(
                          value: _Modo.porTutor,
                          icon: Icon(Icons.person),
                          label: Text('Por tutor')),
                    ],
                    selected: {_modo},
                    onSelectionChanged: (s) => setState(() => _modo = s.first),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Inativos'),
                  selected: _mostrarInativos,
                  onSelected: (v) => setState(() => _mostrarInativos = v),
                ),
              ]),
            ]),
          ),
          Expanded(child: _resultado(pets, termo)),
        ],
      ),
    );
  }

  Widget _resultado(List<PetInfo> pets, String termo) {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator(color: kGreen));
    }
    if (_erro != null) {
      return _EstadoVazio(
          icon: Icons.cloud_off, mensagem: 'Erro ao carregar:\n$_erro');
    }

    if (_modo == _Modo.porPet) {
      if (pets.isEmpty) {
        return const _EstadoVazio(
            icon: Icons.sentiment_dissatisfied_outlined,
            mensagem: 'Nenhum pet encontrado');
      }
      return RefreshIndicator(
        onRefresh: _carregar,
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: pets.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) =>
              _PetCard(pet: pets[i], onTap: () => _abrirPet(pets[i])),
        ),
      );
    }

    // Por tutor: tutores cujo nome bate, ou que têm algum pet que bate.
    final petsPorTutor = <String, List<PetInfo>>{};
    for (final p in pets) {
      for (final id in [p.tutorId, ...p.outrosTutores.map((o) => o.tutorId)]) {
        petsPorTutor.putIfAbsent(id, () => []).add(p);
      }
    }
    final tutores = _tutores
        .where((t) => _mostrarInativos || t.isAtivo)
        .where((t) =>
            termo.isEmpty ||
            normalizar(t.nome).contains(termo) ||
            petsPorTutor.containsKey(t.id))
        .toList();

    if (tutores.isEmpty) {
      return const _EstadoVazio(
          icon: Icons.sentiment_dissatisfied_outlined,
          mensagem: 'Nenhum tutor encontrado');
    }
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: tutores.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final t = tutores[i];
          // Se o tutor bateu pelo nome, mostra todos os pets dele.
          final petsDoTutor = normalizar(t.nome).contains(termo)
              ? _pets
                  .where((p) =>
                      p.pertenceA(t.id) && (_mostrarInativos || p.isAtivo))
                  .toList()
              : petsPorTutor[t.id] ?? [];
          return _TutorCard(
              tutor: t, pets: petsDoTutor, onTapPet: _abrirPet);
        },
      ),
    );
  }
}

// ─────────────────────────────────────────
// PetDetalhePage — visualização, edição e histórico
// ─────────────────────────────────────────

class PetDetalhePage extends StatefulWidget {
  final PetInfo pet;

  const PetDetalhePage({super.key, required this.pet});

  @override
  State<PetDetalhePage> createState() => _PetDetalhePageState();
}

class _PetDetalhePageState extends State<PetDetalhePage> {
  final _service = PetService();
  late String _plano;
  late String _alimentacao;
  late bool _ativo;
  bool _salvando = false;
  bool _alterou = false;
  late Future<List<Estadia>> _historico;
  late String _foto;
  File? _fotoLocal; // prévia enquanto envia
  bool _enviandoFoto = false;

  @override
  void initState() {
    super.initState();
    _foto = widget.pet.foto;
    _plano = widget.pet.plano;
    _alimentacao = widget.pet.alimentacao;
    _ativo = widget.pet.ativo == kAtivo;
    _historico = ChamadaService().historicoDoPet(widget.pet.path);
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      await _service.atualizarPet(
        petPath: widget.pet.path,
        plano: _plano,
        alimentacao: _alimentacao,
        ativo: _ativo ? kAtivo : kInativo,
        planoMudou: _plano != widget.pet.plano,
      );
      _alterou = true;
      if (mounted) mostrarSnack(context, 'Atualizado com sucesso!');
    } catch (e) {
      if (mounted) mostrarSnack(context, 'Erro ao atualizar: $e', erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _trocarFoto() async {
    final origem = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined, color: kTexto),
            title: const Text('Tirar foto agora'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: kTexto),
            title: const Text('Escolher da galeria'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (origem == null || !mounted) return;

    // Já reduz no aparelho: foto leve para carregar rápido nas listas.
    final XFile? escolhida;
    try {
      escolhida = await ImagePicker().pickImage(
          source: origem, maxWidth: 1080, maxHeight: 1080, imageQuality: 80);
    } catch (e) {
      if (mounted) mostrarSnack(context, 'Não foi possível abrir: $e', erro: true);
      return;
    }
    if (escolhida == null || !mounted) return;

    final arquivo = File(escolhida.path);
    setState(() {
      _fotoLocal = arquivo;
      _enviandoFoto = true;
    });
    try {
      final url = await CloudinaryService().uploadImagem(arquivo);
      if (url == null) throw 'falha no envio da imagem';
      await _service.atualizarFoto(petPath: widget.pet.path, fotoUrl: url);
      _alterou = true;
      if (!mounted) return;
      setState(() => _foto = url);
      mostrarSnack(context, 'Foto atualizada!');
    } catch (e) {
      if (mounted) mostrarSnack(context, 'Erro ao trocar a foto: $e', erro: true);
    } finally {
      if (mounted) {
        setState(() {
          _fotoLocal = null;
          _enviandoFoto = false;
        });
      }
    }
  }

  Widget _areaFoto() {
    final Widget imagem;
    if (_fotoLocal != null) {
      imagem = Image.file(_fotoLocal!,
          width: double.infinity, height: 200, fit: BoxFit.cover);
    } else if (_foto.isNotEmpty) {
      imagem = Image.network(_foto,
          width: double.infinity,
          height: 200,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _FotoPlaceholderGrande());
    } else {
      imagem = const _FotoPlaceholderGrande();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(children: [
        imagem,
        if (_enviandoFoto)
          Positioned.fill(
            child: Container(
              color: Colors.black45,
              alignment: Alignment.center,
              child: const Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 10),
                Text('Enviando foto...',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        Positioned(
          right: 12,
          bottom: 12,
          child: FilledButton.icon(
            onPressed: _enviandoFoto ? null : _trocarFoto,
            style: FilledButton.styleFrom(
              backgroundColor: kVerdeEscuro,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.photo_camera_outlined, size: 20),
            label: Text(_foto.isEmpty ? 'Adicionar foto' : 'Trocar foto'),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.pet;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _alterou);
      },
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          title: Text(r.nomePet,
              style: const TextStyle(
                  color: Colors.black87, fontWeight: FontWeight.w600)),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Foto (toque em "Trocar foto" → câmera ou galeria)
              _areaFoto(),

              const SizedBox(height: 20),

              // Infos fixas
              _CardInfo(children: [
                _InfoRow(
                    icon: Icons.pets, cor: kGreen, label: 'Pet', valor: r.nomePet),
                const Divider(height: 24),
                _InfoRow(
                    icon: Icons.person,
                    cor: kOrange,
                    label: r.outrosTutores.isEmpty ? 'Tutor' : 'Tutores',
                    valor: r.tutorAtivo == kAtivo
                        ? r.tutoresTexto
                        : '${r.tutoresTexto} (inativo)'),
                if (r.telefones.isNotEmpty) ...[
                  const Divider(height: 24),
                  _InfoRow(
                      icon: Icons.phone,
                      cor: kAzul,
                      label: r.telefones.length > 1
                          ? 'Telefones dos tutores'
                          : 'Telefone do tutor',
                      valor: r.telefones.join('  ·  ')),
                ],
                if ([r.raca, r.porte, r.sexo].any((s) => s.isNotEmpty)) ...[
                  const Divider(height: 24),
                  _InfoRow(
                      icon: Icons.info_outline,
                      cor: Colors.black45,
                      label: 'Raça · Porte · Sexo',
                      valor: [r.raca, r.porte, r.sexo]
                          .where((s) => s.isNotEmpty)
                          .join(' · ')),
                ],
                if (r.obs.isNotEmpty) ...[
                  const Divider(height: 24),
                  _InfoRow(
                      icon: Icons.warning_amber_rounded,
                      cor: kVermelho,
                      label: 'Observação',
                      valor: r.obs),
                ],
                if (r.planos.length > 1) ...[
                  const Divider(height: 24),
                  _InfoRow(
                      icon: Icons.event_repeat,
                      cor: kOrange,
                      label: 'Planos no SistemaPet',
                      valor: r.planoTexto),
                ],
                if (r.sistemapetId.isNotEmpty) ...[
                  const Divider(height: 24),
                  _InfoRow(
                      icon: Icons.sync,
                      cor: Colors.black38,
                      label: 'Código no SistemaPet',
                      valor: r.sistemapetId),
                ],
              ]),

              const SizedBox(height: 20),

              // Campos editáveis
              const _SectionHeader(
                  label: 'Informações editáveis',
                  cor: kOrange,
                  icon: Icons.edit_outlined),
              const SizedBox(height: 14),

              _CardInfo(children: [
                _LabelDropdown(
                  label: 'Plano',
                  semValorMsg: 'Nenhum plano definido',
                  valor: _plano.isNotEmpty ? _plano : null,
                  opcoes: [
                    for (final p in kPlanos) (p, p),
                    // Plano antigo/fora da lista continua aparecendo.
                    if (_plano.isNotEmpty && !kPlanos.contains(_plano))
                      (_plano, _plano),
                    ('', 'Sem plano (sai da chamada)'),
                  ],
                  onChanged: (v) => setState(() => _plano = v),
                ),
                const Divider(height: 24),
                _LabelDropdown(
                  label: 'Alimentação',
                  semValorMsg: 'Não informada',
                  valor: _alimentacao.isNotEmpty ? _alimentacao : null,
                  opcoes: [
                    for (final e in kAlimentacaoOpcoes.entries) (e.key, e.value)
                  ],
                  onChanged: (v) => setState(() => _alimentacao = v),
                ),
                const Divider(height: 24),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pet ativo',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  subtitle: const Text(
                      'Inativos não aparecem na chamada do dia',
                      style: TextStyle(fontSize: 12)),
                  value: _ativo,
                  activeThumbColor: kGreen,
                  onChanged: (v) => setState(() => _ativo = v),
                ),
              ]),

              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _salvando ? null : _salvar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: _salvando
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('Salvar alterações',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ),

              const SizedBox(height: 28),

              // Histórico de estadias (vem da chamada diária)
              const _SectionHeader(
                  label: 'Últimas estadias',
                  cor: kGreen,
                  icon: Icons.history),
              const SizedBox(height: 14),
              FutureBuilder<List<Estadia>>(
                future: _historico,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(
                        child: CircularProgressIndicator(color: kGreen));
                  }
                  if (snap.hasError) {
                    return Text('Erro: ${snap.error}',
                        style: const TextStyle(color: Colors.redAccent));
                  }
                  final lista = snap.data ?? [];
                  if (lista.isEmpty) {
                    return const _CardInfo(children: [
                      Text('Nenhuma estadia registrada ainda.',
                          style: TextStyle(color: Colors.black38)),
                    ]);
                  }
                  return _CardInfo(children: [
                    for (final e in lista) _LinhaHistorico(estadia: e),
                  ]);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// Widgets auxiliares
// ─────────────────────────────────────────

class _LinhaHistorico extends StatelessWidget {
  final Estadia estadia;
  const _LinhaHistorico({required this.estadia});

  @override
  Widget build(BuildContext context) {
    final e = estadia;
    final data = DateTime.tryParse(e.data);
    final refeicoes = e.refeicoes.entries
        .map((r) =>
            '${kRefeicaoNomes[r.key]}: ${kStatusAlimentacaoOpcoes[r.value] ?? '-'}')
        .join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(data == null ? e.data : formatarData(data),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${formatarHora(e.entrada)} → '
                    '${e.saida == null ? 'sem saída' : formatarHora(e.saida)}',
                    style: const TextStyle(fontSize: 13)),
                if (refeicoes.isNotEmpty)
                  Text(refeicoes,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.black45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TutorCard extends StatelessWidget {
  final TutorInfo tutor;
  final List<PetInfo> pets;
  final ValueChanged<PetInfo> onTapPet;

  const _TutorCard(
      {required this.tutor, required this.pets, required this.onTapPet});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.person, color: kOrange, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tutor.nome,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Text('${pets.length} pet${pets.length == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 12, color: Colors.black45)),
            if (!tutor.isAtivo) ...[
              const SizedBox(width: 6),
              const Text('(inativo)',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ]),
          if (pets.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8, left: 28),
              child: Text('Nenhum pet cadastrado',
                  style: TextStyle(fontSize: 13, color: Colors.black38)),
            ),
          for (final p in pets)
            InkWell(
              onTap: () => onTapPet(p),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 0, 0),
                child: Row(children: [
                  _Foto(url: p.foto, tamanho: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(p.nomePet,
                        style: TextStyle(
                            fontSize: 15,
                            color: p.isAtivo ? Colors.black87 : Colors.grey)),
                  ),
                  if (p.plano.isNotEmpty) _Badge(texto: p.plano, cor: kOrange),
                  const Icon(Icons.chevron_right, color: Colors.black26),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

class _PetCard extends StatelessWidget {
  final PetInfo pet;
  final VoidCallback onTap;

  const _PetCard({required this.pet, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final r = pet;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))
          ],
        ),
        child: Row(
          children: [
            _Foto(url: r.foto, tamanho: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.nomePet,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87)),
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.person_outline,
                        size: 13, color: Colors.black38),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(r.tutoresTexto,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, color: Colors.black54)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, children: [
                    if (r.plano.isNotEmpty) _Badge(texto: r.plano, cor: kOrange),
                    _Badge(
                        texto: r.isAtivo ? 'Ativo' : 'Inativo',
                        cor: r.isAtivo ? kGreen : Colors.grey),
                  ]),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.black26),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String texto;
  final Color cor;
  const _Badge({required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(texto,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w500, color: cor)),
    );
  }
}

class _Foto extends StatelessWidget {
  final String url;
  final double tamanho;
  const _Foto({required this.url, required this.tamanho});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: tamanho,
      height: tamanho,
      color: kBg,
      child: Icon(Icons.pets, color: Colors.black26, size: tamanho * 0.45),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: url.isNotEmpty
          ? Image.network(url,
              width: tamanho,
              height: tamanho,
              fit: BoxFit.cover,
              cacheWidth: (tamanho * 3).round(),
              errorBuilder: (_, _, _) => placeholder)
          : placeholder,
    );
  }
}

class _LabelDropdown extends StatelessWidget {
  final String label;
  final String semValorMsg;
  final String? valor; // código/valor salvo
  final List<(String, String)> opcoes; // (valor, rótulo)
  final ValueChanged<String> onChanged;

  const _LabelDropdown({
    required this.label,
    required this.semValorMsg,
    required this.valor,
    required this.opcoes,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final atual = opcoes.where((o) => o.$1 == valor).firstOrNull;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 11, color: Colors.black38)),
              const SizedBox(height: 2),
              Text(
                atual?.$2 ?? semValorMsg,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: atual != null ? Colors.black87 : Colors.black38),
              ),
            ],
          ),
        ),
        DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            hint: const Text('Alterar',
                style: TextStyle(fontSize: 13, color: Colors.black38)),
            value: atual?.$1,
            items: [
              for (final o in opcoes)
                DropdownMenuItem(value: o.$1, child: Text(o.$2)),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ],
    );
  }
}

class _CardInfo extends StatelessWidget {
  final List<Widget> children;
  const _CardInfo({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))
        ],
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Color cor;
  final String label;
  final String valor;

  const _InfoRow(
      {required this.icon,
      required this.cor,
      required this.label,
      required this.valor});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: cor, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 11, color: Colors.black38)),
              Text(valor,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.black87)),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final Color cor;
  final IconData icon;

  const _SectionHeader(
      {required this.label, required this.cor, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: cor, size: 18),
        ),
        const SizedBox(width: 10),
        Text(label,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, color: cor)),
      ],
    );
  }
}

class _EstadoVazio extends StatelessWidget {
  final IconData icon;
  final String mensagem;

  const _EstadoVazio({required this.icon, required this.mensagem});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Colors.black12),
          const SizedBox(height: 12),
          Text(mensagem,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.black38)),
        ],
      ),
    );
  }
}

class _FotoPlaceholderGrande extends StatelessWidget {
  const _FotoPlaceholderGrande();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 200,
      decoration: BoxDecoration(
        color: kBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.pets, color: Colors.black26, size: 56),
    );
  }
}
