import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'constantes.dart';
import 'pet_service.dart';

// ─────────────────────────────────────────
// Serviço — Cloudinary
// ─────────────────────────────────────────

class CloudinaryService {
  static const _cloudName = 'da0v9stin';
  static const _uploadPreset = 'casapetzen-app';
  static const _url =
      'https://api.cloudinary.com/v1_1/$_cloudName/image/upload';

  Future<String?> uploadImagem(File imagem) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse(_url));
      request.fields['upload_preset'] = _uploadPreset;
      request.files.add(await http.MultipartFile.fromPath('file', imagem.path));
      final response = await request.send();
      final body = await response.stream.bytesToString();
      final json = jsonDecode(body);
      if (response.statusCode == 200) return json['secure_url'] as String;
      debugPrint('Cloudinary erro: ${json['error']?['message']}');
      return null;
    } catch (e) {
      debugPrint('Erro no upload: $e');
      return null;
    }
  }
}

// ─────────────────────────────────────────
// CadastroPage
// ─────────────────────────────────────────

class CadastroPage extends StatefulWidget {
  const CadastroPage({super.key});

  @override
  State<CadastroPage> createState() => _CadastroPageState();
}

class _CadastroPageState extends State<CadastroPage> {
  final _cloudinary = CloudinaryService();
  final _service = PetService();
  final _picker = ImagePicker();

  bool _cadastrarTutor = true;
  bool _cadastrarPet = false;

  // Tutor
  final _nomeTutorController = TextEditingController();

  // Pet
  final _nomePetController = TextEditingController();
  File? _fotoSelecionada;
  String? _fotoUrl;
  String? _planoSelecionado;
  String? _alimentacaoSelecionada;

  // Tutores existentes (para vincular pet e checar duplicados)
  List<TutorInfo> _tutores = [];
  String? _tutorSelecionadoId;

  bool _carregando = false;
  bool _loadingTutores = false;
  bool _uploadandoFoto = false;

  @override
  void initState() {
    super.initState();
    _carregarTutores();
  }

  Future<void> _carregarTutores() async {
    setState(() => _loadingTutores = true);
    try {
      final dados = await _service.carregarTudo();
      if (!mounted) return;
      setState(() => _tutores = dados.tutores.where((t) => t.isAtivo).toList());
    } catch (e) {
      if (mounted) mostrarSnack(context, 'Erro ao carregar tutores: $e', erro: true);
    } finally {
      if (mounted) setState(() => _loadingTutores = false);
    }
  }

  /// Opções do dropdown pelo id. Tutores com o mesmo nome aparecem com os
  /// nomes dos pets para a pessoa saber qual é qual.
  List<(String, String)> get _opcoesTutores {
    final contagem = <String, int>{};
    for (final t in _tutores) {
      final n = normalizar(t.nome);
      contagem[n] = (contagem[n] ?? 0) + 1;
    }
    return [
      for (final t in _tutores)
        (
          t.id,
          (contagem[normalizar(t.nome)] ?? 0) > 1
              ? '${t.nome} — ${t.pets.isEmpty ? 'sem pets' : t.pets.join(', ')}'
              : t.nome,
        ),
    ];
  }

  @override
  void dispose() {
    _nomeTutorController.dispose();
    _nomePetController.dispose();
    super.dispose();
  }

  Future<void> _selecionarFoto() async {
    final picked =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null || !mounted) return;

    final arquivo = File(picked.path);
    setState(() {
      _fotoSelecionada = arquivo;
      _uploadandoFoto = true;
      _fotoUrl = null;
    });

    final url = await _cloudinary.uploadImagem(arquivo);
    if (!mounted) return;
    setState(() {
      _fotoUrl = url;
      _uploadandoFoto = false;
    });

    if (url == null) mostrarSnack(context, 'Erro ao enviar foto.', erro: true);
  }

  Future<bool> _confirmarTutorDuplicado(String nome) async {
    final iguais =
        _tutores.where((t) => normalizar(t.nome) == normalizar(nome)).toList();
    if (iguais.isEmpty) return true;
    final pets = iguais.expand((t) => t.pets).join(', ');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tutor já cadastrado?'),
        content: Text(
            'Já existe ${iguais.length == 1 ? 'um tutor' : '${iguais.length} tutores'} '
            'chamado "$nome"${pets.isEmpty ? '' : ' (pets: $pets)'}.\n\n'
            'Se for a mesma pessoa, desmarque "Tutor" e vincule o pet ao tutor existente.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cadastrar outro')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _salvar() async {
    final nomeTutor = _nomeTutorController.text.trim();
    final nomePet = _nomePetController.text.trim();

    if (_cadastrarTutor && nomeTutor.isEmpty) {
      mostrarSnack(context, 'Informe o nome do tutor.', erro: true);
      return;
    }
    if (_cadastrarPet && nomePet.isEmpty) {
      mostrarSnack(context, 'Informe o nome do pet.', erro: true);
      return;
    }
    if (_cadastrarPet && !_cadastrarTutor && _tutorSelecionadoId == null) {
      mostrarSnack(context, 'Selecione um tutor para o pet.', erro: true);
      return;
    }
    if (_uploadandoFoto) {
      mostrarSnack(context, 'Aguarde o upload da foto.', erro: true);
      return;
    }
    if (_cadastrarTutor && !await _confirmarTutorDuplicado(nomeTutor)) return;
    if (!mounted) return;

    setState(() => _carregando = true);

    try {
      final fotoUrl = _fotoUrl ?? '';
      final plano = _planoSelecionado ?? '';
      final alimentacao = _alimentacaoSelecionada ?? '';

      if (_cadastrarTutor && _cadastrarPet) {
        await _service.salvarTutorEPet(
          nomeTutor: nomeTutor,
          nomePet: nomePet,
          fotoUrl: fotoUrl,
          plano: plano,
          alimentacao: alimentacao,
        );
      } else if (_cadastrarTutor) {
        await _service.salvarTutor(nomeTutor);
      } else if (_cadastrarPet) {
        await _service.salvarPet(
          tutorId: _tutorSelecionadoId!,
          nomePet: nomePet,
          fotoUrl: fotoUrl,
          plano: plano,
          alimentacao: alimentacao,
        );
      }

      if (!mounted) return;
      mostrarSnack(context, 'Cadastro realizado!');
      _limpar();
      _carregarTutores();
    } catch (e) {
      if (mounted) mostrarSnack(context, 'Erro ao salvar: $e', erro: true);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _limpar() {
    _nomeTutorController.clear();
    _nomePetController.clear();
    setState(() {
      _fotoSelecionada = null;
      _fotoUrl = null;
      _planoSelecionado = null;
      _alimentacaoSelecionada = null;
      _tutorSelecionadoId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text('Cadastro',
            style:
                TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Tiles de seleção
            const Text('O que deseja cadastrar?',
                style: TextStyle(fontSize: 14, color: Colors.black54)),
            const SizedBox(height: 12),
            Row(
              children: [
                _CheckTile(
                  label: 'Tutor',
                  icon: Icons.person,
                  cor: kOrange,
                  selecionado: _cadastrarTutor,
                  onTap: () =>
                      setState(() => _cadastrarTutor = !_cadastrarTutor),
                ),
                const SizedBox(width: 12),
                _CheckTile(
                  label: 'Pet',
                  icon: Icons.pets,
                  cor: kGreen,
                  selecionado: _cadastrarPet,
                  onTap: () => setState(() => _cadastrarPet = !_cadastrarPet),
                ),
              ],
            ),

            // ── Seção Tutor
            if (_cadastrarTutor) ...[
              const SizedBox(height: 28),
              const _SectionHeader(
                  label: 'Dados do Tutor', cor: kOrange, icon: Icons.person),
              const SizedBox(height: 14),
              _Campo(label: 'Nome do tutor', controller: _nomeTutorController),
            ],

            // ── Seção Pet
            if (_cadastrarPet) ...[
              const SizedBox(height: 28),
              const _SectionHeader(
                  label: 'Dados do Pet', cor: kGreen, icon: Icons.pets),
              const SizedBox(height: 14),

              // Dropdown tutor existente
              if (!_cadastrarTutor) ...[
                const Text('Vincular a tutor existente',
                    style: TextStyle(fontSize: 13, color: Colors.black54)),
                const SizedBox(height: 8),
                _loadingTutores
                    ? const Center(child: CircularProgressIndicator())
                    : _DropdownGenerico(
                        hint: 'Selecione o tutor',
                        valor: _tutorSelecionadoId,
                        opcoes: _opcoesTutores,
                        onChanged: (id) =>
                            setState(() => _tutorSelecionadoId = id),
                      ),
                const SizedBox(height: 16),
              ],

              _Campo(label: 'Nome do pet', controller: _nomePetController),
              const SizedBox(height: 16),

              // Plano (opcional)
              const Text('Plano (opcional)',
                  style: TextStyle(fontSize: 13, color: Colors.black54)),
              const SizedBox(height: 8),
              _DropdownGenerico(
                hint: 'Selecione o plano',
                valor: _planoSelecionado,
                opcoes: [for (final p in kPlanos) (p, p)],
                onChanged: (v) => setState(() => _planoSelecionado = v),
              ),
              const SizedBox(height: 16),

              // Alimentação (opcional)
              const Text('Alimentação (opcional)',
                  style: TextStyle(fontSize: 13, color: Colors.black54)),
              const SizedBox(height: 8),
              _DropdownGenerico(
                hint: 'Selecione a alimentação',
                valor: _alimentacaoSelecionada,
                opcoes: [
                  for (final e in kAlimentacaoOpcoes.entries) (e.key, e.value)
                ],
                onChanged: (v) => setState(() => _alimentacaoSelecionada = v),
              ),
              const SizedBox(height: 16),

              // Foto
              const Text('Foto do pet',
                  style: TextStyle(fontSize: 13, color: Colors.black54)),
              const SizedBox(height: 8),
              _FotoSeletor(
                fotoSelecionada: _fotoSelecionada,
                fotoUrl: _fotoUrl,
                uploadando: _uploadandoFoto,
                onSelecionar: _selecionarFoto,
              ),
            ],

            const SizedBox(height: 32),

            if (_cadastrarTutor || _cadastrarPet)
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _carregando ? null : _salvar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: _carregando
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('Salvar',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// Widgets internos
// ─────────────────────────────────────────

class _CheckTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color cor;
  final bool selecionado;
  final VoidCallback onTap;

  const _CheckTile({
    required this.label,
    required this.icon,
    required this.cor,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: selecionado ? cor.withValues(alpha: 0.1) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selecionado ? cor : Colors.black12,
              width: selecionado ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: selecionado ? cor : Colors.black38, size: 26),
              const SizedBox(height: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selecionado ? cor : Colors.black45)),
            ],
          ),
        ),
      ),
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

class _Campo extends StatelessWidget {
  final String label;
  final TextEditingController controller;

  const _Campo({required this.label, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 13, color: Colors.black54)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
      ],
    );
  }
}

/// Dropdown com (valor, rótulo) — o valor é o que vai para o banco
/// (id do tutor, código da alimentação), o rótulo é o que aparece.
class _DropdownGenerico extends StatelessWidget {
  final String hint;
  final String? valor;
  final List<(String, String)> opcoes;
  final ValueChanged<String> onChanged;

  const _DropdownGenerico({
    required this.hint,
    required this.valor,
    required this.opcoes,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final valorValido = opcoes.any((o) => o.$1 == valor) ? valor : null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          hint: Text(hint, style: const TextStyle(color: Colors.black38)),
          value: valorValido,
          items: [
            for (final o in opcoes)
              DropdownMenuItem(
                value: o.$1,
                child: Text(o.$2, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _FotoSeletor extends StatelessWidget {
  final File? fotoSelecionada;
  final String? fotoUrl;
  final bool uploadando;
  final VoidCallback onSelecionar;

  const _FotoSeletor({
    required this.fotoSelecionada,
    required this.fotoUrl,
    required this.uploadando,
    required this.onSelecionar,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: uploadando ? null : onSelecionar,
      child: Container(
        height: 140,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: fotoUrl != null ? kGreen : Colors.black12,
            width: fotoUrl != null ? 2 : 1,
          ),
        ),
        child: uploadando
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: kGreen),
                    SizedBox(height: 10),
                    Text('Enviando foto...',
                        style: TextStyle(fontSize: 13, color: Colors.black45)),
                  ],
                ),
              )
            : fotoSelecionada != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(fotoSelecionada!, fit: BoxFit.cover),
                        if (fotoUrl != null)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: kGreen,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check,
                                      color: Colors.white, size: 12),
                                  SizedBox(width: 4),
                                  Text('Enviada',
                                      style: TextStyle(
                                          color: Colors.white, fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text('Trocar',
                                style: TextStyle(
                                    color: Colors.white, fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  )
                : const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined,
                          color: Colors.black26, size: 36),
                      SizedBox(height: 8),
                      Text('Toque para adicionar foto',
                          style:
                              TextStyle(fontSize: 13, color: Colors.black38)),
                    ],
                  ),
      ),
    );
  }
}
